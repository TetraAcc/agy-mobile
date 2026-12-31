"""Lightweight Windows system tray host & Node Agent daemon manager (zero third-party GUI deps)."""

from __future__ import annotations

import asyncio
import json
import logging
import os
import re
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Any

import httpx
import uvicorn

from agy_hub import __version__
from agy_hub.agent.app import create_agent_app
from agy_hub.agent.config import (
    AgentConfig,
    default_transfer_inbox_dir,
    load_agent_config,
    resolve_transfer_inbox_dir,
)
from agy_hub.agent.pair_cli import default_appdata_config_path
from agy_hub.common.security import sign_internal_request

logger = logging.getLogger("tetrasync.tray")

_RUN_REG_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"
_RUN_REG_VALUE = "TetraSyncAgent"


def _parse_semver(raw: str) -> tuple[int, ...]:
    nums = re.findall(r"\d+", (raw or "").strip())
    return tuple(int(x) for x in nums[:4])


def _resolve_bind_host(configured_host: str) -> str:
    """Return configured_host if ready to bind, retrying briefly before safely falling back to 127.0.0.1."""
    cleaned = (configured_host or "").strip()
    if not cleaned:
        return "127.0.0.1"
    if cleaned in ("0.0.0.0", "127.0.0.1", "localhost", "::"):
        return cleaned
    family = socket.AF_INET6 if ":" in cleaned else socket.AF_INET
    last_exc: OSError | None = None
    for attempt in range(4):
        try:
            with socket.socket(family, socket.SOCK_STREAM) as sock:
                sock.bind((cleaned, 0))
            return cleaned
        except OSError as exc:
            last_exc = exc
            if attempt < 3:
                time.sleep(0.5)
    logger.warning(
        "Configured bind host %s is not ready (%s); falling back safely to 127.0.0.1 (never 0.0.0.0)",
        cleaned,
        last_exc,
    )
    return "127.0.0.1"


def resolve_app_root_dir() -> Path:
    """Resolve the portable app root containing TetraSync.exe and agent/."""
    if getattr(sys, "frozen", False):
        exe_dir = Path(sys.executable).resolve().parent
        if (exe_dir.parent / "TetraSync.exe").is_file():
            return exe_dir.parent
        return exe_dir
    return Path(__file__).resolve().parents[3]


def resolve_tray_config_path() -> Path:
    """Prefer %APPDATA%\\TetraSync\\agent_config.json, fallback to bundled server/agent_config.json."""
    appdata_cfg = default_appdata_config_path()
    if appdata_cfg.is_file():
        return appdata_cfg
    root = resolve_app_root_dir()
    for cand in (root / "agent_config.json", root / "server" / "agent_config.json"):
        if cand.is_file():
            return cand
    return appdata_cfg


def resolve_frontend_command(mode: str = "full") -> list[str] | None:
    """Return command argv to launch TetraSync desktop frontend (or None in pure dev env without exe)."""
    root = resolve_app_root_dir()
    extra = ["--capsule"] if mode == "capsule" else ["--full"]
    candidates = [
        root / "TetraSync.exe",
        root / "build" / "windows" / "x64" / "runner" / "Release" / "TetraSync.exe",
    ]
    for cand in candidates:
        if cand.is_file():
            return [str(cand), *extra]
    return None


def is_autostart_enabled() -> bool:
    if sys.platform != "win32":
        return False
    import winreg

    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, _RUN_REG_KEY, 0, winreg.KEY_READ) as key:
            val, _ = winreg.QueryValueEx(key, _RUN_REG_VALUE)
            return bool(str(val).strip())
    except OSError:
        return False


def set_autostart_enabled(enabled: bool) -> bool:
    if sys.platform != "win32":
        return False
    import winreg

    try:
        with winreg.OpenKey(
            winreg.HKEY_CURRENT_USER,
            _RUN_REG_KEY,
            0,
            winreg.KEY_SET_VALUE | winreg.KEY_CREATE_SUB_KEY,
        ) as key:
            if enabled:
                if getattr(sys, "frozen", False):
                    cmd = f'"{Path(sys.executable).resolve()}"'
                else:
                    py_exe = Path(sys.executable).resolve()
                    pyw = py_exe.with_name("pythonw.exe")
                    runner = pyw if pyw.is_file() else py_exe
                    tray_py = resolve_app_root_dir() / "server" / "tray_main.py"
                    cmd = f'"{runner}" "{tray_py}"'
                winreg.SetValueEx(key, _RUN_REG_VALUE, 0, winreg.REG_SZ, cmd)
            else:
                try:
                    winreg.DeleteValue(key, _RUN_REG_VALUE)
                except FileNotFoundError:
                    pass
        return True
    except OSError as exc:
        logger.warning("Failed to update autostart registry: %s", exc)
        return False


class EmbeddedAgentRunner:
    """Manages an in-process uvicorn Agent server in a background thread."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._thread: threading.Thread | None = None
        self._server: uvicorn.Server | None = None
        self._config: AgentConfig | None = None
        self._config_sig: tuple[str, int, int] | None = None
        self.external_hosted = False
        self.last_error = ""

    def current_config(self) -> AgentConfig | None:
        with self._lock:
            return self._config

    def status_label(self) -> str:
        with self._lock:
            if self._config is None:
                return "未配对节点 (双击打开设置一键配对)"
            port = self._config.port
            if self.external_hosted:
                return f"本机节点外部托管中 (:{port})"
            if self._thread is not None and self._thread.is_alive():
                return f"本机节点运行中 (:{port})"
            if self.last_error:
                return f"本机节点异常 ({self.last_error[:36]})"
            return f"本机节点已停止 (:{port})"

    @staticmethod
    def _probe_external_health(host: str, port: int) -> bool:
        probe_hosts = ["127.0.0.1"]
        if host and host not in ("0.0.0.0", "127.0.0.1"):
            probe_hosts.append(host)
        cur_ver = _parse_semver(__version__)
        for h in probe_hosts:
            try:
                r = httpx.get(f"http://{h}:{port}/internal/health", timeout=0.6)
                if r.status_code == 200:
                    payload = r.json()
                    if payload.get("status") == "healthy":
                        ext_raw = str(payload.get("version") or "").strip()
                        ext_ver = _parse_semver(ext_raw)
                        if cur_ver and (not ext_ver or ext_ver < cur_ver):
                            logger.warning(
                                "Ignoring outdated external Agent (%s < %s) at %s:%s",
                                ext_raw or "unknown",
                                __version__,
                                h,
                                port,
                            )
                            return False
                        return True
            except Exception:
                continue
        return False

    def ensure_started(self, *, force_restart: bool = False) -> None:
        cfg_path = resolve_tray_config_path()
        if not cfg_path.is_file():
            with self._lock:
                self._config = None
                self._config_sig = None
                self.external_hosted = False
            return

        try:
            st = cfg_path.stat()
            sig = (str(cfg_path), st.st_mtime_ns, st.st_size)
        except OSError:
            return

        with self._lock:
            already_running = self._thread is not None and self._thread.is_alive()
            if not force_restart and sig == self._config_sig and (already_running or self.external_hosted):
                return

        if force_restart or sig != self._config_sig:
            self.stop()

        try:
            cfg = load_agent_config(cfg_path)
        except Exception as exc:
            with self._lock:
                self.last_error = str(exc)
            logger.warning("Failed to load agent config %s: %s", cfg_path, exc)
            return

        if sys.platform == "win32" and cfg.platform == "auto" and cfg.engine == "auto":
            cfg = cfg.model_copy(update={"platform": "windows"})

        if self._probe_external_health(cfg.host, cfg.port):
            with self._lock:
                self._config = cfg
                self._config_sig = sig
                self.external_hosted = True
                self.last_error = ""
            logger.info("Detected healthy external Agent at %s:%s; running in companion mode.", cfg.host, cfg.port)
            return

        bind_host = _resolve_bind_host(cfg.host)
        app = create_agent_app(cfg, config_path=cfg_path)
        uv_cfg = uvicorn.Config(
            app,
            host=bind_host,
            port=cfg.port,
            log_level="warning",
            log_config=None,
            access_log=False,
        )
        server = uvicorn.Server(uv_cfg)

        def _run() -> None:
            loop = asyncio.new_event_loop()
            asyncio.set_event_loop(loop)
            try:
                loop.run_until_complete(server.serve())
            except KeyboardInterrupt:
                pass
            except BaseException as exc:
                logger.exception("Embedded agent exited/crashed: %s", exc)
                with self._lock:
                    self.last_error = str(exc)
            finally:
                loop.close()

        th = threading.Thread(target=_run, name="TetraSyncEmbeddedAgent", daemon=True)
        with self._lock:
            self._config = cfg
            self._config_sig = sig
            self._server = server
            self._thread = th
            self.external_hosted = False
            self.last_error = ""
        th.start()
        logger.info(
            "Started embedded Node Agent on %s:%s (configured=%s, v%s)",
            bind_host,
            cfg.port,
            cfg.host,
            __version__,
        )

    def stop(self) -> None:
        with self._lock:
            srv = self._server
            th = self._thread
            self._server = None
            self._thread = None
            self.external_hosted = False
        if srv is not None:
            srv.should_exit = True
        if th is not None and th.is_alive():
            th.join(timeout=3.0)


def _configure_user32_window_apis(user32: Any) -> None:
    """Declare explicit 64-bit-safe argtypes/restype for Win32 window and tray APIs."""
    import ctypes
    from ctypes import wintypes

    LRESULT = ctypes.c_ssize_t
    WPARAM = ctypes.c_size_t
    LPARAM = ctypes.c_ssize_t

    user32.EnumWindows.argtypes = [ctypes.c_void_p, LPARAM]
    user32.EnumWindows.restype = wintypes.BOOL
    user32.GetWindowTextLengthW.argtypes = [wintypes.HWND]
    user32.GetWindowTextLengthW.restype = ctypes.c_int
    user32.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
    user32.GetWindowTextW.restype = ctypes.c_int
    user32.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
    user32.GetClassNameW.restype = ctypes.c_int
    user32.IsIconic.argtypes = [wintypes.HWND]
    user32.IsIconic.restype = wintypes.BOOL
    user32.ShowWindow.argtypes = [wintypes.HWND, ctypes.c_int]
    user32.ShowWindow.restype = wintypes.BOOL
    user32.SetForegroundWindow.argtypes = [wintypes.HWND]
    user32.SetForegroundWindow.restype = wintypes.BOOL
    user32.GetForegroundWindow.argtypes = []
    user32.GetForegroundWindow.restype = wintypes.HWND
    user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    user32.GetWindowThreadProcessId.restype = wintypes.DWORD
    user32.AttachThreadInput.argtypes = [wintypes.DWORD, wintypes.DWORD, wintypes.BOOL]
    user32.AttachThreadInput.restype = wintypes.BOOL
    user32.BringWindowToTop.argtypes = [wintypes.HWND]
    user32.BringWindowToTop.restype = wintypes.BOOL
    user32.AllowSetForegroundWindow.argtypes = [wintypes.DWORD]
    user32.AllowSetForegroundWindow.restype = wintypes.BOOL
    user32.SendMessageTimeoutW.argtypes = [
        wintypes.HWND,
        wintypes.UINT,
        WPARAM,
        LPARAM,
        wintypes.UINT,
        wintypes.UINT,
        ctypes.POINTER(ctypes.c_size_t),
    ]
    user32.SendMessageTimeoutW.restype = LRESULT


def _find_frontend_hwnd(user32: Any) -> int:
    """Find an existing TetraSync Flutter top-level window handle, or 0 if not open."""
    import ctypes
    from ctypes import wintypes

    found_hwnd = 0

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, ctypes.c_ssize_t)
    def _enum_cb(hwnd: int, _lparam: int) -> bool:
        nonlocal found_hwnd
        length = user32.GetWindowTextLengthW(hwnd)
        if length <= 0:
            return True
        buf = ctypes.create_unicode_buffer(length + 1)
        user32.GetWindowTextW(hwnd, buf, length + 1)
        cls_buf = ctypes.create_unicode_buffer(128)
        user32.GetClassNameW(hwnd, cls_buf, 128)
        if cls_buf.value == "FLUTTER_RUNNER_WIN32_WINDOW" and "TetraSync" in buf.value:
            found_hwnd = hwnd
            return False
        return True

    user32.EnumWindows(_enum_cb, 0)
    return int(found_hwnd)


def _send_frontend_copydata(user32: Any, hwnd: int, dw_data: int) -> None:
    import ctypes
    from ctypes import wintypes

    class COPYDATASTRUCT(ctypes.Structure):
        _fields_ = [
            ("dwData", ctypes.c_size_t),
            ("cbData", wintypes.DWORD),
            ("lpData", ctypes.c_void_p),
        ]

    cds = COPYDATASTRUCT()
    cds.dwData = dw_data
    cds.cbData = 0
    cds.lpData = None
    res_ptr = ctypes.c_size_t(0)
    user32.SendMessageTimeoutW(
        hwnd,
        0x004A,  # WM_COPYDATA
        0,
        ctypes.addressof(cds),
        0x0002,  # SMTO_ABORTIFHUNG
        1500,
        ctypes.byref(res_ptr),
    )


def close_frontend_window() -> bool:
    """Gracefully close the TetraSync frontend window while keeping tray agent alive."""
    if sys.platform != "win32":
        return False
    import ctypes

    user32 = ctypes.windll.user32
    _configure_user32_window_apis(user32)
    found_hwnd = _find_frontend_hwnd(user32)
    if not found_hwnd:
        return False
    _send_frontend_copydata(user32, found_hwnd, 3)
    return True


def launch_or_focus_frontend(mode: str = "full") -> bool:
    """Focus existing TetraSync window (with mode toggle via WM_COPYDATA) or spawn frontend executable."""
    if sys.platform != "win32":
        return False
    import ctypes

    user32 = ctypes.windll.user32
    _configure_user32_window_apis(user32)
    found_hwnd = _find_frontend_hwnd(user32)
    if found_hwnd:
        _send_frontend_copydata(user32, found_hwnd, 2 if mode == "capsule" else 1)
        user32.AllowSetForegroundWindow(0xFFFFFFFF)  # ASFW_ANY
        if user32.IsIconic(found_hwnd):
            user32.ShowWindow(found_hwnd, 9)  # SW_RESTORE
        else:
            user32.ShowWindow(found_hwnd, 5)  # SW_SHOW
        user32.SetForegroundWindow(found_hwnd)
        return True

    cmd = resolve_frontend_command(mode=mode)
    if not cmd:
        logger.warning("TetraSync.exe not found; cannot launch frontend")
        return False
    try:
        subprocess.Popen(cmd, cwd=str(Path(cmd[0]).parent), close_fds=True)
        return True
    except OSError as exc:
        logger.warning("Failed to spawn frontend %s: %s", cmd, exc)
        return False


def _is_tetrasync_foreground() -> bool:
    if sys.platform != "win32":
        return False
    import ctypes

    user32 = ctypes.windll.user32
    _configure_user32_window_apis(user32)
    hwnd = user32.GetForegroundWindow()
    if not hwnd:
        return False
    buf = ctypes.create_unicode_buffer(128)
    user32.GetWindowTextW(hwnd, buf, 128)
    return "TetraSync" in buf.value


class Win32TrayHost:
    """Pure ctypes Win32 system tray host for TetraSyncAgent."""

    WM_TRAYICON = 0x8000 + 101
    ID_OPEN_FULL = 1001
    ID_OPEN_CAPSULE = 1002
    ID_STATUS = 1003
    ID_RESTART_AGENT = 1004
    ID_AUTOSTART = 1005
    ID_OPEN_APPDATA = 1006
    ID_EXIT = 1007
    ID_CLOSE_FRONTEND = 1008
    ID_OPEN_TRANSFER_DIR = 1009

    def __init__(self, runner: EmbeddedAgentRunner) -> None:
        self.runner = runner
        self._hwnd = 0
        self._stop_event = threading.Event()
        self._nid = None
        self._wnd_proc_ref = None
        self._last_activate_ts = 0.0
        self._prev_running_ids: set[str] = set()
        self._prev_session_titles: dict[str, str] = {}
        self._notified_approvals: set[str] = set()
        self._notified_portal_ids: set[str] = set()
        self._portal_baseline_done = False

    def dispatch_command(self, cmd_id: int, hwnd: int = 0) -> None:
        """Handle a tray context-menu selection or WM_COMMAND invocation."""
        if cmd_id == self.ID_OPEN_FULL:
            launch_or_focus_frontend("full")
        elif cmd_id == self.ID_OPEN_CAPSULE:
            launch_or_focus_frontend("capsule")
        elif cmd_id == self.ID_CLOSE_FRONTEND:
            close_frontend_window()
        elif cmd_id == self.ID_RESTART_AGENT:
            def _restart() -> None:
                self.runner.ensure_started(force_restart=True)
                self.show_balloon("TetraSync", "本机节点服务已重启")

            threading.Thread(target=_restart, daemon=True).start()
        elif cmd_id == self.ID_AUTOSTART:
            set_autostart_enabled(not is_autostart_enabled())
        elif cmd_id == self.ID_OPEN_TRANSFER_DIR:
            cfg = self.runner.current_config()
            inbox_dir = resolve_transfer_inbox_dir(cfg) if cfg is not None else default_transfer_inbox_dir()
            inbox_dir.mkdir(parents=True, exist_ok=True)
            subprocess.Popen(["explorer.exe", str(inbox_dir)], close_fds=True)
        elif cmd_id == self.ID_OPEN_APPDATA:
            cfg_dir = resolve_tray_config_path().parent
            cfg_dir.mkdir(parents=True, exist_ok=True)
            subprocess.Popen(["explorer.exe", str(cfg_dir)], close_fds=True)
        elif cmd_id == self.ID_EXIT:
            self._stop_event.set()
            if hwnd and sys.platform == "win32":
                import ctypes

                ctypes.windll.user32.PostMessageW(hwnd, 0x0010, 0, 0)  # WM_CLOSE

    def _poll_loop(self) -> None:
        """Watch agent config changes and surface native notifications for task completions/approvals."""
        while not self._stop_event.wait(3.0):
            try:
                self.runner.ensure_started(force_restart=False)
                cfg = self.runner.current_config()
                if cfg is None:
                    continue
                host = "127.0.0.1" if cfg.host in ("0.0.0.0", "") else cfg.host
                hdr = sign_internal_request(
                    cfg.internal_secret,
                    "GET",
                    "/agent/sessions",
                    "tray",
                    '{"can_write":false,"can_delete":false}',
                )
                r = httpx.get(f"http://{host}:{cfg.port}/agent/sessions", headers=hdr, timeout=2.0)
                if r.status_code != 200:
                    continue
                tree = r.json()
                cur_running = set(str(x) for x in (tree.get("running_session_ids") or []))
                titles: dict[str, str] = {}
                for proj in tree.get("projects") or []:
                    for s in proj.get("sessions") or []:
                        titles[str(s.get("session_id") or "")] = str(s.get("title") or "会话")
                for s in tree.get("general_sessions") or []:
                    titles[str(s.get("session_id") or "")] = str(s.get("title") or "会话")

                finished = self._prev_running_ids - cur_running
                if finished and not _is_tetrasync_foreground():
                    first_sid = next(iter(finished))
                    title = titles.get(first_sid) or self._prev_session_titles.get(first_sid) or "任务"
                    self.show_balloon("TetraSync 本机任务已完成", f"{title} 已结束运行，点击打开查看")

                for sid in list(cur_running)[:3]:
                    ap_path = f"/agent/sessions/{sid}/approvals"
                    ap_hdr = sign_internal_request(cfg.internal_secret, "GET", ap_path, "tray", "*")
                    ap_r = httpx.get(f"http://{host}:{cfg.port}{ap_path}", headers=ap_hdr, timeout=1.5)
                    if ap_r.status_code == 200:
                        items = ap_r.json().get("approvals") or []
                        for item in items:
                            key = f"{sid}:{item.get('id') or item.get('title')}"
                            if key not in self._notified_approvals:
                                self._notified_approvals.add(key)
                                if not _is_tetrasync_foreground():
                                    self.show_balloon(
                                        "TetraSync 等待工具审批",
                                        f"{titles.get(sid, '会话')}：{item.get('title') or '需要确认'}",
                                    )
                if not cur_running:
                    self._notified_approvals.clear()
                self._prev_running_ids = cur_running
                self._prev_session_titles = titles

                inbox_hdr = sign_internal_request(cfg.internal_secret, "GET", "/agent/portal/inbox", "tray", "*")
                inbox_r = httpx.get(f"http://{host}:{cfg.port}/agent/portal/inbox", headers=inbox_hdr, timeout=1.5)
                if inbox_r.status_code == 200:
                    inbox_items = inbox_r.json().get("items") or []
                    if not self._portal_baseline_done:
                        for it in inbox_items:
                            iid = str(it.get("id") or "")
                            if iid:
                                self._notified_portal_ids.add(iid)
                        self._portal_baseline_done = True
                    else:
                        for it in inbox_items:
                            iid = str(it.get("id") or "")
                            if not iid or iid in self._notified_portal_ids or it.get("read"):
                                continue
                            if it.get("direction") == "sent":
                                continue
                            self._notified_portal_ids.add(iid)
                            if not _is_tetrasync_foreground():
                                sender = str(it.get("from_node") or "").strip()
                                prefix = f"来自 {sender} · " if sender else ""
                                if it.get("kind") == "file":
                                    fname = str(it.get("title") or it.get("file_path") or "新文件")
                                    self.show_balloon("TetraSync 收到跨节点文件", f"{prefix}{fname} 已存入文件接收目录")
                                else:
                                    preview = str(it.get("content") or it.get("title") or "").strip().replace("\n", " ")[:60]
                                    self.show_balloon("TetraSync 收到跨节点文字", f"{prefix}{preview}")
            except Exception:
                continue

    def show_balloon(self, title: str, text: str) -> None:
        if sys.platform != "win32" or not self._nid or not self._hwnd:
            return
        import ctypes

        shell32 = ctypes.windll.shell32
        self._nid.uFlags = 0x10  # NIF_INFO
        self._nid.szInfoTitle = title[:63]
        self._nid.szInfo = text[:255]
        self._nid.dwInfoFlags = 0x01  # NIIF_INFO
        shell32.Shell_NotifyIconW(0x00000001, ctypes.byref(self._nid))  # NIM_MODIFY

    def run(self) -> int:
        if sys.platform != "win32":
            return 1
        import ctypes
        from ctypes import wintypes

        user32 = ctypes.windll.user32
        shell32 = ctypes.windll.shell32
        kernel32 = ctypes.windll.kernel32

        LRESULT = ctypes.c_ssize_t
        WPARAM = ctypes.c_size_t
        LPARAM = ctypes.c_ssize_t
        WNDPROC = ctypes.WINFUNCTYPE(LRESULT, wintypes.HWND, wintypes.UINT, WPARAM, LPARAM)

        class WNDCLASSEXW(ctypes.Structure):
            _fields_ = [
                ("cbSize", wintypes.UINT),
                ("style", wintypes.UINT),
                ("lpfnWndProc", WNDPROC),
                ("cbClsExtra", ctypes.c_int),
                ("cbWndExtra", ctypes.c_int),
                ("hInstance", wintypes.HINSTANCE),
                ("hIcon", wintypes.HICON),
                ("hCursor", wintypes.HANDLE),
                ("hbrBackground", wintypes.HBRUSH),
                ("lpszMenuName", wintypes.LPCWSTR),
                ("lpszClassName", wintypes.LPCWSTR),
                ("hIconSm", wintypes.HICON),
            ]

        class NOTIFYICONDATAW(ctypes.Structure):
            _fields_ = [
                ("cbSize", wintypes.DWORD),
                ("hWnd", wintypes.HWND),
                ("uID", wintypes.UINT),
                ("uFlags", wintypes.UINT),
                ("uCallbackMessage", wintypes.UINT),
                ("hIcon", wintypes.HICON),
                ("szTip", wintypes.WCHAR * 128),
                ("dwState", wintypes.DWORD),
                ("dwStateMask", wintypes.DWORD),
                ("szInfo", wintypes.WCHAR * 256),
                ("uTimeoutOrVersion", wintypes.UINT),
                ("szInfoTitle", wintypes.WCHAR * 64),
                ("dwInfoFlags", wintypes.DWORD),
            ]

        _configure_user32_window_apis(user32)
        user32.DefWindowProcW.argtypes = [wintypes.HWND, wintypes.UINT, WPARAM, LPARAM]
        user32.DefWindowProcW.restype = LRESULT
        user32.CreatePopupMenu.argtypes = []
        user32.CreatePopupMenu.restype = wintypes.HMENU
        user32.TrackPopupMenu.argtypes = [
            wintypes.HMENU,
            wintypes.UINT,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            wintypes.HWND,
            ctypes.c_void_p,
        ]
        user32.TrackPopupMenu.restype = ctypes.c_int
        user32.AppendMenuW.argtypes = [wintypes.HMENU, wintypes.UINT, ctypes.c_size_t, wintypes.LPCWSTR]
        user32.AppendMenuW.restype = wintypes.BOOL
        user32.DestroyMenu.argtypes = [wintypes.HMENU]
        user32.DestroyMenu.restype = wintypes.BOOL
        user32.GetCursorPos.argtypes = [ctypes.POINTER(wintypes.POINT)]
        user32.GetCursorPos.restype = wintypes.BOOL
        user32.GetMessageW.argtypes = [ctypes.POINTER(wintypes.MSG), wintypes.HWND, wintypes.UINT, wintypes.UINT]
        user32.GetMessageW.restype = wintypes.BOOL
        user32.TranslateMessage.argtypes = [ctypes.POINTER(wintypes.MSG)]
        user32.TranslateMessage.restype = wintypes.BOOL
        user32.DispatchMessageW.argtypes = [ctypes.POINTER(wintypes.MSG)]
        user32.DispatchMessageW.restype = LRESULT
        user32.PostQuitMessage.argtypes = [ctypes.c_int]
        user32.PostQuitMessage.restype = None
        user32.LoadImageW.argtypes = [
            wintypes.HINSTANCE,
            wintypes.LPCWSTR,
            wintypes.UINT,
            ctypes.c_int,
            ctypes.c_int,
            wintypes.UINT,
        ]
        user32.LoadImageW.restype = wintypes.HANDLE
        user32.LoadIconW.argtypes = [wintypes.HINSTANCE, wintypes.LPCWSTR]
        user32.LoadIconW.restype = wintypes.HICON
        user32.RegisterClassExW.argtypes = [ctypes.POINTER(WNDCLASSEXW)]
        user32.RegisterClassExW.restype = wintypes.ATOM
        user32.CreateWindowExW.argtypes = [
            wintypes.DWORD,
            wintypes.LPCWSTR,
            wintypes.LPCWSTR,
            wintypes.DWORD,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            ctypes.c_int,
            wintypes.HWND,
            wintypes.HMENU,
            wintypes.HINSTANCE,
            ctypes.c_void_p,
        ]
        user32.CreateWindowExW.restype = wintypes.HWND
        user32.DestroyWindow.argtypes = [wintypes.HWND]
        user32.DestroyWindow.restype = wintypes.BOOL
        user32.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, WPARAM, LPARAM]
        user32.PostMessageW.restype = wintypes.BOOL
        user32.RegisterWindowMessageW.argtypes = [wintypes.LPCWSTR]
        user32.RegisterWindowMessageW.restype = wintypes.UINT
        kernel32.GetModuleHandleW.argtypes = [wintypes.LPCWSTR]
        kernel32.GetModuleHandleW.restype = wintypes.HMODULE
        kernel32.GetCurrentThreadId.argtypes = []
        kernel32.GetCurrentThreadId.restype = wintypes.DWORD
        shell32.Shell_NotifyIconW.argtypes = [wintypes.DWORD, ctypes.POINTER(NOTIFYICONDATAW)]
        shell32.Shell_NotifyIconW.restype = wintypes.BOOL

        WM_DESTROY = 0x0002
        WM_COMMAND = 0x0111
        WM_LBUTTONUP = 0x0202
        WM_LBUTTONDBLCLK = 0x0203
        WM_RBUTTONUP = 0x0205
        WM_CONTEXTMENU = 0x007B
        NIN_SELECT = 0x0400
        NIN_KEYSELECT = 0x0401
        NIN_BALLOONUSERCLICK = 0x0405
        WM_TASKBARCREATED = user32.RegisterWindowMessageW("TaskbarCreated")

        def _show_menu(hwnd: int) -> None:
            menu = user32.CreatePopupMenu()
            user32.AppendMenuW(menu, 0x0000, self.ID_OPEN_FULL, "打开 TetraSync 控制台")
            user32.AppendMenuW(menu, 0x0000, self.ID_OPEN_CAPSULE, "打开传送门小胶囊")
            user32.AppendMenuW(menu, 0x0000, self.ID_OPEN_TRANSFER_DIR, "打开文件接收目录")
            user32.AppendMenuW(menu, 0x0000, self.ID_CLOSE_FRONTEND, "关闭前端窗口")
            user32.AppendMenuW(menu, 0x0800, 0, None)
            user32.AppendMenuW(menu, 0x0001, self.ID_STATUS, self.runner.status_label()[:60])
            user32.AppendMenuW(menu, 0x0000, self.ID_RESTART_AGENT, "重启本机节点服务")
            auto_flags = 0x0008 if is_autostart_enabled() else 0x0000  # MF_CHECKED
            user32.AppendMenuW(menu, auto_flags, self.ID_AUTOSTART, "开机自动启动")
            user32.AppendMenuW(menu, 0x0000, self.ID_OPEN_APPDATA, "打开配置与日志目录")
            user32.AppendMenuW(menu, 0x0800, 0, None)
            user32.AppendMenuW(menu, 0x0000, self.ID_EXIT, "退出 TetraSync 节点")

            pt = wintypes.POINT()
            user32.GetCursorPos(ctypes.byref(pt))
            fg_hwnd = user32.GetForegroundWindow()
            fg_tid = user32.GetWindowThreadProcessId(fg_hwnd, None) if fg_hwnd else 0
            cur_tid = kernel32.GetCurrentThreadId()
            attached = False
            if fg_tid and fg_tid != cur_tid:
                attached = bool(user32.AttachThreadInput(cur_tid, fg_tid, True))
            try:
                user32.SetForegroundWindow(hwnd)
                user32.BringWindowToTop(hwnd)
                # TPM_RIGHTBUTTON (0x0002) | TPM_RETURNCMD (0x0100) returns selected ID synchronously.
                selected_cmd = int(user32.TrackPopupMenu(menu, 0x0002 | 0x0100, pt.x, pt.y, 0, hwnd, None))
                user32.PostMessageW(hwnd, 0x0000, 0, 0)
            finally:
                if attached:
                    user32.AttachThreadInput(cur_tid, fg_tid, False)
            user32.DestroyMenu(menu)
            if selected_cmd > 0:
                self.dispatch_command(selected_cmd, hwnd=hwnd)

        def _wnd_proc(hwnd: int, msg: int, wparam: int, lparam: int) -> int:
            try:
                if msg == self.WM_TRAYICON:
                    ev = lparam & 0xFFFF
                    if ev in (WM_LBUTTONUP, WM_LBUTTONDBLCLK, NIN_SELECT, NIN_KEYSELECT, NIN_BALLOONUSERCLICK):
                        now = time.monotonic()
                        if now - self._last_activate_ts >= 0.35:
                            self._last_activate_ts = now
                            launch_or_focus_frontend("full")
                    elif ev in (WM_RBUTTONUP, WM_CONTEXTMENU):
                        _show_menu(hwnd)
                    return 0
                if msg == WM_COMMAND:
                    self.dispatch_command(wparam & 0xFFFF, hwnd=hwnd)
                    return 0
                if WM_TASKBARCREATED and msg == WM_TASKBARCREATED and self._nid is not None:
                    shell32.Shell_NotifyIconW(0x00000000, ctypes.byref(self._nid))  # NIM_ADD
                    return 0
                if msg == WM_DESTROY:
                    self._stop_event.set()
                    user32.PostQuitMessage(0)
                    return 0
                return user32.DefWindowProcW(hwnd, msg, wparam, lparam)
            except Exception:
                logger.exception("Unhandled error in tray wnd_proc")
                return 0

        self._wnd_proc_ref = WNDPROC(_wnd_proc)
        hinst = kernel32.GetModuleHandleW(None)
        cls_name = "TetraSyncTrayHostClass"
        hicon = 0
        root = resolve_app_root_dir()
        for ico_cand in (
            root / "windows" / "runner" / "resources" / "app_icon.ico",
            root / "agent" / "app_icon.ico",
        ):
            if ico_cand.is_file():
                hicon = user32.LoadImageW(None, str(ico_cand), 1, 0, 0, 0x0010 | 0x0040)
                if hicon:
                    break
        if not hicon:
            hicon = user32.LoadIconW(hinst, ctypes.cast(1, wintypes.LPCWSTR))
        if not hicon:
            hicon = user32.LoadIconW(None, ctypes.cast(32512, wintypes.LPCWSTR))

        wc = WNDCLASSEXW()
        wc.cbSize = ctypes.sizeof(WNDCLASSEXW)
        wc.lpfnWndProc = self._wnd_proc_ref
        wc.hInstance = hinst
        wc.hIcon = hicon
        wc.lpszClassName = cls_name
        user32.RegisterClassExW(ctypes.byref(wc))

        hwnd = user32.CreateWindowExW(0, cls_name, "TetraSyncAgentTray", 0, 0, 0, 0, 0, None, None, hinst, None)
        if not hwnd:
            return 1
        self._hwnd = hwnd

        nid = NOTIFYICONDATAW()
        nid.cbSize = ctypes.sizeof(NOTIFYICONDATAW)
        nid.hWnd = hwnd
        nid.uID = 1
        nid.uFlags = 0x01 | 0x02 | 0x04  # NIF_MESSAGE | NIF_ICON | NIF_TIP
        nid.uCallbackMessage = self.WM_TRAYICON
        nid.hIcon = hicon
        nid.szTip = f"TetraSync Agent v{__version__}"[:127]
        shell32.Shell_NotifyIconW(0x00000000, ctypes.byref(nid))  # NIM_ADD
        self._nid = nid

        try:
            self.runner.ensure_started(force_restart=False)
        except Exception as exc:
            logger.exception("Failed to initialize embedded Node Agent on startup: %s", exc)
            with self.runner._lock:
                self.runner.last_error = str(exc)
        threading.Thread(target=self._poll_loop, name="TetraSyncTrayPoller", daemon=True).start()

        msg = wintypes.MSG()
        while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            user32.TranslateMessage(ctypes.byref(msg))
            user32.DispatchMessageW(ctypes.byref(msg))

        if self._nid is not None:
            shell32.Shell_NotifyIconW(0x00000002, ctypes.byref(self._nid))  # NIM_DELETE
            self._nid = None
        self.runner.stop()
        return 0
