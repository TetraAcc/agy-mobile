from __future__ import annotations

import os
import subprocess
import sys

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.account_oauth import (
    _ensure_windows_rundll32_shim,
    extract_google_oauth_url,
    validate_google_oauth_url,
)
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.base import BaseEngineProvider
from agy_hub.agent.providers.deck import DeckEngineProvider
from agy_hub.common.sandbox import RootRegistry
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase


class _DummyProvider(BaseEngineProvider):
    platform_name = "deck"
    engine_type = "cli"

    @property
    def brain_dir(self):
        return self._tmp_dir

    @property
    def db_path(self):
        return self._tmp_dir / "db.sqlite"

    @property
    def default_workspace(self):
        return self._tmp_dir

    def __init__(self, tmp_dir):
        self._tmp_dir = tmp_dir
        cfg = AgentConfig(internal_secret="test-internal-secret-0123456789")
        super().__init__(cfg, RootRegistry([]))

    async def is_engine_alive(self) -> bool:
        return True

    async def get_engine_health_detail(self):
        return True, "ok", ""

    async def fetch_quota(self, force: bool = False):
        raise NotImplementedError

    async def get_session_tree(self):
        raise NotImplementedError

    async def get_session_messages(self, session_id: str, before_step=None, include_step=None, limit: int = 60):
        raise NotImplementedError

    async def create_session(self, *args, **kwargs):
        raise NotImplementedError

    async def send_message(self, *args, **kwargs):
        raise NotImplementedError

    async def stop_session(self, session_id: str):
        raise NotImplementedError

    async def get_quota(self, force: bool = False):
        raise NotImplementedError

    async def is_session_running(self, session_id: str) -> bool:
        return False


@pytest.mark.asyncio
async def test_relay_local_oauth_callback_blocks_ssrf_and_invalid_urls(tmp_path) -> None:
    provider = _DummyProvider(tmp_path)
    res_ext = await provider.relay_local_oauth_callback("https://evil.example.com/callback?code=abc")
    assert not res_ext.ok
    res_no_code = await provider.relay_local_oauth_callback("http://127.0.0.1:43210/callback?foo=bar")
    assert not res_no_code.ok
    res_low_port = await provider.relay_local_oauth_callback("http://127.0.0.1:80/callback?code=abc")
    assert not res_low_port.ok


def test_extract_google_oauth_url_handles_ansi_and_line_wrapping() -> None:
    raw = (
        "\x1b[32mOpen this URL in your browser:\x1b[0m\r\n"
        "https://accounts.google.com/o/oauth2/v2/auth?client_id=123456\r\n"
        "&redirect_uri=http%3A%2F%2Flocalhost%3A45678%2Fcallback&response_type=code\r\n"
        "Press Enter after signing in\r\n"
    )
    url = extract_google_oauth_url(raw)
    assert url.startswith("https://accounts.google.com/o/oauth2/v2/auth?")
    assert "client_id=123456" in url
    assert "redirect_uri=http%3A%2F%2Flocalhost%3A45678%2Fcallback" in url
    assert "Press" not in url


def test_gateway_engine_restart_and_oauth_relay_require_write(tmp_path) -> None:
    called: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        called.append(request.url.path)
        if request.url.path == "/agent/engine/restart":
            return httpx.Response(200, json={"ok": True, "message": "已重启 Antigravity 桌面端"})
        if request.url.path == "/agent/account/oauth/relay":
            return httpx.Response(200, json={"ok": True, "message": "已转发回调"})
        if request.url.path == "/agent/account/oauth/start":
            return httpx.Response(
                200,
                json={
                    "ok": True,
                    "auth_url": "https://accounts.google.com/o/oauth2/v2/auth?client_id=abc",
                    "mode": "localhost_callback",
                    "resolved_target_type": "account",
                    "resolved_name": "antigravity",
                },
            )
        if request.url.path == "/agent/account/oauth/complete":
            return httpx.Response(200, json={"ok": True, "message": "已完成官方账号切换"})
        return httpx.Response(200, json={"status": "healthy"})

    cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        jwt_secret="test-secret-012345678901234567890123456789",
        signing_secret="test-signing-012345678901234567890123",
        internal_secret="test-internal-012345678901234567890123",
        nodes={
            "windows": NodeConfig(id="windows", name="Win PC", base_url="http://win.local"),
        },
    )
    db = HubDatabase(cfg.db_path)
    db.create_user("admin", "pass1234", "Admin", role="admin", default_node="windows")
    db.grant_node("admin", "windows", can_write=True, can_delete=True)
    db.create_user("member", "pass1234", "Member", role="member", default_node="windows")
    db.grant_node("member", "windows", can_write=True, can_delete=False)
    db.create_user("viewer", "pass1234", "Viewer", role="member", default_node="windows")
    db.grant_node("viewer", "windows", can_write=False, can_delete=False)

    app = create_gateway_app(cfg, db=db, http_client=httpx.AsyncClient(transport=httpx.MockTransport(handler)), enable_monitor=False)
    with TestClient(app) as client:
        view_token = client.post("/api/v2/auth/login", json={"username": "viewer", "password": "pass1234"}).json()["tokens"]["access_token"]
        mem_token = client.post("/api/v2/auth/login", json={"username": "member", "password": "pass1234"}).json()["tokens"]["access_token"]
        adm_token = client.post("/api/v2/auth/login", json={"username": "admin", "password": "pass1234"}).json()["tokens"]["access_token"]

        r_view1 = client.post("/api/v2/nodes/windows/engine/restart", headers={"Authorization": f"Bearer {view_token}"})
        assert r_view1.status_code == 403
        r_view2 = client.post(
            "/api/v2/nodes/windows/account/oauth/relay",
            headers={"Authorization": f"Bearer {view_token}"},
            json={"callback_url": "http://127.0.0.1:41234/callback?code=xyz"},
        )
        assert r_view2.status_code == 403
        r_view3 = client.post(
            "/api/v2/nodes/windows/account/oauth/start",
            headers={"Authorization": f"Bearer {view_token}"},
        )
        assert r_view3.status_code == 403
        r_view4 = client.post(
            "/api/v2/nodes/windows/account/oauth/complete",
            headers={"Authorization": f"Bearer {view_token}"},
            json={"code_or_url": "4/0AdQt8q-xyz"},
        )
        assert r_view4.status_code == 403

        r_mem1 = client.post("/api/v2/nodes/windows/engine/restart", headers={"Authorization": f"Bearer {mem_token}"})
        assert r_mem1.status_code == 200
        assert r_mem1.json()["ok"] is True

        r_adm1 = client.post("/api/v2/nodes/windows/engine/restart", headers={"Authorization": f"Bearer {adm_token}"})
        assert r_adm1.status_code == 200
        assert r_adm1.json()["ok"] is True

        r_adm2 = client.post(
            "/api/v2/nodes/windows/account/oauth/relay",
            headers={"Authorization": f"Bearer {adm_token}"},
            json={"callback_url": "http://127.0.0.1:41234/callback?code=xyz"},
        )
        assert r_adm2.status_code == 200
        assert r_adm2.json()["ok"] is True

        r_adm3 = client.post(
            "/api/v2/nodes/windows/account/oauth/start",
            headers={"Authorization": f"Bearer {adm_token}"},
        )
        assert r_adm3.status_code == 200
        assert r_adm3.json()["ok"] is True
        assert r_adm3.json()["resolved_target_type"] == "account"

        r_adm4 = client.post(
            "/api/v2/nodes/windows/account/oauth/complete",
            headers={"Authorization": f"Bearer {adm_token}"},
            json={"code_or_url": "4/0AdQt8q-xyz", "auto_restart_engine": True},
        )
        assert r_adm4.status_code == 200
        assert r_adm4.json()["ok"] is True

        assert "/agent/engine/restart" in called
        assert "/agent/account/oauth/relay" in called
        assert "/agent/account/oauth/start" in called
        assert "/agent/account/oauth/complete" in called


def test_validate_google_oauth_url_rejects_truncated_or_box_chars() -> None:
    valid = (
        "https://accounts.google.com/o/oauth2/v2/auth?"
        "client_id=1071006060591-tmhssin2h21lcre235vtolojh4g403ep.apps.googleusercontent.com"
        "&redirect_uri=http%3A%2F%2Flocalhost%3A45678%2Foauth-callback"
        "&response_type=code&scope=openid&state=xyz"
    )
    assert validate_google_oauth_url(valid)
    assert not validate_google_oauth_url("https://accounts.google.com/v3/signin/accountchooser?client_id=123")
    assert not validate_google_oauth_url(valid + "│")
    assert not validate_google_oauth_url("http://accounts.google.com/o/oauth2/v2/auth?client_id=1&redirect_uri=x&response_type=code")


def test_extract_google_oauth_url_prefers_osc8_and_strips_box_chars() -> None:
    full_url = (
        "https://accounts.google.com/o/oauth2/v2/auth?"
        "client_id=1071006060591-abc.apps.googleusercontent.com"
        "&redirect_uri=http%3A%2F%2Flocalhost%3A55123%2Foauth-callback"
        "&response_type=code&state=test_state_999"
    )
    raw = (
        f"\x1b]8;;{full_url}\x07Click to sign in\x1b]8;;\x07\r\n"
        "│ https://accounts.google.com/o/oauth2/v2/auth?client_id=107 │\r\n"
    )
    assert extract_google_oauth_url(raw) == full_url


@pytest.mark.skipif(sys.platform != "win32", reason="Windows rundll32 shim test")
def test_windows_rundll32_shim_captures_exact_oauth_url(tmp_path) -> None:
    shim_exe = _ensure_windows_rundll32_shim()
    assert shim_exe is not None and shim_exe.is_file()
    capture_file = tmp_path / "captured_url.txt"
    expected_url = (
        "https://accounts.google.com/o/oauth2/v2/auth?"
        "access_type=offline&client_id=1071006060591-test.apps.googleusercontent.com"
        "&redirect_uri=http%3A%2F%2Flocalhost%3A48912%2Foauth-callback"
        "&response_type=code&scope=openid+email&state=a%26b%3Dc"
    )
    env = os.environ.copy()
    env["AGY_OAUTH_CAPTURE_FILE"] = str(capture_file)
    proc = subprocess.run(
        [str(shim_exe), "url.dll,FileProtocolHandler", expected_url],
        env=env,
        capture_output=True,
        timeout=10.0,
        check=False,
    )
    assert proc.returncode == 0
    assert capture_file.read_text(encoding="utf-8") == expected_url


@pytest.mark.asyncio
async def test_deck_provider_headless_env_and_usage_command(tmp_path, monkeypatch) -> None:
    monkeypatch.setenv("DISPLAY", ":0")
    monkeypatch.setenv("WAYLAND_DISPLAY", "wayland-0")
    monkeypatch.setenv("XDG_CURRENT_DESKTOP", "KDE")
    monkeypatch.setenv("SSH_CONNECTION", "1.2.3.4 1234 5.6.7.8 22")
    monkeypatch.setenv("DBUS_SESSION_BUS_ADDRESS", "unix:path=/run/user/1000/bus")
    fake_bin = tmp_path / "agy"
    fake_bin.write_text("#!/bin/sh\n", encoding="utf-8")

    cfg = AgentConfig(
        internal_secret="test-internal-secret-0123456789",
        agy_bin=str(fake_bin),
        brain_dir=str(tmp_path / "brain"),
        db_path=str(tmp_path / "db.sqlite"),
        default_workspace=str(tmp_path),
    )
    provider = DeckEngineProvider(cfg, RootRegistry([]))
    env = provider._build_headless_cli_env()
    assert "DISPLAY" not in env
    assert "WAYLAND_DISPLAY" not in env
    assert "XDG_CURRENT_DESKTOP" not in env
    assert "SSH_CONNECTION" not in env
    assert env["DBUS_SESSION_BUS_ADDRESS"] == "unix:path=/run/user/1000/bus"

    recorded_args: list[list[str]] = []

    async def fake_run_cli_query(args: list[str], timeout: float = 15.0) -> str:
        recorded_args.append(args)
        return "Gemini Models\tFive Hour Limit Remaining\t96%\t2026-12-08T09:00:05Z"

    monkeypatch.setattr(provider, "_run_cli_query", fake_run_cli_query)
    quota = await provider.fetch_quota(force=True)
    assert recorded_args == [["usage"]]
    assert len(quota.groups) == 1
    assert quota.groups[0].buckets[0].remaining_fraction == pytest.approx(0.96)


def test_pty_session_start_posix_opens_pty_and_applies_unset_env(tmp_path, monkeypatch) -> None:
    import types
    from agy_hub.agent.terminal import PtySession

    fake_pty = types.SimpleNamespace(openpty=lambda: (101, 102))
    fake_fcntl = types.SimpleNamespace(ioctl=lambda *a, **kw: 0)
    fake_termios = types.SimpleNamespace(TIOCSWINSZ=0x5414)
    monkeypatch.setitem(sys.modules, "pty", fake_pty)
    monkeypatch.setitem(sys.modules, "fcntl", fake_fcntl)
    monkeypatch.setitem(sys.modules, "termios", fake_termios)
    monkeypatch.setenv("SSH_CONNECTION", "1.2.3.4 10 5.6.7.8 22")

    captured: dict[str, object] = {}

    class _FakeProc:
        pid = 9999

        def poll(self):
            return 0

    def fake_popen(argv, **kwargs):
        captured["argv"] = argv
        captured["stdin"] = kwargs.get("stdin")
        captured["env"] = kwargs.get("env")
        return _FakeProc()

    monkeypatch.setattr(subprocess, "Popen", fake_popen)
    monkeypatch.setattr(os, "close", lambda fd: None)
    monkeypatch.setattr(os, "set_blocking", lambda fd, flag: None, raising=False)

    class _FakeLoop:
        def add_reader(self, fd, cb):
            captured["reader_fd"] = fd

    sess = PtySession(
        cwd=tmp_path,
        command_argv=["/usr/local/bin/agy"],
        extra_env={"BROWSER": "/tmp/xdg-open"},
        unset_env={"SSH_CONNECTION"},
    )
    sess._loop = _FakeLoop()  # type: ignore[assignment]
    sess._start_posix()

    assert captured["stdin"] == 102
    assert captured["reader_fd"] == 101
    env = captured["env"]
    assert isinstance(env, dict)
    assert "SSH_CONNECTION" not in env
    assert env["BROWSER"] == "/tmp/xdg-open"


@pytest.mark.asyncio
async def test_start_switch_ignores_transient_not_signed_in_flash_and_logs_out(
    tmp_path, monkeypatch
) -> None:
    import asyncio
    from pathlib import Path
    from agy_hub.agent import account_oauth

    expected_url = (
        "https://accounts.google.com/o/oauth2/v2/auth?"
        "access_type=offline&client_id=1071006060591-test.apps.googleusercontent.com"
        "&redirect_uri=http%3A%2F%2Flocalhost%3A49152%2Foauth-callback"
        "&response_type=code&scope=openid&state=win_state_ok"
    )
    writes: list[str] = []
    capture_files: list[str] = []

    class _FakePtySession:
        def __init__(self, *, cwd, cols=96, rows=28, platform_name="", command_argv=None, extra_env=None, unset_env=None):
            self.extra_env = dict(extra_env or {})
            capture_files.append(self.extra_env.get("AGY_OAUTH_CAPTURE_FILE", ""))
            self._on_output = None
            self._on_exit = None
            self._closed = False
            self._stage = "init"
            self._typed = ""

        def start(self, loop, on_output, on_exit):
            self._on_output = on_output
            self._on_exit = on_exit
            on_output("Welcome to the Antigravity CLI. You are currently not signed in.\n ⣷ Signing in...")

            async def _delayed_redraw():
                await asyncio.sleep(0.15)
                if not self._closed:
                    on_output("\nAntigravity CLI 1.5.26\nlimember417@gmail.com\n>\n? for shortcuts\n")

            loop.create_task(_delayed_redraw())

        def write(self, data: str) -> None:
            writes.append(data)
            self._typed += data
            if self._stage == "init" and "/logout" in self._typed and data == "\r":
                self._stage = "logged_out"
                if self._on_output:
                    self._on_output("\nSelect login method:\n > 1. Google OAuth\n2. Use a Google Cloud project\n")
            elif self._stage == "logged_out" and data == "\r":
                self._stage = "oauth_started"
                cap = self.extra_env.get("AGY_OAUTH_CAPTURE_FILE", "")
                if cap:
                    Path(cap).write_text(expected_url, encoding="utf-8")

        def close(self) -> None:
            self._closed = True

    fake_bin = tmp_path / "agy.exe"
    fake_bin.write_text("", encoding="utf-8")
    monkeypatch.setattr(account_oauth, "discover_agy_cli_binary", lambda: fake_bin)
    monkeypatch.setattr(account_oauth, "PtySession", _FakePtySession)

    mgr = account_oauth.AccountOAuthManager(cwd=tmp_path, platform_name="windows")
    res = await mgr.start_switch()
    try:
        assert res.ok is True
        assert res.auth_url == expected_url
        assert res.mode == "localhost_callback"
        assert "/logout" in writes
    finally:
        mgr._close_pty_sync(keep_shim=False)


@pytest.mark.asyncio
async def test_complete_switch_rejects_pre_failed_session_and_does_not_restart_ide(tmp_path) -> None:
    import time
    from agy_hub.agent.account_oauth import AccountOAuthManager
    from agy_hub.common.schemas import ActionAckResponse

    class _DummyPty:
        def __init__(self):
            self.writes: list[str] = []

        def write(self, data: str) -> None:
            self.writes.append(data)

        def close(self) -> None:
            pass

    mgr = AccountOAuthManager(cwd=tmp_path, platform_name="windows")
    dummy_pty = _DummyPty()
    mgr._pty = dummy_pty  # type: ignore[assignment]
    mgr._started_at = time.monotonic()
    mgr._buffer = (
        "Got an error: token exchange failed: oauth2: \"invalid_grant\"\n"
        "Press any key to go back.\n"
    )
    restarted = False

    async def _restart():
        nonlocal restarted
        restarted = True
        return ActionAckResponse(ok=True, message="restarted")

    res = await mgr.complete_switch("4/0A_some_code", on_restart_engine=_restart)
    assert res.ok is False
    assert not restarted
    assert dummy_pty.writes == []


@pytest.mark.asyncio
async def test_complete_switch_requires_positive_auth_confirmation_before_restart(tmp_path, monkeypatch) -> None:
    import time
    from agy_hub.agent.account_oauth import AccountOAuthManager
    from agy_hub.common.schemas import ActionAckResponse

    class _DummyPty:
        def __init__(self, mgr: AccountOAuthManager, reply: str):
            self._mgr = mgr
            self._reply = reply

        def write(self, data: str) -> None:
            if data == "\r":
                self._mgr._buffer += self._reply

        def close(self) -> None:
            pass

    restarted = 0

    async def _restart():
        nonlocal restarted
        restarted += 1
        return ActionAckResponse(ok=True, message="已重启 IDE")

    # 1. "Welcome ... You are currently not signed in." must NOT be treated as authenticated!
    mgr = AccountOAuthManager(cwd=tmp_path, platform_name="windows")
    mgr.COMPLETE_SETTLE_TIMEOUT_SECONDS = 0.5
    mgr._pty = _DummyPty(mgr, "\nWelcome to the Antigravity CLI. You are currently not signed in.\nSelect login method:\n")  # type: ignore[assignment]
    mgr._started_at = time.monotonic()
    res_fail = await mgr.complete_switch("4/0A_code_1", on_restart_engine=_restart)
    assert res_fail.ok is False
    assert restarted == 0

    # 2. Genuine signed-in message succeeds and triggers IDE restart.
    mgr2 = AccountOAuthManager(cwd=tmp_path, platform_name="windows")
    mgr2._pty = _DummyPty(mgr2, "\nAuthenticated successfully as bob.cli@example.com\n")  # type: ignore[assignment]
    mgr2._started_at = time.monotonic()
    res_ok = await mgr2.complete_switch("4/0A_code_2", on_restart_engine=_restart)
    assert res_ok.ok is True
    assert restarted == 1
