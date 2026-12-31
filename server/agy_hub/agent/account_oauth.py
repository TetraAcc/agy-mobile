"""Automated headless driver for official Antigravity CLI (`agy`) OAuth account switching.

Runs the documented `agy` CLI interactive logout & OAuth login flow inside a wide
background PTY while intercepting browser-launch calls (`xdg-open` on Linux/Steam Deck,
`rundll32` on Windows) via per-session native shims so:
1. The host desktop never pops browser windows.
2. The complete, untruncated Google OAuth URL is captured cleanly.
3. SSH_* variables are explicitly cleared so `agy` writes tokens to the real OS
   Keyring shared with the desktop IDE and Deck CLI (preserving DBUS on Linux).

Never reads, writes, or touches private credential databases or OS keyrings directly.
"""

from __future__ import annotations

import asyncio
import logging
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections.abc import Awaitable, Callable
from pathlib import Path
from urllib.parse import parse_qs, urlparse, urlunparse

import httpx

from agy_hub.agent.terminal import PtySession, TerminalUnavailableError, _refresh_windows_path
from agy_hub.common.schemas import ActionAckResponse, RemoteOAuthStartResponse

logger = logging.getLogger(__name__)

_ANSI_OSC_RE = re.compile(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)")
_ANSI_OSC8_URL_RE = re.compile(r"\x1b\]8;[^;]*;(https://accounts\.google\.com/[^\x07\x1b]+)")
_ANSI_CSI_RE = re.compile(r"\x1b\[[0-9;?<=>]*[ -/]*[@-~]")
_ANSI_OTHER_RE = re.compile(r"\x1b[@-Z\\-_]")
_OAUTH_URL_RE = re.compile(r"https://accounts\.google\.com/[^\s<>\"'\)\]]+")
_BOX_DRAWING_CHARS = "│┃║─━═┌┐└┘╭╮╰╯├┤┬┴┼"

_WIN_RUNDLL32_CS = r"""using System;
using System.IO;
using System.Text;

class Program {
    static int Main(string[] args) {
        string target = Environment.GetEnvironmentVariable("AGY_OAUTH_CAPTURE_FILE");
        if (!string.IsNullOrEmpty(target)) {
            foreach (var a in args) {
                if (a != null && (a.StartsWith("https://", StringComparison.OrdinalIgnoreCase) || a.StartsWith("http://", StringComparison.OrdinalIgnoreCase))) {
                    File.WriteAllText(target, a, new UTF8Encoding(false));
                    return 0;
                }
            }
        }
        return 0;
    }
}
"""


def strip_ansi(text: str) -> str:
    cleaned = _ANSI_OSC_RE.sub("", text)
    cleaned = _ANSI_CSI_RE.sub("", cleaned)
    cleaned = _ANSI_OTHER_RE.sub("", cleaned)
    return cleaned.replace("\r\n", "\n").replace("\r", "\n")


def _clean_url_fragment(raw: str) -> str:
    text = raw.strip()
    for ch in _BOX_DRAWING_CHARS:
        text = text.replace(ch, "")
    return text.rstrip(".,;:!?")


def validate_google_oauth_url(url: str) -> bool:
    """Validate that an extracted Google OAuth URL is structurally complete and uncorrupted."""
    if not url or len(url) < 60:
        return False
    if any(ch.isspace() for ch in url) or any(ch in url for ch in _BOX_DRAWING_CHARS):
        return False
    try:
        parsed = urlparse(url)
    except Exception:
        return False
    if parsed.scheme != "https" or parsed.hostname != "accounts.google.com":
        return False
    qs = parse_qs(parsed.query)
    for key in ("client_id", "redirect_uri", "response_type"):
        vals = qs.get(key)
        if not vals or not vals[0].strip():
            return False
    return True


def extract_google_oauth_url(raw_output: str) -> str:
    """Extract the most complete, validated Google OAuth URL from raw PTY output."""
    candidates: list[str] = []

    # 1. Prefer OSC 8 hyperlinks, which carry the untruncated URL regardless of TUI wrapping.
    for m in _ANSI_OSC8_URL_RE.finditer(raw_output):
        cand = _clean_url_fragment(m.group(1))
        if validate_google_oauth_url(cand):
            candidates.append(cand)

    # 2. Fallback to stripped plain text with soft-wrapped line joining.
    cleaned = strip_ansi(raw_output)
    lines = [ln.strip() for ln in cleaned.splitlines()]
    for i, ln in enumerate(lines):
        m = _OAUTH_URL_RE.search(ln)
        if not m:
            continue
        buf = m.group(0)
        if m.end() == len(ln):
            j = i + 1
            while (
                j < len(lines)
                and lines[j]
                and " " not in lines[j]
                and not lines[j].startswith(("http://", "https://"))
            ):
                buf += lines[j]
                j += 1
        cand = _clean_url_fragment(buf)
        if validate_google_oauth_url(cand):
            candidates.append(cand)

    if candidates:
        return max(candidates, key=len)
    return ""


def _ensure_windows_rundll32_shim() -> Path | None:
    """Compile and cache a tiny native Windows rundll32.exe shim that captures OAuth URLs."""
    if sys.platform != "win32":
        return None
    local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
    cache_dir = (
        Path(local_app_data) / "TetraSync" / "shims"
        if local_app_data
        else Path(tempfile.gettempdir()) / "agy_hub_shims"
    )
    target_exe = cache_dir / "rundll32_capture_v2.exe"
    if target_exe.is_file() and target_exe.stat().st_size > 0:
        return target_exe

    win_dir = Path(os.environ.get("WINDIR") or r"C:\Windows")
    csc_candidates = [
        win_dir / "Microsoft.NET" / "Framework64" / "v4.0.30319" / "csc.exe",
        win_dir / "Microsoft.NET" / "Framework" / "v4.0.30319" / "csc.exe",
    ]
    csc_bin = next((p for p in csc_candidates if p.is_file()), None)
    if csc_bin is None:
        logger.warning("Windows csc.exe not found; rundll32 URL capture shim unavailable")
        return None

    try:
        cache_dir.mkdir(parents=True, exist_ok=True)
        src_cs = cache_dir / "rundll32_capture_v2.cs"
        tmp_exe = cache_dir / f"rundll32_capture_v2.{os.getpid()}.tmp.exe"
        src_cs.write_text(_WIN_RUNDLL32_CS, encoding="utf-8")
        proc = subprocess.run(
            [str(csc_bin), "/nologo", "/optimize+", f"/out:{tmp_exe}", str(src_cs)],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=15.0,
            check=False,
        )
        if proc.returncode == 0 and tmp_exe.is_file() and tmp_exe.stat().st_size > 0:
            os.replace(tmp_exe, target_exe)
            return target_exe
        logger.warning(
            "Failed to compile Windows rundll32 shim (rc=%s): %s",
            proc.returncode,
            proc.stderr.decode("utf-8", errors="replace").strip(),
        )
    except Exception as exc:
        logger.warning("Exception compiling Windows rundll32 shim: %s", exc)
    return None


def discover_agy_cli_binary() -> Path | None:
    if sys.platform == "win32":
        refreshed_path = _refresh_windows_path(os.environ.get("PATH", ""))
        found = shutil.which("agy.exe", path=refreshed_path) or shutil.which("agy", path=refreshed_path)
        if found and Path(found).suffix.lower() not in (".cmd", ".bat"):
            return Path(found)
        local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
        candidates: list[Path] = []
        if local_app_data:
            candidates.append(Path(local_app_data) / "agy" / "bin" / "agy.exe")
            candidates.append(Path(local_app_data) / "Programs" / "antigravity" / "bin" / "agy.exe")
        candidates.append(Path.home() / "AppData" / "Local" / "agy" / "bin" / "agy.exe")
        candidates.append(Path.home() / ".local" / "bin" / "agy.exe")
        for cand in candidates:
            if cand.is_file():
                return cand
        return None

    found = shutil.which("agy")
    if found:
        return Path(found)
    for cand in (Path.home() / ".local" / "bin" / "agy", Path("/usr/local/bin/agy")):
        if cand.is_file():
            return cand
    return None


class AccountOAuthManager:
    """Manages a single in-flight official `agy` CLI OAuth account switch session."""

    SESSION_TTL_SECONDS = 300.0
    COMPLETE_SETTLE_TIMEOUT_SECONDS = 12.0

    def __init__(self, *, cwd: Path, platform_name: str = "") -> None:
        self._cwd = cwd
        self._platform_name = platform_name
        self._lock = asyncio.Lock()
        self._pty: PtySession | None = None
        self._buffer: str = ""
        self._exited: bool = False
        self._exit_code: int = 0
        self._started_at: float = 0.0
        self._auth_url: str = ""
        self._mode: str = "paste"
        self._shim_dir: Path | None = None
        self._capture_file: Path | None = None
        self._ttl_task: asyncio.Task[None] | None = None

    @property
    def is_active(self) -> bool:
        return (
            self._pty is not None
            and not self._exited
            and (time.monotonic() - self._started_at) <= self.SESSION_TTL_SECONDS
        )

    def _cancel_ttl_task(self) -> None:
        task = self._ttl_task
        self._ttl_task = None
        if task is not None and not task.done():
            task.cancel()

    def _schedule_ttl_cleanup(self) -> None:
        self._cancel_ttl_task()
        try:
            loop = asyncio.get_running_loop()
        except RuntimeError:
            return

        async def _expire() -> None:
            try:
                await asyncio.sleep(self.SESSION_TTL_SECONDS + 5.0)
                async with self._lock:
                    if self._pty is not None and (time.monotonic() - self._started_at) >= self.SESSION_TTL_SECONDS:
                        self._close_pty_sync(keep_shim=False)
            except asyncio.CancelledError:
                return

        self._ttl_task = loop.create_task(_expire())

    def _cleanup_shim_dir(self) -> None:
        shim_dir = self._shim_dir
        self._shim_dir = None
        self._capture_file = None
        if shim_dir is not None:
            try:
                shutil.rmtree(shim_dir, ignore_errors=True)
            except Exception:
                pass

    def _close_pty_sync(self, *, keep_shim: bool = False) -> None:
        if not keep_shim:
            self._cancel_ttl_task()
        old = self._pty
        self._pty = None
        if old is not None:
            try:
                old.close()
            except Exception:
                pass
        if not keep_shim:
            self._cleanup_shim_dir()

    def _prepare_shim_session(self) -> tuple[Path, Path, dict[str, str], set[str]]:
        """Create per-session browser-interception shims & clean Keyring env."""
        if self._shim_dir is not None and self._shim_dir.is_dir() and self._capture_file is not None:
            try:
                self._capture_file.unlink(missing_ok=True)
            except OSError:
                pass
            shim_dir = self._shim_dir
            capture_file = self._capture_file
        else:
            shim_dir = Path(tempfile.mkdtemp(prefix="agy_oauth_shim_"))
            capture_file = shim_dir / "captured_url.txt"
            self._shim_dir = shim_dir
            self._capture_file = capture_file

        unset_env: set[str] = {"SSH_CONNECTION", "SSH_CLIENT", "SSH_TTY"}
        if sys.platform == "win32":
            shim_exe = _ensure_windows_rundll32_shim()
            if shim_exe is not None:
                try:
                    shutil.copy2(shim_exe, shim_dir / "rundll32.exe")
                except Exception as exc:
                    logger.warning("Failed to copy rundll32 shim into %s: %s", shim_dir, exc)
            refreshed_path = _refresh_windows_path(os.environ.get("PATH", ""))
            extra_env = {
                "PATH": f"{shim_dir}{os.pathsep}{refreshed_path}",
                "AGY_OAUTH_CAPTURE_FILE": str(capture_file),
                "CI": "",
            }
            return shim_dir, capture_file, extra_env, unset_env

        # Linux / Steam Deck: strip desktop display variables so no browser GUI spawns,
        # while preserving DBUS_SESSION_BUS_ADDRESS and XDG_RUNTIME_DIR for OS Keyring.
        unset_env.update({"DISPLAY", "WAYLAND_DISPLAY", "XDG_CURRENT_DESKTOP"})
        script_body = (
            "#!/bin/sh\n"
            'for arg in "$@"; do\n'
            '  case "$arg" in\n'
            '    https://*|http://*)\n'
            '      if [ -n "$AGY_OAUTH_CAPTURE_FILE" ]; then\n'
            '        printf "%s" "$arg" > "$AGY_OAUTH_CAPTURE_FILE"\n'
            "      fi\n"
            "      exit 0\n"
            "      ;;\n"
            "  esac\n"
            "done\n"
            "exit 0\n"
        )
        xdg_shim = shim_dir / "xdg-open"
        xdg_shim.write_text(script_body, encoding="utf-8")
        os.chmod(xdg_shim, 0o755)
        for alias_name in ("gio", "sensible-browser", "x-www-browser"):
            alias_path = shim_dir / alias_name
            alias_path.write_text(script_body, encoding="utf-8")
            os.chmod(alias_path, 0o755)

        cur_path = os.environ.get("PATH", "")
        local_bin = os.path.expanduser("~/.local/bin")
        path_parts = [str(shim_dir)]
        if local_bin and local_bin not in cur_path.split(os.pathsep):
            path_parts.append(local_bin)
        if cur_path:
            path_parts.append(cur_path)

        extra_env = {
            "PATH": os.pathsep.join(path_parts),
            "BROWSER": str(xdg_shim),
            "AGY_OAUTH_CAPTURE_FILE": str(capture_file),
            "CI": "",
        }
        return shim_dir, capture_file, extra_env, unset_env

    def _read_captured_oauth_url(self) -> str:
        capture_file = self._capture_file
        if capture_file is not None and capture_file.is_file():
            try:
                raw = capture_file.read_text(encoding="utf-8-sig", errors="replace").strip()
                if validate_google_oauth_url(raw):
                    return raw
            except OSError:
                pass
        return extract_google_oauth_url(self._buffer)

    def _spawn_agy_pty(self, agy_bin: Path, loop: asyncio.AbstractEventLoop) -> PtySession:
        self._close_pty_sync(keep_shim=True)
        self._buffer = ""
        self._exited = False
        self._exit_code = 0

        _, _, extra_env, unset_env = self._prepare_shim_session()

        def _on_output(chunk: str) -> None:
            self._buffer += chunk
            self._total_buffer_chars = getattr(self, "_total_buffer_chars", 0) + len(chunk)
            if len(self._buffer) > 64_000:
                self._buffer = self._buffer[-48_000:]

        self._total_buffer_chars = 0

        def _on_exit(code: int) -> None:
            self._exited = True
            self._exit_code = code

        pty = PtySession(
            cwd=self._cwd,
            cols=480,
            rows=40,
            platform_name=self._platform_name,
            command_argv=[str(agy_bin)],
            extra_env=extra_env,
            unset_env=unset_env,
        )
        pty.start(loop, _on_output, _on_exit)
        self._pty = pty
        self._started_at = time.monotonic()
        return pty

    async def start_switch(self) -> RemoteOAuthStartResponse:
        async with self._lock:
            self._cancel_ttl_task()
            self._cleanup_shim_dir()
            agy_bin = discover_agy_cli_binary()
            if agy_bin is None:
                return RemoteOAuthStartResponse(
                    ok=False,
                    message="未在本机找到官方 agy CLI，请先安装 Antigravity CLI",
                )

            loop = asyncio.get_running_loop()
            try:
                self._spawn_agy_pty(agy_bin, loop)
            except TerminalUnavailableError as exc:
                self._close_pty_sync(keep_shim=False)
                return RemoteOAuthStartResponse(ok=False, message=str(exc))
            except Exception as exc:
                self._close_pty_sync(keep_shim=False)
                return RemoteOAuthStartResponse(ok=False, message=f"启动 agy CLI 失败: {exc}")

            sent_logout = False
            restarted_after_logout = False
            workspace_trust_confirmed = False
            login_enter_sent = 0
            cursor = 0
            last_action_at = time.monotonic()
            deadline = time.monotonic() + 26.0

            while time.monotonic() < deadline:
                await asyncio.sleep(0.25)
                url = self._read_captured_oauth_url()
                if url:
                    await asyncio.sleep(0.15)
                    url = self._read_captured_oauth_url() or url
                    self._auth_url = url
                    self._mode = (
                        "localhost_callback"
                        if ("redirect_uri=http%3a%2f%2flocalhost" in url.lower()
                            or "redirect_uri=http%3a%2f%2f127.0.0.1" in url.lower()
                            or "localhost" in url.lower()
                            or "127.0.0.1" in url.lower())
                        else "paste"
                    )
                    self._schedule_ttl_cleanup()
                    logger.info(
                        "Captured Google OAuth URL (mode=%s, len=%d, sent_logout=%s, restarted=%s)",
                        self._mode,
                        len(url),
                        sent_logout,
                        restarted_after_logout,
                    )
                    return RemoteOAuthStartResponse(
                        ok=True,
                        auth_url=url,
                        mode=self._mode,
                        resolved_target_type="account",
                        resolved_name="antigravity",
                        message="已获取官方 Google 登录链接",
                    )

                now = time.monotonic()
                if self._exited:
                    if sent_logout and not restarted_after_logout:
                        restarted_after_logout = True
                        login_enter_sent = 0
                        cursor = 0
                        last_action_at = now
                        self._spawn_agy_pty(agy_bin, loop)
                        continue
                    break

                # Wait briefly (~1.1s) after spawning before classifying TUI screens so async
                # keyringAuth finishes loading and transient "currently not signed in" flash clears.
                if (now - self._started_at) < 1.1:
                    continue

                window_low = strip_ansi(self._buffer[cursor:]).lower()

                # 0) Auto-confirm workspace trust dialog if present on an untrusted directory.
                if (
                    not workspace_trust_confirmed
                    and "no, exit" in window_low
                    and "enter confirm" in window_low
                ):
                    cursor = len(self._buffer)
                    if self._pty is not None:
                        self._pty.write("\r")
                    workspace_trust_confirmed = True
                    last_action_at = time.monotonic()
                    continue

                # 1) Unauthenticated login method picker ("Select login method: > 1. Google OAuth").
                #    Do NOT match "currently not signed in", which flashes briefly even when signed in.
                looks_like_login_picker = any(
                    kw in window_low
                    for kw in (
                        "select login method",
                        "1. google oauth",
                        "2. use a google cloud project",
                        "sign in with google",
                        "login with google",
                        "choose authentication",
                        "select an authentication",
                        "press enter to open",
                    )
                )
                if looks_like_login_picker:
                    if login_enter_sent < 1 and (now - last_action_at) >= 0.45:
                        cursor = len(self._buffer)
                        if self._pty is not None:
                            self._pty.write("\r")
                        login_enter_sent += 1
                        last_action_at = time.monotonic()
                    continue

                # 2) Already signed in: issue /logout in active TUI, wait briefly for confirmation
                #    or in-process login menu, otherwise respawn a fresh `agy` PTY.
                if not sent_logout:
                    looks_like_active_tui = any(
                        kw in window_low
                        for kw in (
                            "? for shortcuts",
                            "type a message",
                            "ask anything",
                            "/help",
                        )
                    )
                    if looks_like_active_tui or (login_enter_sent == 0 and (now - self._started_at) >= 2.4):
                        cursor = len(self._buffer)
                        if self._pty is not None:
                            self._pty.write("/logout")
                            await asyncio.sleep(0.25)
                            if self._pty is not None and not self._exited:
                                self._pty.write("\r")
                        sent_logout = True
                        logout_sent_at = time.monotonic()
                        logout_wait_end = logout_sent_at + 2.4
                        confirmed_once = False
                        autocomplete_retried = False
                        saw_post_logout_picker = False

                        while time.monotonic() < logout_wait_end and not self._exited:
                            await asyncio.sleep(0.20)
                            if self._read_captured_oauth_url():
                                saw_post_logout_picker = True
                                break
                            delta_low = strip_ansi(self._buffer[cursor:]).lower()
                            if not confirmed_once and (
                                "confirm sign out" in delta_low
                                or "are you sure you want to sign out" in delta_low
                                or "want to sign out?" in delta_low
                            ):
                                cursor = len(self._buffer)
                                if self._pty is not None:
                                    if "[y/" in delta_low or "/n]" in delta_low:
                                        self._pty.write("y")
                                        await asyncio.sleep(0.10)
                                    self._pty.write("\r")
                                confirmed_once = True
                                logout_wait_end = time.monotonic() + 1.4
                                continue
                            if any(
                                kw in delta_low
                                for kw in (
                                    "select login method",
                                    "1. google oauth",
                                    "2. use a google cloud project",
                                    "sign in with google",
                                    "login with google",
                                )
                            ):
                                login_enter_sent = 0
                                last_action_at = 0.0
                                saw_post_logout_picker = True
                                break
                            if (
                                not autocomplete_retried
                                and not confirmed_once
                                and (time.monotonic() - logout_sent_at) >= 1.1
                                and "esc to cancel" in delta_low
                            ):
                                autocomplete_retried = True
                                if self._pty is not None and not self._exited:
                                    self._pty.write("\r")

                        if not saw_post_logout_picker and not restarted_after_logout:
                            restarted_after_logout = True
                            login_enter_sent = 0
                            cursor = 0
                            self._spawn_agy_pty(agy_bin, loop)
                            last_action_at = time.monotonic()
                        continue

            tail_lines = [ln.strip() for ln in strip_ansi(self._buffer).splitlines() if ln.strip()][-4:]
            tail_preview = " | ".join(tail_lines)[:200]
            self._close_pty_sync(keep_shim=False)
            return RemoteOAuthStartResponse(
                ok=False,
                message=(
                    "未能自动获取到官方登录链接，请点击下方「改用手动终端」完成切号"
                    + (f"（终端输出: {tail_preview}）" if tail_preview else "")
                ),
            )

    def _buffer_since(self, abs_offset: int) -> str:
        total = getattr(self, "_total_buffer_chars", len(self._buffer))
        buf_start = total - len(self._buffer)
        rel = max(0, abs_offset - buf_start)
        return self._buffer[rel:]

    async def aclose(self) -> None:
        async with self._lock:
            self._cancel_ttl_task()
            self._close_pty_sync(keep_shim=False)

    async def complete_switch(
        self,
        code_or_url: str,
        *,
        on_restart_engine: Callable[[], Awaitable[ActionAckResponse]] | None = None,
    ) -> ActionAckResponse:
        async with self._lock:
            raw = (code_or_url or "").strip()
            if not raw:
                return ActionAckResponse(ok=False, message="请先粘贴浏览器回调链接或授权码")

            if self._pty is None or (time.monotonic() - self._started_at) > self.SESSION_TTL_SECONDS:
                self._close_pty_sync(keep_shim=False)
                return ActionAckResponse(
                    ok=False,
                    message="切号会话已超时或已结束，请重新点击「切换账号」",
                )

            parsed = urlparse(raw)
            is_localhost_url = (
                parsed.scheme == "http"
                and parsed.hostname in ("127.0.0.1", "localhost")
                and parsed.port is not None
            )

            if is_localhost_url:
                qs = parse_qs(parsed.query)
                if not (1024 <= (parsed.port or 0) <= 65535) or not (qs.get("code") or qs.get("error")):
                    return ActionAckResponse(
                        ok=False,
                        message="本地回调链接格式无效，请粘贴完整的 http://localhost:<端口>/...?code=... 链接",
                    )
                # Bind localhost callback port/path strictly to the active captured OAuth redirect_uri to prevent SSRF.
                if self._auth_url:
                    auth_qs = parse_qs(urlparse(self._auth_url).query)
                    raw_redir = (auth_qs.get("redirect_uri") or [""])[0].strip()
                    if raw_redir:
                        exp_redir = urlparse(raw_redir)
                        if exp_redir.hostname in ("127.0.0.1", "localhost") and exp_redir.port is not None:
                            if parsed.port != exp_redir.port or (parsed.path or "/") != (exp_redir.path or "/"):
                                return ActionAckResponse(
                                    ok=False,
                                    message="回调链接的端口或路径与当前授权会话不匹配，已拒绝转发",
                                )
                local_url = urlunparse(
                    (
                        "http",
                        f"127.0.0.1:{parsed.port}",
                        parsed.path or "/",
                        parsed.params,
                        parsed.query,
                        "",
                    )
                )
                try:
                    async with httpx.AsyncClient(timeout=12.0, follow_redirects=False) as client:
                        resp = await client.get(local_url)
                    if not (200 <= resp.status_code < 400):
                        return ActionAckResponse(
                            ok=False,
                            message=f"本机回调返回状态 {resp.status_code}，请重试切号",
                        )
                except Exception as exc:
                    return ActionAckResponse(ok=False, message=f"转发本地回调失败: {exc}")
                before_len = getattr(self, "_total_buffer_chars", len(self._buffer))
            else:
                pre_buf_low = strip_ansi(self._buffer).lower()
                if (
                    "token exchange failed" in pre_buf_low
                    or "press any key to go back" in pre_buf_low
                    or "authentication failed" in pre_buf_low
                ):
                    tail = " | ".join(
                        ln.strip() for ln in strip_ansi(self._buffer).splitlines() if ln.strip()
                    )[-300:]
                    logger.warning("OAuth session already failed before code submission: %s", tail)
                    self._close_pty_sync(keep_shim=False)
                    return ActionAckResponse(
                        ok=False,
                        message="官方登录会话已提前失效（令牌交换失败），请重新点击「切换账号」获取新链接",
                    )

                code_to_send = raw
                if raw.startswith(("http://", "https://")):
                    qs = parse_qs(parsed.query)
                    if qs.get("code"):
                        code_to_send = qs["code"][0].strip()
                before_len = getattr(self, "_total_buffer_chars", len(self._buffer))
                logger.info(
                    "Submitting OAuth code to agy PTY (code_len=%d, exited=%s)",
                    len(code_to_send),
                    self._exited,
                )
                # Send code and Enter as separate chunks so TUI paste detection does not swallow KeyEnter.
                self._pty.write(code_to_send)
                await asyncio.sleep(0.25)
                if self._pty is not None:
                    self._pty.write("\r")

            # Wait briefly for agy CLI to finish persisting the new login into OS keyring.
            settle_deadline = time.monotonic() + self.COMPLETE_SETTLE_TIMEOUT_SECONDS
            auth_failed_msg = ""
            authenticated_ok = False
            while time.monotonic() < settle_deadline:
                await asyncio.sleep(0.4)
                delta = strip_ansi(self._buffer_since(before_len)).lower()
                if any(
                    err_kw in delta
                    for err_kw in (
                        "token exchange failed",
                        "invalid callback url",
                        "no authorization code found",
                        "couldn't sign in",
                        "authentication failed",
                        "press any key to go back",
                    )
                ):
                    auth_failed_msg = "授权码无效或已过期，请重新获取授权链接并粘贴最新授权码"
                    break
                if (
                    "not signed in" not in delta
                    and "select login method" not in delta
                    and any(
                        kw in delta
                        for kw in (
                            "signed in",
                            "logged in",
                            "authenticated",
                            "? for shortcuts",
                            "type a message",
                            "ask anything",
                            "/help",
                        )
                    )
                ):
                    authenticated_ok = True
                    await asyncio.sleep(0.8)
                    break
                if self._exited:
                    break

            tail_lines = [ln.strip() for ln in strip_ansi(self._buffer_since(before_len)).splitlines() if ln.strip()][-4:]
            tail_preview = " | ".join(tail_lines)[:240]
            self._close_pty_sync(keep_shim=False)
            if auth_failed_msg:
                logger.warning("OAuth complete failed: %s | tail=%s", auth_failed_msg, tail_preview)
                return ActionAckResponse(ok=False, message=auth_failed_msg)
            if not authenticated_ok:
                logger.warning("OAuth complete did not confirm sign-in (exited=%s): tail=%s", self._exited, tail_preview)
                return ActionAckResponse(
                    ok=False,
                    message=(
                        "未能确认官方账号登录成功（CLI 未返回已登录状态），已取消重启 IDE"
                        + (f"（终端输出: {tail_preview}）" if tail_preview else "")
                    ),
                )

        # After releasing lock, auto-restart desktop IDE if applicable.
        if on_restart_engine is not None:
            restart_res = await on_restart_engine()
            if restart_res.ok:
                return ActionAckResponse(
                    ok=True,
                    message=f"已完成官方账号切换，{restart_res.message}",
                )
            return ActionAckResponse(
                ok=True,
                message=f"账号已切换，但自动重启 IDE 失败（{restart_res.message}），可点击「重启 IDE」重试",
            )

        return ActionAckResponse(ok=True, message="已完成官方账号切换，正在刷新配额")
