"""Steam Deck / Linux EngineProvider using managed agy CLI process groups and Keyring quota."""

from __future__ import annotations

import asyncio
import json
import logging
import os
import re
import shutil
import signal
import sqlite3
import subprocess
import sys
import tempfile
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path

from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.base import BaseEngineProvider, mask_account_email
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.schemas import (
    ActionAckResponse,
    BtwHistoryItem,
    BtwQuestionResponse,
    ContextTokenGroup,
    ContextWindowUsage,
    CreateSessionResponse,
    ModelOption,
    ModelsResponse,
    NodeExtensionsResponse,
    NodePluginItem,
    NodeSkillItem,
    QuotaBucket,
    QuotaGroup,
    QuotaResponse,
    TokenUsageBucket,
    TokenUsageSummary,
    TranscriptStep,
)

logger = logging.getLogger(__name__)


class DeckEngineProvider(BaseEngineProvider):
    platform_name = "deck"
    engine_type = "cli"

    @staticmethod
    def _discover_agy_bin(explicit: str | None = None) -> Path:
        if explicit:
            return Path(os.path.expanduser(explicit))
        if sys.platform == "win32":
            for name in ("agy.exe", "agy"):
                found = shutil.which(name)
                if found and Path(found).suffix.lower() not in (".cmd", ".bat"):
                    return Path(found)
            candidates: list[Path] = [Path.home() / ".local" / "bin" / "agy.exe"]
            local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
            if local_app_data:
                candidates.append(Path(local_app_data) / "Programs" / "antigravity" / "bin" / "agy.exe")
            for cand in candidates:
                if cand.is_file():
                    return cand
            return Path.home() / ".local" / "bin" / "agy.exe"

        found = shutil.which("agy")
        if found:
            return Path(found)
        for cand in (
            Path.home() / ".local" / "bin" / "agy",
            Path("/usr/local/bin/agy"),
        ):
            if cand.is_file():
                return cand
        return Path.home() / ".local" / "bin" / "agy"

    def __init__(self, config: AgentConfig, registry: RootRegistry) -> None:
        self._brain_dir = (
            Path(os.path.expanduser(config.brain_dir)).resolve()
            if config.brain_dir
            else (Path.home() / ".gemini" / "antigravity-cli" / "brain").resolve()
        )
        self._db_path = (
            Path(os.path.expanduser(config.db_path)).resolve()
            if config.db_path
            else (Path.home() / ".gemini" / "antigravity-cli" / "conversation_summaries.db").resolve()
        )
        self._default_workspace = (
            Path(os.path.expanduser(config.default_workspace)).resolve()
            if config.default_workspace
            else Path.home().resolve()
        )
        self._agy_bin = self._discover_agy_bin(config.agy_bin)
        self._settings_path = self._brain_dir.parent / "settings.json"
        self._running_procs: dict[str, asyncio.subprocess.Process] = {}
        self._anonymous_procs: set[asyncio.subprocess.Process] = set()
        self._stopped_procs: set[asyncio.subprocess.Process] = set()
        self._recent_cli_errors: dict[str, tuple[str, str]] = {}
        self._cached_quota: QuotaResponse | None = None
        self._last_quota_sync: float = 0.0
        self._cached_models: ModelsResponse | None = None
        self._last_models_sync: float = 0.0
        self._models_lock = asyncio.Lock()
        self._session_models: dict[str, str] = {}
        self._auth_error_message: str = ""
        self._auth_error_ts: float = 0.0
        self._context_cache: dict[str, tuple[int, ContextWindowUsage | None]] = {}
        self._db_token_cache: dict[str, tuple[int, int, str, TokenUsageBucket, TokenUsageBucket]] = {}
        self._noop_shim_dir: Path | None = None
        super().__init__(config, registry)

    def _ensure_noop_browser_shim_dir(self) -> Path | None:
        if sys.platform == "win32":
            return None
        if self._noop_shim_dir is not None and self._noop_shim_dir.is_dir():
            return self._noop_shim_dir
        shim_dir = Path.home() / ".cache" / "tetrasync" / "noop_bin"
        try:
            shim_dir.mkdir(parents=True, exist_ok=True)
            try:
                os.chmod(shim_dir, 0o700)
            except OSError:
                pass
            script = "#!/bin/sh\nexit 0\n"
            for name in ("xdg-open", "gio", "sensible-browser", "x-www-browser"):
                p = shim_dir / name
                p.write_text(script, encoding="utf-8")
                os.chmod(p, 0o700)
            self._noop_shim_dir = shim_dir
            return shim_dir
        except Exception as exc:
            logger.debug("Failed to initialize noop browser shim dir: %s", exc)
            return None

    async def aclose(self) -> None:
        procs = list(self._running_procs.values()) + list(self._anonymous_procs)
        self._running_procs.clear()
        self._anonymous_procs.clear()
        for proc in procs:
            if proc.returncode is None:
                try:
                    self._terminate_process(proc, force=True)
                    await asyncio.wait_for(proc.wait(), timeout=2.0)
                except Exception:
                    pass
        await super().aclose()

    def _build_headless_cli_env(self) -> dict[str, str]:
        """Build CLI subprocess env that keeps OS Keyring (DBUS) while blocking desktop browser popups."""
        env = os.environ.copy()
        for key in (
            "DISPLAY",
            "WAYLAND_DISPLAY",
            "XDG_CURRENT_DESKTOP",
            "SSH_CONNECTION",
            "SSH_CLIENT",
            "SSH_TTY",
        ):
            env.pop(key, None)
        if sys.platform != "win32":
            env["BROWSER"] = "/bin/true"
            path_parts: list[str] = []
            noop_dir = self._ensure_noop_browser_shim_dir()
            if noop_dir is not None:
                path_parts.append(str(noop_dir))
            local_bin = os.path.expanduser("~/.local/bin")
            cur_path = env.get("PATH", "")
            if local_bin and local_bin not in cur_path.split(os.pathsep):
                path_parts.append(local_bin)
            if cur_path:
                path_parts.append(cur_path)
            env["PATH"] = os.pathsep.join(path_parts)
        return env

    def _is_account_switch_active(self) -> bool:
        mgr = getattr(self, "_account_oauth_mgr", None)
        return bool(mgr is not None and getattr(mgr, "is_active", False))

    async def complete_account_oauth_switch(
        self,
        code_or_url: str,
        *,
        auto_restart_engine: bool = True,
    ) -> ActionAckResponse:
        res = await super().complete_account_oauth_switch(
            code_or_url,
            auto_restart_engine=auto_restart_engine,
        )
        if res.ok:
            self._cached_quota = None
            self._last_quota_sync = 0.0
            self._cached_models = None
            self._last_models_sync = 0.0
            self._auth_error_message = ""
            self._auth_error_ts = 0.0
        return res

    @property
    def brain_dir(self) -> Path:
        return self._brain_dir

    @property
    def db_path(self) -> Path:
        return self._db_path

    @property
    def default_workspace(self) -> Path:
        return self._default_workspace

    @staticmethod
    def _subprocess_spawn_kwargs() -> dict[str, object]:
        """Return OS-appropriate subprocess isolation flags for Windows and POSIX."""
        if sys.platform == "win32":
            flags = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
            return {"creationflags": flags} if flags else {}
        return {"start_new_session": True}

    @staticmethod
    def _terminate_process(proc: asyncio.subprocess.Process, *, force: bool = False) -> None:
        """Terminate a managed subprocess (and its POSIX process group or Windows process tree)."""
        if sys.platform != "win32" and hasattr(os, "killpg"):
            sig = signal.SIGKILL if force else signal.SIGTERM
            try:
                pgid = os.getpgid(proc.pid)
                os.killpg(pgid, sig)
                return
            except ProcessLookupError:
                return
            except Exception:
                pass
        if sys.platform == "win32" and force and isinstance(proc, asyncio.subprocess.Process):
            pid = getattr(proc, "pid", None)
            if isinstance(pid, int) and pid > 0:
                try:
                    subprocess.run(
                        ["taskkill", "/PID", str(pid), "/T", "/F"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        timeout=3.0,
                        check=False,
                    )
                except Exception:
                    pass
        if force:
            proc.kill()
        else:
            proc.terminate()

    def _is_btw_owned_session_sync(self, session_id: str, btw_nonce: str) -> bool:
        """Verify that a newly observed brain dir actually belongs to this specific /btw run."""
        if not btw_nonce or session_id in self._running_procs:
            return False
        try:
            sid = self.validate_session_id(session_id)
        except Exception:
            return False

        logs_dir = self.brain_dir / sid / ".system_generated" / "logs"
        for name in ("transcript_full.jsonl", "transcript.jsonl"):
            path = logs_dir / name
            try:
                if path.is_file():
                    text = path.read_text(encoding="utf-8", errors="replace")
                    if btw_nonce in text:
                        return True
                    # Non-empty transcript without our nonce belongs to another session.
                    if text.strip():
                        return False
            except OSError:
                continue

        if self.db_path.is_file():
            conn: sqlite3.Connection | None = None
            try:
                conn = sqlite3.connect(f"file:{self.db_path}?mode=ro", uri=True, timeout=1.0)
                row = conn.execute(
                    "SELECT title, preview FROM conversation_summaries WHERE conversation_id = ?",
                    (sid,),
                ).fetchone()
                if row is not None:
                    combined = " ".join(str(col or "") for col in row)
                    if btw_nonce in combined:
                        return True
                    if combined.strip():
                        return False
            except Exception:
                pass
            finally:
                if conn is not None:
                    conn.close()
        return False

    def is_managed_process_running(self, session_id: str) -> bool:
        proc = self._running_procs.get(session_id)
        return proc is not None and proc.returncode is None

    def _is_unsupported_windows_batch(self) -> bool:
        return sys.platform == "win32" and self._agy_bin.suffix.lower() in (".cmd", ".bat")

    async def is_engine_alive(self) -> bool:
        alive, _, _ = await self.get_engine_health_detail()
        return alive

    @staticmethod
    def _is_auth_error_text(text: str) -> bool:
        low = (text or "").lower()
        return any(
            token in low
            for token in (
                "authentication required",
                "not authenticated",
                "unauthenticated",
                "login required",
                "not logged in",
                "please run 'agy login'",
                "no credentials",
                "failed to unlock keyring",
                "keyring error",
                "cannot unlock keyring",
            )
        )

    def _record_cli_auth_outcome(self, *, ok: bool, error_text: str = "") -> None:
        if ok:
            self._auth_error_message = ""
            self._auth_error_ts = 0.0
            return
        if error_text and self._is_auth_error_text(error_text):
            self._auth_error_message = error_text.strip()[:300]
            self._auth_error_ts = time.time()

    async def get_engine_health_detail(self) -> tuple[bool, str, str]:
        if not self._agy_bin.exists():
            return False, "missing_binary", f"agy CLI not found: {self._agy_bin}"
        if self._is_unsupported_windows_batch():
            return (
                False,
                "invalid_binary",
                f"Windows .cmd/.bat wrapper is unsupported; configure native agy.exe: {self._agy_bin}",
            )
        if self._auth_error_message and (time.time() - self._auth_error_ts) < 300.0:
            return False, "auth_required", self._auth_error_message
        return True, "ok", ""

    def _build_cli_flags(
        self,
        model: str | None,
        mode: str = "auto",
        effort: str | None = None,
    ) -> list[str]:
        cli_mode = mode if mode in ("auto", "accept-edits", "plan") else "auto"
        flags: list[str] = [f"--mode={cli_mode}"]
        if self.config.deck_permission_mode == "skip_permissions" or (mode or "").strip().lower() == "turbo":
            flags.append("--dangerously-skip-permissions")
        if model:
            flags.append(f"--model={model}")
        clean_effort = (effort or "").strip().lower()
        if clean_effort in ("low", "medium", "high", "xhigh", "max"):
            flags.append(f"--effort={clean_effort}")
        return flags

    @staticmethod
    def _clean_cli_error_summary(raw_err: str, returncode: int | None) -> tuple[str, bool]:
        """Strip non-fatal mode warnings and classify pure interruption exits."""
        lines = [line.strip() for line in (raw_err or "").splitlines() if line.strip()]
        non_warning = [
            line
            for line in lines
            if not (line.lower().startswith("warning:") and "is not available for this account" in line.lower())
        ]
        effective_lines = non_warning or lines
        joined = "\n".join(effective_lines)
        summary = joined[-600:].strip() if joined else f"agy CLI exited with code {returncode}"
        is_interrupted_only = bool(non_warning) and all(
            line.lower() in ("error: interrupted", "interrupted") for line in non_warning
        )
        return summary, is_interrupted_only

    async def _reap_managed_process(
        self,
        key_ref: list[str | None] | str | None,
        proc: asyncio.subprocess.Process,
    ) -> None:
        try:
            stdout_b, stderr_b = await proc.communicate()
            key = key_ref[0] if isinstance(key_ref, list) else key_ref
            if proc in self._stopped_procs:
                return
            stopped_codes = {0, None}
            for sig_name in ("SIGTERM", "SIGKILL", "SIGINT"):
                sig_val = getattr(signal, sig_name, None)
                if sig_val is not None:
                    stopped_codes.add(-int(sig_val))
            if proc.returncode == 0:
                self._record_cli_auth_outcome(ok=True)
            if proc.returncode not in stopped_codes:
                if key and self._running_procs.get(key) not in (None, proc):
                    return
                raw_err = (stderr_b or b"").decode("utf-8", errors="replace").strip() or (
                    stdout_b or b""
                ).decode("utf-8", errors="replace").strip()
                summary, is_interrupted_only = self._clean_cli_error_summary(raw_err, proc.returncode)
                if is_interrupted_only and key and await self.is_session_running(key):
                    logger.info("Ignoring interrupted Deck CLI exit while session %s remains active", key)
                    return
                self._record_cli_auth_outcome(ok=False, error_text=summary)
                logger.warning("Deck CLI exited abnormally (session=%s rc=%s): %s", key, proc.returncode, summary)
                if key and summary:
                    if key in self._recent_cli_errors:
                        self._recent_cli_errors.pop(key, None)
                    elif len(self._recent_cli_errors) >= 32:
                        oldest_key = next(iter(self._recent_cli_errors))
                        self._recent_cli_errors.pop(oldest_key, None)
                    iso_ts = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
                    self._recent_cli_errors[key] = (iso_ts, summary)
        except Exception as exc:
            key = key_ref[0] if isinstance(key_ref, list) else key_ref
            logger.debug("Error reaping Deck CLI process (session=%s): %s", key, exc)
        finally:
            key = key_ref[0] if isinstance(key_ref, list) else key_ref
            if key and self._running_procs.get(key) is proc:
                self._running_procs.pop(key, None)
            self._anonymous_procs.discard(proc)
            self._stopped_procs.discard(proc)

    def get_synthetic_error_steps(
        self,
        session_id: str,
        *,
        max_existing_step: int = -1,
        existing_error_steps: set[int] | None = None,
    ) -> list[TranscriptStep]:
        sid = self.validate_session_id(session_id)
        if self.is_managed_process_running(sid):
            return []
        entry = self._recent_cli_errors.get(sid)
        if not entry:
            return []
        iso_ts, summary = entry
        next_idx = max(0, max_existing_step) + 1
        while existing_error_steps and next_idx in existing_error_steps:
            next_idx += 1
        return [
            TranscriptStep(
                step_index=next_idx,
                source="SYSTEM",
                msg_type="ERROR_MESSAGE",
                status="ERROR",
                content=f"Deck CLI 执行失败:\n{summary}",
                thinking="",
                tool_calls=[],
                timestamp=iso_ts,
            )
        ]

    def _normalize_cli_model_id(self, raw_model: str) -> str:
        """Map a stored model string (ID or display label) to a CLI-safe model ID."""
        clean = (raw_model or "").strip()
        if not clean:
            return ""
        if self._cached_models and self._cached_models.models:
            low = clean.lower()
            for opt in self._cached_models.models:
                if opt.id.lower() == low or opt.label.lower() == low:
                    return opt.id
        if any(ch.isspace() for ch in clean) or clean.upper().startswith("MODEL_PLACEHOLDER_"):
            return ""
        return clean

    async def _resolve_session_model(self, sid: str, explicit_model: str | None) -> str | None:
        """Keep Deck CLI sessions sticky on the last switched model across subsequent turns."""
        clean = (explicit_model or "").strip()
        if clean:
            normalized = self._normalize_cli_model_id(clean) or clean
            self._session_models[sid] = normalized
            return normalized

        cached = self._session_models.get(sid, "")
        if cached:
            return cached

        try:
            page = await self.get_session_messages(sid, limit=30)
            for step in reversed(page.messages):
                if step.source.upper() == "MODEL" and step.model.strip():
                    candidate = self._normalize_cli_model_id(step.model)
                    if candidate:
                        self._session_models[sid] = candidate
                        return candidate
        except Exception:
            pass
        return None

    async def send_message(
        self,
        session_id: str,
        content: str,
        model: str | None = None,
        workspace_path: str | None = None,
        mode: str | None = None,
        effort: str | None = None,
        execution_model: str | None = None,
    ) -> ActionAckResponse:
        sid = self.validate_session_id(session_id)
        self._recent_cli_errors.pop(sid, None)
        if not self._agy_bin.exists():
            return ActionAckResponse(ok=False, session_id=sid, message=f"agy CLI not found: {self._agy_bin}")
        if self._is_unsupported_windows_batch():
            return ActionAckResponse(
                ok=False,
                session_id=sid,
                message=f"Windows .cmd/.bat wrapper is unsupported; configure native agy.exe: {self._agy_bin}",
            )

        target_cwd = self.default_workspace
        if workspace_path:
            ws_candidate = Path(os.path.expanduser(workspace_path))
            if ws_candidate.exists() and ws_candidate.is_dir():
                target_cwd = ws_candidate

        effective_model = await self._resolve_session_model(sid, model)
        effective_mode = (mode or "auto").strip() or "auto"
        cmd = [
            str(self._agy_bin),
            f"--conversation={sid}",
            "-p",
            content,
            *self._build_cli_flags(effective_model, effective_mode, effort=effort),
        ]
        try:
            proc = await asyncio.create_subprocess_exec(
                *cmd,
                cwd=str(target_cwd) if target_cwd.exists() else None,
                env=self._build_headless_cli_env(),
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                **self._subprocess_spawn_kwargs(),
            )
            prev_proc = self._running_procs.get(sid)
            if prev_proc is not None and prev_proc is not proc and prev_proc.returncode is None:
                self._stopped_procs.add(prev_proc)
                try:
                    self._terminate_process(prev_proc, force=False)
                except Exception:
                    pass
            self._running_procs[sid] = proc
            asyncio.create_task(self._reap_managed_process([sid], proc))
            return ActionAckResponse(ok=True, session_id=sid, message="Deck CLI task started")
        except Exception as exc:
            return ActionAckResponse(ok=False, session_id=sid, message=f"Failed to start Deck CLI: {exc}")

    def _snapshot_brain_dirs_sync(self) -> set[str]:
        if not self.brain_dir.exists() or not self.brain_dir.is_dir():
            return set()
        try:
            return {p.name for p in self.brain_dir.iterdir() if p.is_dir()}
        except OSError:
            return set()

    async def _bind_anonymous_session_dir(
        self,
        proc: asyncio.subprocess.Process,
        key_ref: list[str | None],
        before_dirs: set[str],
        initial_model: str = "",
    ) -> None:
        """Bind late-initialized session directories after `create_session` returns."""
        for _ in range(30):
            await asyncio.sleep(0.5)
            if proc.returncode is not None or key_ref[0]:
                return
            after_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)
            added = sorted(after_dirs - before_dirs)
            if len(added) == 1:
                new_sid = added[0]
                key_ref[0] = new_sid
                self._anonymous_procs.discard(proc)
                self._running_procs.setdefault(new_sid, proc)
                if initial_model:
                    self._session_models.setdefault(new_sid, initial_model)
                return

    async def create_session(
        self,
        content: str,
        model: str | None = None,
        mode: str = "auto",
        workspace_path: str | None = None,
        effort: str | None = None,
        execution_model: str | None = None,
    ) -> CreateSessionResponse:
        if not self._agy_bin.exists():
            return CreateSessionResponse(ok=False, session_id="", message=f"agy CLI not found: {self._agy_bin}")
        if self._is_unsupported_windows_batch():
            return CreateSessionResponse(
                ok=False,
                session_id="",
                message=f"Windows .cmd/.bat wrapper is unsupported; configure native agy.exe: {self._agy_bin}",
            )

        target_cwd = self.default_workspace
        if workspace_path:
            ws_candidate = Path(os.path.expanduser(workspace_path))
            if ws_candidate.exists() and ws_candidate.is_dir():
                target_cwd = ws_candidate

        before_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)
        cmd = [str(self._agy_bin), "-p", content, *self._build_cli_flags(model, mode, effort=effort)]
        try:
            proc = await asyncio.create_subprocess_exec(
                *cmd,
                cwd=str(target_cwd) if target_cwd.exists() else None,
                env=self._build_headless_cli_env(),
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                **self._subprocess_spawn_kwargs(),
            )
            detected_sid = ""
            for _ in range(50):
                await asyncio.sleep(0.2)
                after_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)
                added = sorted(after_dirs - before_dirs)
                if len(added) == 1:
                    detected_sid = added[0]
                    break
                if proc.returncode is not None:
                    break

            initial_model = (model or "").strip()
            key_ref: list[str | None] = [detected_sid or None]
            if detected_sid:
                if initial_model:
                    self._session_models[detected_sid] = self._normalize_cli_model_id(initial_model) or initial_model
                self._running_procs[detected_sid] = proc
                asyncio.create_task(self._reap_managed_process(key_ref, proc))
            else:
                self._anonymous_procs.add(proc)
                asyncio.create_task(self._reap_managed_process(key_ref, proc))
                if proc.returncode is None:
                    asyncio.create_task(
                        self._bind_anonymous_session_dir(
                            proc,
                            key_ref,
                            before_dirs,
                            initial_model=self._normalize_cli_model_id(initial_model) or initial_model,
                        )
                    )
            return CreateSessionResponse(ok=True, session_id=detected_sid, message="Deck CLI session started")
        except Exception as exc:
            return CreateSessionResponse(ok=False, session_id="", message=f"Failed to create Deck session: {exc}")

    async def stop_session(self, session_id: str) -> ActionAckResponse:
        sid = self.validate_session_id(session_id)
        proc = self._running_procs.get(sid)
        if proc is None or proc.returncode is not None:
            return ActionAckResponse(ok=False, session_id=sid, message="No active managed process for session")

        self._stopped_procs.add(proc)
        self._recent_cli_errors.pop(sid, None)
        try:
            self._terminate_process(proc, force=False)
            try:
                await asyncio.wait_for(proc.wait(), timeout=3.0)
            except TimeoutError:
                self._terminate_process(proc, force=True)
                await proc.wait()
            return ActionAckResponse(ok=True, session_id=sid, message="Managed process group terminated")
        except ProcessLookupError:
            return ActionAckResponse(ok=True, session_id=sid, message="Process already exited")
        except Exception as exc:
            return ActionAckResponse(ok=False, session_id=sid, message=f"Failed to stop process: {exc}")

    async def _run_cli_query(self, args: list[str], timeout: float = 15.0) -> str:
        """Run a short read-only agy CLI query with headless browser-blocking env."""
        if self._is_account_switch_active():
            return ""
        headless_env = self._build_headless_cli_env()
        commands: list[list[str]] = []
        if sys.platform != "win32" and shutil.which("systemd-run"):
            commands.append(
                [
                    "systemd-run",
                    "--user",
                    "--pipe",
                    "--setenv=DISPLAY=",
                    "--setenv=WAYLAND_DISPLAY=",
                    "--setenv=XDG_CURRENT_DESKTOP=",
                    "--setenv=SSH_CONNECTION=",
                    "--setenv=SSH_CLIENT=",
                    "--setenv=SSH_TTY=",
                    f"--setenv=BROWSER={headless_env.get('BROWSER', '/bin/true')}",
                    f"--setenv=PATH={headless_env.get('PATH', '')}",
                    str(self._agy_bin),
                    *args,
                ]
            )
        commands.append([str(self._agy_bin), *args])
        for cmd in commands:
            proc: asyncio.subprocess.Process | None = None
            try:
                proc = await asyncio.create_subprocess_exec(
                    *cmd,
                    env=headless_env,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                )
                stdout_b, stderr_b = await asyncio.wait_for(proc.communicate(), timeout=timeout)
                candidate = stdout_b.decode("utf-8", errors="replace").strip()
                if not candidate and cmd[0] != "systemd-run":
                    candidate = stderr_b.decode("utf-8", errors="replace").strip()
                if proc.returncode == 0 and candidate:
                    self._record_cli_auth_outcome(ok=True)
                    return candidate
                err_text = stderr_b.decode("utf-8", errors="replace").strip() or candidate
                if err_text and self._is_auth_error_text(err_text):
                    self._record_cli_auth_outcome(ok=False, error_text=err_text)
                    break
            except TimeoutError:
                if proc is not None and proc.returncode is None:
                    self._terminate_process(proc, force=True)
                break
            except Exception:
                continue
        return ""

    @staticmethod
    def parse_cli_models_output(raw_text: str) -> list[ModelOption]:
        """Parse `agy models` TSV output into ModelOption items, filtering headers and placeholders."""
        options: list[ModelOption] = []
        seen_ids: set[str] = set()
        skip_prefixes = (
            "running as unit:",
            "fetching available models",
            "usage:",
            "error:",
            "flags:",
        )
        for line in raw_text.splitlines():
            stripped = line.strip()
            if not stripped:
                continue
            low = stripped.lower()
            if any(low.startswith(prefix) for prefix in skip_prefixes):
                continue

            parts = [p.strip() for p in stripped.split("\t") if p.strip()]
            if len(parts) < 2:
                parts = [p.strip() for p in re.split(r"\s{2,}", stripped, maxsplit=1) if p.strip()]
            if len(parts) < 2:
                continue

            model_id, label = parts[0], parts[1]
            if (
                not model_id
                or any(ch.isspace() for ch in model_id)
                or model_id.startswith("-")
                or model_id.upper().startswith("MODEL_PLACEHOLDER_")
                or model_id in seen_ids
            ):
                continue

            seen_ids.add(model_id)
            clean_label = label or BaseEngineProvider.prettify_model_id(model_id)
            options.append(
                ModelOption(
                    id=model_id,
                    label=clean_label,
                    group=BaseEngineProvider.infer_model_group(model_id, clean_label),
                )
            )
        return options

    def _read_default_model_hint_sync(self) -> str:
        """Read preferred model name/ID from ~/.gemini/antigravity-cli/settings.json."""
        if not self._settings_path.exists():
            return ""
        try:
            data = json.loads(self._settings_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return str(data.get("model") or "").strip()
        except Exception:
            pass
        return ""

    def _apply_quota_overlay(self, catalog: ModelsResponse) -> ModelsResponse:
        """Overlay cached 5h/primary quota fractions onto matching Deck model groups without mutating cached copy."""
        if not self._cached_quota or not self._cached_quota.groups:
            return catalog

        group_quota: dict[str, tuple[float, str]] = {}
        for grp in self._cached_quota.groups:
            if not grp.buckets:
                continue
            chosen = next((b for b in grp.buckets if b.window == "5h" and not b.disabled), None)
            if chosen is None:
                chosen = next((b for b in grp.buckets if not b.disabled), None)
            if chosen is None:
                chosen = grp.buckets[0]
            group_quota[grp.display_name.lower()] = (float(chosen.remaining_fraction), str(chosen.reset_time or ""))

        if not group_quota:
            return catalog

        updated_models: list[ModelOption] = []
        for m in catalog.models:
            grp_key = m.group.lower()
            matched_quota: tuple[float, str] | None = None
            for q_name, q_val in group_quota.items():
                if grp_key in ("gemini", "claude", "gpt") and grp_key in q_name:
                    matched_quota = q_val
                    break
            if matched_quota is not None:
                frac, reset_time = matched_quota
                updated_models.append(
                    m.model_copy(update={"remaining_fraction": frac, "reset_time": reset_time})
                )
            else:
                updated_models.append(m.model_copy())

        return catalog.model_copy(update={"models": updated_models})

    async def fetch_models(self) -> ModelsResponse:
        """Query Steam Deck `agy models` for real account-entitled models instead of static fallbacks."""
        now = time.time()
        if self._cached_models and (now - self._last_models_sync) < 300.0:
            return self._apply_quota_overlay(self._cached_models)

        async with self._models_lock:
            now = time.time()
            if self._cached_models and (now - self._last_models_sync) < 300.0:
                return self._apply_quota_overlay(self._cached_models)

            if not self._agy_bin.exists():
                if self._cached_models:
                    return self._apply_quota_overlay(self._cached_models)
                return await super().fetch_models()

            raw = await self._run_cli_query(["models"], timeout=15.0)
            options = self.parse_cli_models_output(raw) if raw else []
            if options:
                default_hint = await asyncio.to_thread(self._read_default_model_hint_sync)
                hint_low = default_hint.lower()
                default_idx = 0
                if hint_low:
                    for idx, opt in enumerate(options):
                        if opt.id.lower() == hint_low or opt.label.lower() == hint_low:
                            default_idx = idx
                            break

                options[default_idx] = options[default_idx].model_copy(update={"is_default": True})
                catalog = ModelsResponse(
                    models=options,
                    default_model=options[default_idx].id,
                    supports_mid_session_switch=True,
                )
                self._cached_models = catalog
                self._last_models_sync = time.time()
                return self._apply_quota_overlay(catalog)

            if self._cached_models:
                return self._apply_quota_overlay(self._cached_models)
            return await super().fetch_models()

    def _read_account_email_sync(self) -> str:
        """Read active account from latest agy CLI log, falling back to google_accounts.json."""
        cli_root = self._brain_dir.parent
        log_candidates: list[Path] = []
        log_dir = cli_root / "log"
        try:
            if log_dir.is_dir():
                log_files = [p for p in log_dir.glob("cli-*.log") if p.is_file() and not p.is_symlink()]
                log_files.sort(key=lambda p: p.stat().st_mtime, reverse=True)
                log_candidates.extend(log_files[:5])
        except Exception:
            pass
        cli_log = cli_root / "cli.log"
        if cli_log.is_file():
            log_candidates.append(cli_log)

        for log_path in log_candidates:
            try:
                content = log_path.read_text(encoding="utf-8", errors="replace")
                matches = re.findall(r"applyAuthResult:\s*email=([^\s,]+)", content)
                for raw_email in reversed(matches):
                    cleaned = raw_email.strip()
                    if cleaned and "@" in cleaned:
                        return mask_account_email(cleaned)
            except Exception:
                continue

        candidates = [
            cli_root.parent / "google_accounts.json",
            Path(os.path.expanduser("~/.gemini/google_accounts.json")),
        ]
        for acct_path in candidates:
            try:
                if not acct_path.is_file() or acct_path.is_symlink():
                    continue
                data = json.loads(acct_path.read_text(encoding="utf-8", errors="replace"))
                if isinstance(data, dict):
                    active = str(data.get("active") or "").strip()
                    if active:
                        return mask_account_email(active)
            except Exception:
                continue
        return ""

    async def fetch_quota(self, force: bool = False) -> QuotaResponse:
        account_email = await asyncio.to_thread(self._read_account_email_sync)
        if (
            not force
            and self._cached_quota
            and self._cached_quota.account_email == account_email
            and (time.time() - self._last_quota_sync) < 300.0
        ):
            return self._cached_quota

        if not self._agy_bin.exists():
            token_usage = await asyncio.to_thread(self._collect_token_usage_sync, False)
            return QuotaResponse(
                groups=[],
                description=f"agy CLI not found: {self._agy_bin}",
                account_email=account_email,
                token_usage=token_usage,
            )

        output = await self._run_cli_query(["usage"], timeout=15.0)
        latest_account = await asyncio.to_thread(self._read_account_email_sync)
        if latest_account:
            account_email = latest_account

        lower_out = (output or "").lower()
        is_agent_platform = "no quota summary is available" in lower_out
        groups = self.parse_cli_quota_output(output)

        if is_agent_platform:
            token_usage = await asyncio.to_thread(self._collect_token_usage_sync, True)
            self._cached_quota = QuotaResponse(
                groups=[],
                description="Agent Platform (no quota summary available)",
                account_email=account_email,
                account_tier="Agent Platform",
                account_mode="agent_platform",
                token_usage=token_usage,
            )
            self._last_quota_sync = time.time()
            return self._cached_quota

        if groups:
            token_usage = await asyncio.to_thread(self._collect_token_usage_sync, False)
            self._cached_quota = QuotaResponse(
                groups=groups,
                description="Steam Deck CLI native quota",
                account_email=account_email,
                account_mode="personal",
                token_usage=token_usage,
            )
            self._last_quota_sync = time.time()
            return self._cached_quota

        if self._cached_quota and self._cached_quota.account_email == account_email:
            return self._cached_quota
        token_usage = await asyncio.to_thread(self._collect_token_usage_sync, False)
        return QuotaResponse(
            groups=[],
            description="Failed to fetch Deck quota",
            account_email=account_email,
            token_usage=token_usage,
        )

    @classmethod
    def _parse_conv_db_tokens_sync(
        cls,
        conv_db: Path,
        today_date: Any,
        fallback_is_today: bool,
    ) -> tuple[TokenUsageBucket, TokenUsageBucket]:
        conn: sqlite3.Connection | None = None
        try:
            conn = sqlite3.connect(f"file:{conv_db}?mode=ro", uri=True, timeout=0.8)
            gen_dates: dict[int, Any] = {}
            step_dates: dict[int, Any] = {}
            for s_idx, meta_blob in conn.execute("SELECT idx, metadata FROM steps"):
                if not meta_blob:
                    continue
                mb = bytes(meta_blob)
                ts_sec = 0
                gen_idx = None
                for mf, mwt, mv in cls._pb_iter_fields(mb):
                    if mf == 1 and mwt == 2:
                        for tf, twt, tv in cls._pb_iter_fields(mb, *mv):
                            if tf == 1 and twt == 0:
                                ts_sec = int(tv)
                                break
                    elif mf == 20 and mwt == 2:
                        for gf, gwt, gv in cls._pb_iter_fields(mb, *mv):
                            if gf == 3 and gwt == 0:
                                gen_idx = int(gv)
                                break
                if ts_sec > 0:
                    d = datetime.fromtimestamp(ts_sec, tz=timezone.utc).astimezone().date()
                    step_dates[int(s_idx)] = d
                    if gen_idx is not None and gen_idx not in gen_dates:
                        gen_dates[gen_idx] = d

            today_in = today_cache = today_out = today_think = today_turns = 0
            tot_in = tot_cache = tot_out = tot_think = tot_turns = 0

            for g_idx, data_blob in conn.execute("SELECT idx, data FROM gen_metadata"):
                if not data_blob:
                    continue
                blob = bytes(data_blob)
                in_tok = out_tok = cache_tok = think_tok = 0
                step_idx_hint = None
                for f1, wt1, v1 in cls._pb_iter_fields(blob):
                    if f1 == 4 and wt1 == 0:
                        step_idx_hint = int(v1)
                    elif f1 == 1 and wt1 == 2:
                        for f2, wt2, v2 in cls._pb_iter_fields(blob, *v1):
                            if f2 == 4 and wt2 == 2:
                                for uf, uwt, uv in cls._pb_iter_fields(blob, *v2):
                                    if uwt != 0:
                                        continue
                                    val = int(uv)
                                    if uf == 2:
                                        in_tok = val
                                    elif uf == 3:
                                        out_tok = val
                                    elif uf == 5:
                                        cache_tok = val
                                    elif uf == 9:
                                        think_tok = val
                if in_tok <= 0 and out_tok <= 0 and cache_tok <= 0:
                    continue

                tot_in += in_tok
                tot_cache += cache_tok
                tot_out += out_tok
                tot_think += think_tok
                tot_turns += 1

                entry_date = gen_dates.get(int(g_idx))
                if entry_date is None and step_idx_hint is not None:
                    entry_date = step_dates.get(step_idx_hint)
                is_today = (entry_date == today_date) if entry_date is not None else fallback_is_today
                if is_today:
                    today_in += in_tok
                    today_cache += cache_tok
                    today_out += out_tok
                    today_think += think_tok
                    today_turns += 1

            return (
                TokenUsageBucket(
                    input_tokens=today_in,
                    cache_read_tokens=today_cache,
                    output_tokens=today_out,
                    thinking_tokens=today_think,
                    turns=today_turns,
                ),
                TokenUsageBucket(
                    input_tokens=tot_in,
                    cache_read_tokens=tot_cache,
                    output_tokens=tot_out,
                    thinking_tokens=tot_think,
                    turns=tot_turns,
                ),
            )
        except Exception as exc:
            logger.debug("Failed to parse Deck token usage from %s: %s", conv_db.name, exc)
            return TokenUsageBucket(), TokenUsageBucket()
        finally:
            if conn is not None:
                try:
                    conn.close()
                except Exception:
                    pass

    def _collect_token_usage_sync(self, include_total: bool) -> TokenUsageSummary:
        conv_dir = self._db_path.parent / "conversations"
        if not conv_dir.is_dir():
            return TokenUsageSummary(
                today=TokenUsageBucket(),
                total=TokenUsageBucket() if include_total else None,
            )

        now_local = datetime.now().astimezone()
        today_date = now_local.date()
        day_key = today_date.isoformat()
        today_start_ts = datetime(
            today_date.year,
            today_date.month,
            today_date.day,
            tzinfo=now_local.tzinfo,
        ).timestamp()

        today_sum = [0, 0, 0, 0, 0]
        total_sum = [0, 0, 0, 0, 0]

        for conv_db in conv_dir.glob("*.db"):
            try:
                st = conv_db.stat()
            except OSError:
                continue
            is_recent = st.st_mtime >= today_start_ts
            if not include_total and not is_recent:
                continue

            cache_key = str(conv_db)
            cached = self._db_token_cache.get(cache_key)
            if (
                cached is not None
                and cached[0] == st.st_mtime_ns
                and cached[1] == st.st_size
                and cached[2] == day_key
            ):
                td, tt = cached[3], cached[4]
            else:
                td, tt = self._parse_conv_db_tokens_sync(conv_db, today_date, is_recent)
                self._db_token_cache[cache_key] = (st.st_mtime_ns, st.st_size, day_key, td, tt)

            today_sum[0] += td.input_tokens
            today_sum[1] += td.cache_read_tokens
            today_sum[2] += td.output_tokens
            today_sum[3] += td.thinking_tokens
            today_sum[4] += td.turns
            if include_total:
                total_sum[0] += tt.input_tokens
                total_sum[1] += tt.cache_read_tokens
                total_sum[2] += tt.output_tokens
                total_sum[3] += tt.thinking_tokens
                total_sum[4] += tt.turns

        return TokenUsageSummary(
            today=TokenUsageBucket(
                input_tokens=today_sum[0],
                cache_read_tokens=today_sum[1],
                output_tokens=today_sum[2],
                thinking_tokens=today_sum[3],
                turns=today_sum[4],
            ),
            total=(
                TokenUsageBucket(
                    input_tokens=total_sum[0],
                    cache_read_tokens=total_sum[1],
                    output_tokens=total_sum[2],
                    thinking_tokens=total_sum[3],
                    turns=total_sum[4],
                )
                if include_total
                else None
            ),
        )

    @staticmethod
    def parse_cli_quota_output(raw_text: str) -> list[QuotaGroup]:
        groups_map: dict[str, QuotaGroup] = {}
        for line in raw_text.splitlines():
            stripped = line.strip()
            if not stripped or "Running as unit:" in stripped:
                continue
            parts = [p.strip() for p in stripped.split("\t") if p.strip()]
            if len(parts) < 3:
                parts = re.split(r"\s{2,}", stripped)
            if len(parts) < 3:
                continue

            group_name, bucket_name, percent_str = parts[0], parts[1], parts[2]
            reset_time = parts[3] if len(parts) > 3 else ""

            frac = 0.0
            disabled = False
            if "%" in percent_str:
                try:
                    frac = float(percent_str.replace("%", "").strip()) / 100.0
                except ValueError:
                    pass
            elif "disabled" in percent_str.lower():
                disabled = True
                frac = 1.0

            if group_name not in groups_map:
                groups_map[group_name] = QuotaGroup(
                    display_name=group_name,
                    description=f"Models within {group_name}",
                    buckets=[],
                )
            is_weekly = "weekly" in bucket_name.lower()
            groups_map[group_name].buckets.append(
                QuotaBucket(
                    bucket_id="weekly" if is_weekly else "5h",
                    display_name=bucket_name,
                    window="weekly" if is_weekly else "5h",
                    remaining_fraction=frac,
                    disabled=disabled,
                    reset_time=reset_time,
                )
            )
        return list(groups_map.values())

    async def ask_btw(
        self,
        session_id: str,
        question: str,
        *,
        model: str | None = None,
        history: list[BtwHistoryItem] | None = None,
        branch_id: str | None = None,
        async_mode: bool = False,
        timeout_seconds: float = 90.0,
    ) -> BtwQuestionResponse:
        if not self._agy_bin.exists():
            return BtwQuestionResponse(
                ok=False,
                message=f"agy CLI not found: {self._agy_bin}",
            )
        if self._is_unsupported_windows_batch():
            return BtwQuestionResponse(
                ok=False,
                message=f"Windows .cmd/.bat wrapper is unsupported; configure native agy.exe: {self._agy_bin}",
            )

        prompt, ws_path = await self._build_btw_prompt_and_workspace(session_id, question, history)
        btw_nonce = f"btw-{uuid.uuid4().hex[:12]}"
        if prompt.startswith("[SIDE QUESTION (/btw)") and "\n" in prompt:
            first_line, rest = prompt.split("\n", 1)
            if first_line.endswith("]"):
                tagged_prompt = f"{first_line[:-1]} | request-id: {btw_nonce}]\n{rest}"
            else:
                tagged_prompt = f"[request-id: {btw_nonce}]\n{prompt}"
        else:
            tagged_prompt = f"[request-id: {btw_nonce}]\n{prompt}"
        chosen_model = (model or "").strip() or "gemini-3.8-flash-high"
        target_cwd = self.default_workspace
        if ws_path:
            ws_candidate = Path(os.path.expanduser(ws_path))
            if ws_candidate.exists() and ws_candidate.is_dir():
                target_cwd = ws_candidate

        before_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)
        cmd = [str(self._agy_bin), "-p", tagged_prompt, *self._build_cli_flags(chosen_model, "fast")]
        proc: asyncio.subprocess.Process | None = None
        try:
            proc = await asyncio.create_subprocess_exec(
                *cmd,
                cwd=str(target_cwd) if target_cwd.exists() else None,
                env=self._build_headless_cli_env(),
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                **self._subprocess_spawn_kwargs(),
            )
            stdout_b, stderr_b = await asyncio.wait_for(proc.communicate(), timeout=timeout_seconds)
            out_text = stdout_b.decode("utf-8", errors="replace").strip()
            err_text = stderr_b.decode("utf-8", errors="replace").strip()
            if proc.returncode != 0 and not out_text:
                self._record_cli_auth_outcome(ok=False, error_text=err_text)
                return BtwQuestionResponse(
                    ok=False,
                    model=chosen_model,
                    message=err_text or f"agy CLI exited with code {proc.returncode}",
                )
            if not out_text:
                self._record_cli_auth_outcome(ok=False, error_text=err_text)
                return BtwQuestionResponse(
                    ok=False,
                    model=chosen_model,
                    message=err_text or "未收到模型回复",
                )
            self._record_cli_auth_outcome(ok=True)
            return BtwQuestionResponse(ok=True, answer=out_text, model=chosen_model)
        except asyncio.TimeoutError:
            if proc is not None and proc.returncode is None:
                try:
                    self._terminate_process(proc, force=False)
                    await asyncio.wait_for(proc.wait(), timeout=2.0)
                except asyncio.TimeoutError:
                    try:
                        self._terminate_process(proc, force=True)
                        await asyncio.wait_for(proc.wait(), timeout=1.0)
                    except Exception:
                        pass
                except Exception:
                    pass
            return BtwQuestionResponse(ok=False, model=chosen_model, message="旁路提问超时")
        except asyncio.CancelledError:
            if proc is not None and proc.returncode is None:
                try:
                    self._terminate_process(proc, force=True)
                    await asyncio.wait_for(proc.wait(), timeout=1.5)
                except Exception:
                    pass
            raise
        except Exception as exc:
            return BtwQuestionResponse(ok=False, model=chosen_model, message=f"旁路提问失败: {exc}")
        finally:
            try:
                after_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)
                for added_sid in sorted(after_dirs - before_dirs):
                    if added_sid in self._running_procs:
                        continue
                    owned = await asyncio.to_thread(self._is_btw_owned_session_sync, added_sid, btw_nonce)
                    if owned:
                        await self.archive_session(added_sid, purge_disk=True)
            except Exception as exc:
                logger.debug("Failed to clean temporary /btw dirs: %s", exc)

    @staticmethod
    def _pb_read_varint(buf: bytes, idx: int, end: int) -> tuple[int, int]:
        shift = 0
        val = 0
        while idx < end:
            b = buf[idx]
            idx += 1
            val |= (b & 0x7F) << shift
            if not (b & 0x80):
                return val, idx
            shift += 7
            if shift > 70:
                raise ValueError("varint overflow")
        raise ValueError("truncated varint")

    @classmethod
    def _pb_iter_fields(cls, buf: bytes, start: int = 0, end: int | None = None):
        limit = len(buf) if end is None else end
        idx = start
        while idx < limit:
            tag, idx = cls._pb_read_varint(buf, idx, limit)
            field_num = tag >> 3
            wire_type = tag & 0x7
            if wire_type == 0:
                val, idx = cls._pb_read_varint(buf, idx, limit)
                yield field_num, 0, val
            elif wire_type == 1:
                if idx + 8 > limit:
                    break
                yield field_num, 1, buf[idx : idx + 8]
                idx += 8
            elif wire_type == 2:
                length, idx = cls._pb_read_varint(buf, idx, limit)
                if length < 0 or idx + length > limit:
                    break
                yield field_num, 2, (idx, idx + length)
                idx += length
            elif wire_type == 5:
                if idx + 4 > limit:
                    break
                yield field_num, 5, buf[idx : idx + 4]
                idx += 4
            else:
                break

    @classmethod
    def _parse_context_window_from_pb(cls, blob: bytes) -> ContextWindowUsage | None:
        if not blob:
            return None
        try:
            for f1, wt1, v1 in cls._pb_iter_fields(blob):
                if f1 != 1 or wt1 != 2:
                    continue
                cm_start, cm_end = v1
                for f2, wt2, v2 in cls._pb_iter_fields(blob, cm_start, cm_end):
                    if f2 != 9 or wt2 != 2:
                        continue
                    csm_start, csm_end = v2
                    for f3, wt3, v3 in cls._pb_iter_fields(blob, csm_start, csm_end):
                        if f3 != 10 or wt3 != 2:
                            continue
                        cwm_start, cwm_end = v3
                        used_tokens = 0
                        max_tokens = 0
                        groups: list[ContextTokenGroup] = []
                        for f4, wt4, v4 in cls._pb_iter_fields(blob, cwm_start, cwm_end):
                            if f4 == 1 and wt4 == 0:
                                used_tokens = int(v4)
                            elif f4 == 4 and wt4 == 0:
                                max_tokens = int(v4)
                            elif f4 == 3 and wt4 == 2:
                                tb_start, tb_end = v4
                                for f5, wt5, v5 in cls._pb_iter_fields(blob, tb_start, tb_end):
                                    if f5 == 2 and wt5 == 0 and used_tokens <= 0:
                                        used_tokens = int(v5)
                                    elif f5 == 1 and wt5 == 2:
                                        g_start, g_end = v5
                                        g_name = ""
                                        g_tokens = 0
                                        for gf, gwt, gv in cls._pb_iter_fields(blob, g_start, g_end):
                                            if gf == 1 and gwt == 2:
                                                gs, ge = gv
                                                g_name = blob[gs:ge].decode("utf-8", errors="replace").strip()
                                            elif gf == 4 and gwt == 0:
                                                g_tokens = int(gv)
                                        if g_name and g_tokens > 0:
                                            groups.append(ContextTokenGroup(name=g_name, tokens=g_tokens))
                        if max_tokens > 0:
                            groups.sort(key=lambda g: g.tokens, reverse=True)
                            percent = round(min(100.0, max(0.0, (used_tokens / max_tokens) * 100.0)), 1)
                            return ContextWindowUsage(
                                used_tokens=used_tokens,
                                max_tokens=max_tokens,
                                percent=percent,
                                groups=groups,
                            )
        except Exception as exc:
            logger.debug("Failed to decode CLI gen_metadata protobuf: %s", exc)
        return None

    def _read_context_window_sync(self, clean_sid: str) -> ContextWindowUsage | None:
        conv_db = self._db_path.parent / "conversations" / f"{clean_sid}.db"
        if not conv_db.is_file():
            return None
        conn: sqlite3.Connection | None = None
        try:
            conn = sqlite3.connect(f"file:{conv_db}?mode=ro", uri=True, timeout=0.8)
            row = conn.execute("SELECT MAX(idx) FROM gen_metadata").fetchone()
            if not row or row[0] is None:
                return None
            max_idx = int(row[0])
            cached = self._context_cache.get(clean_sid)
            if cached is not None and cached[0] == max_idx:
                return cached[1]
            blob_row = conn.execute("SELECT data FROM gen_metadata WHERE idx = ?", (max_idx,)).fetchone()
            if not blob_row or not blob_row[0]:
                self._context_cache[clean_sid] = (max_idx, None)
                return None
            parsed = self._parse_context_window_from_pb(bytes(blob_row[0]))
            self._context_cache[clean_sid] = (max_idx, parsed)
            return parsed
        except Exception as exc:
            logger.debug("Failed to read CLI context window for %s: %s", clean_sid, exc)
            return None
        finally:
            if conn is not None:
                try:
                    conn.close()
                except Exception:
                    pass

    async def get_context_window(self, session_id: str) -> ContextWindowUsage | None:
        clean_sid = self.validate_session_id(session_id)
        return await asyncio.to_thread(self._read_context_window_sync, clean_sid)

    @staticmethod
    def _parse_skill_md(skill_md: Path) -> tuple[str, str]:
        name = skill_md.parent.name
        desc = ""
        try:
            text = skill_md.read_text(encoding="utf-8", errors="replace")[:4000]
            if text.startswith("---"):
                end_idx = text.find("---", 3)
                if end_idx > 0:
                    fm = text[3:end_idx]
                    m_name = re.search(r"^name:\s*(.+)$", fm, re.M)
                    m_desc = re.search(r"^description:\s*(.+)$", fm, re.M)
                    if m_name:
                        name = m_name.group(1).strip().strip("'\"")
                    if m_desc:
                        desc = m_desc.group(1).strip().strip("'\"")
        except Exception:
            pass
        return name, desc[:220]

    def _scan_extensions_sync(self) -> NodeExtensionsResponse:
        home = Path.home()
        plugins: list[NodePluginItem] = []
        skills: list[NodeSkillItem] = []
        seen_skills: set[str] = set()

        plugins_dir = home / ".gemini" / "config" / "plugins"
        if plugins_dir.is_dir():
            for entry in sorted(plugins_dir.iterdir(), key=lambda p: p.name.lower()):
                if not entry.is_dir():
                    continue
                pl_skills = list((entry / "skills").glob("*/SKILL.md")) if (entry / "skills").is_dir() else []
                plugins.append(
                    NodePluginItem(
                        name=entry.name,
                        display_name=entry.name,
                        skill_count=len(pl_skills),
                        scope="global",
                    )
                )
                for sk_md in pl_skills:
                    sk_name, sk_desc = self._parse_skill_md(sk_md)
                    if sk_name and sk_name not in seen_skills:
                        seen_skills.add(sk_name)
                        skills.append(
                            NodeSkillItem(
                                name=sk_name,
                                description=sk_desc,
                                source="plugin",
                                path=str(sk_md),
                            )
                        )

        skill_roots: list[tuple[Path, str]] = [
            (home / ".gemini" / "config" / "skills", "custom"),
            (home / ".agents" / "skills", "custom"),
            (self._brain_dir.parent / "builtin" / "skills", "builtin"),
        ]
        for root, src in skill_roots:
            if not root.is_dir():
                continue
            for sk_md in root.glob("*/SKILL.md"):
                sk_name, sk_desc = self._parse_skill_md(sk_md)
                if sk_name and sk_name not in seen_skills:
                    seen_skills.add(sk_name)
                    skills.append(
                        NodeSkillItem(
                            name=sk_name,
                            description=sk_desc,
                            source=src,
                            path=str(sk_md),
                        )
                    )

        source_rank = {"custom": 0, "plugin": 1, "builtin": 2}
        skills.sort(key=lambda s: (source_rank.get(s.source, 9), s.name.lower()))
        return NodeExtensionsResponse(
            engine=self.engine_type,
            supports_mcp_control=False,
            mcp_servers=[],
            plugins=plugins,
            skills=skills,
        )

    async def get_extensions(self) -> NodeExtensionsResponse:
        return await asyncio.to_thread(self._scan_extensions_sync)


CliEngineProvider = DeckEngineProvider
