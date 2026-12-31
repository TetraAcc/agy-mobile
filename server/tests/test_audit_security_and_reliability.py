"""Regression tests for security, concurrency, and reliability audit fixes."""

from __future__ import annotations

import asyncio
import hashlib
import json
import zipfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.power import NodePowerManager
from agy_hub.agent.updater import NodeSelfUpdater, _build_portable_update_ps_script
from agy_hub.agent.watcher import SessionEventHub
from agy_hub.common.office_preview import (
    MAX_XML_MEMBER_BYTES,
    OfficePreviewError,
    extract_office_preview_markdown,
)
from agy_hub.common.sandbox import RootRegistry, SandboxError, strip_file_uri
from agy_hub.common.schemas import (
    SessionTreeResponse,
    UserPermissionGrant,
    UserProfile,
)
from agy_hub.common.security import (
    NonceReplayCache,
    sign_internal_request,
    verify_internal_request,
)
from agy_hub.common.session_diff import extract_session_changes
from agy_hub.common.session_inspect import list_session_artifacts
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig, normalize_discord_webhook_url
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.registry import NodeRegistryManager
from agy_hub.gateway.updater import GatewayUpdater
from agy_hub.gateway.widget import _extract_top_quotas, load_calendar_summary
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET, write_transcript_step


def test_sandbox_readonly_write_blocked_and_null_byte_unquote_rejected(tmp_path: Path) -> None:
    ro_dir = tmp_path / "ro_ws"
    ro_dir.mkdir()
    sample = ro_dir / "note.txt"
    sample.write_text("original", encoding="utf-8")

    reg = RootRegistry({"ws_ro": str(ro_dir)})
    reg.register_root("ws_ro", ro_dir, name="RO", readonly=True)

    with pytest.raises(SandboxError) as exc_info:
        reg.write_text_file("ws_ro", "note.txt", "hacked")
    assert exc_info.value.status_code == 403
    assert sample.read_text(encoding="utf-8") == "original"

    with pytest.raises(SandboxError):
        strip_file_uri("notes%00.txt")


def test_session_diff_and_artifacts_block_session_id_traversal(tmp_path: Path) -> None:
    brain = tmp_path / "brain"
    brain.mkdir()
    secret_file = tmp_path / "outside.md"
    secret_file.write_text("secret", encoding="utf-8")

    assert list_session_artifacts(brain, "..").items == []
    assert list_session_artifacts(brain, ".").items == []
    assert list_session_artifacts(brain, "../outside").items == []
    assert extract_session_changes(brain, "..").files == []
    assert extract_session_changes(brain, ".").files == []


def test_office_preview_blocks_zip_bomb_member(tmp_path: Path) -> None:
    docx_path = tmp_path / "bomb.docx"
    # Highly compressible XML exceeding MAX_XML_MEMBER_BYTES
    huge_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        "<w:body><w:p><w:r><w:t>" + ("A" * (MAX_XML_MEMBER_BYTES + 4096)) + "</w:t></w:r></w:p></w:body>"
        "</w:document>"
    ).encode("utf-8")
    with zipfile.ZipFile(docx_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("word/document.xml", huge_xml)

    with pytest.raises(OfficePreviewError) as exc_info:
        extract_office_preview_markdown(docx_path)
    assert exc_info.value.status_code == 413


def test_internal_hmac_v2_blocks_query_body_tamper_and_nonce_replay() -> None:
    cache = NonceReplayCache(max_entries=128)
    body = b'{"action":"shutdown"}'
    body_sha = hashlib.sha256(body).hexdigest()
    headers = sign_internal_request(
        TEST_INTERNAL_SECRET,
        "POST",
        "/agent/power/execute",
        "admin",
        '{"can_write":true,"can_delete":true,"role":"admin"}',
        query="force=false",
        body_sha256=body_sha,
    )

    ok, _ = verify_internal_request(
        TEST_INTERNAL_SECRET,
        "POST",
        "/agent/power/execute",
        headers,
        query="force=false",
        body_bytes=body,
        nonce_cache=cache,
    )
    assert ok is True

    # Replay with identical nonce must fail
    ok_replay, reason = verify_internal_request(
        TEST_INTERNAL_SECRET,
        "POST",
        "/agent/power/execute",
        headers,
        query="force=false",
        body_bytes=body,
        nonce_cache=cache,
    )
    assert ok_replay is False
    assert "replay" in str(reason).lower()

    # Tampered query must fail
    headers2 = sign_internal_request(
        TEST_INTERNAL_SECRET,
        "POST",
        "/agent/power/execute",
        "admin",
        '{"can_write":true,"can_delete":true,"role":"admin"}',
        query="force=false",
        body_sha256=body_sha,
    )
    ok_q, _ = verify_internal_request(
        TEST_INTERNAL_SECRET,
        "POST",
        "/agent/power/execute",
        headers2,
        query="force=true",
        body_bytes=body,
        nonce_cache=cache,
    )
    assert ok_q is False

    # Tampered body must fail
    ok_b, _ = verify_internal_request(
        TEST_INTERNAL_SECRET,
        "POST",
        "/agent/power/execute",
        headers2,
        query="force=false",
        body_bytes=b'{"action":"reboot"}',
        nonce_cache=cache,
    )
    assert ok_b is False


def test_gateway_proxy_blocks_assistant_settings_for_member_and_traversal_and_cswsh(tmp_path: Path) -> None:
    cfg = GatewayConfig(
        host="127.0.0.1",
        port=8768,
        db_path=str(tmp_path / "hub.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        cookie_secure=False,
        nodes={"win": NodeConfig(name="Win", base_url="http://127.0.0.1:9901")},
    )
    db = HubDatabase(cfg.db_path)
    db.create_user(
        username="member1",
        password="password123",
        role="member",
        grants=[UserPermissionGrant(node_id="win", can_write=True, can_delete=False)],
    )

    def _mock_node(_req: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json={"ok": True})

    async_client = httpx.AsyncClient(transport=httpx.MockTransport(_mock_node))
    app = create_gateway_app(cfg, db=db, http_client=async_client, enable_monitor=False)

    with TestClient(app) as client:
        login = client.post("/api/v2/auth/login", json={"username": "member1", "password": "password123"})
        assert login.status_code == 200
        token = login.json()["tokens"]["access_token"]
        hdr = {"Authorization": f"Bearer {token}"}

        # Member with write permission must NOT bypass admin check via generic node proxy
        res_asst = client.get("/api/v2/nodes/win/assistant/settings", headers=hdr)
        assert res_asst.status_code == 403
        res_asst_put = client.put("/api/v2/nodes/win/assistant/settings", headers=hdr, json={})
        assert res_asst_put.status_code == 403

        # Proxy subpath traversal and backslash must be rejected
        res_trav = client.get("/api/v2/nodes/win/files\\secret", headers=hdr)
        assert res_trav.status_code == 400
        res_encoded_dot = client.get("/api/v2/nodes/win/%2e/sessions", headers=hdr)
        assert res_encoded_dot.status_code == 400
        res_encoded_dotdot = client.get("/api/v2/nodes/win/%2e%2e/sessions", headers=hdr)
        assert res_encoded_dotdot.status_code == 400

        # Cookie-authenticated WS with cross-origin Origin header must be rejected (CSWSH)
        with pytest.raises(Exception):
            with client.websocket_connect(
                "/ws/v2/nodes/win/events",
                headers={"Origin": "https://evil.attacker.example"},
            ):
                pass


def test_discord_webhook_ssrf_host_blocked() -> None:
    with pytest.raises(ValueError):
        normalize_discord_webhook_url("http://127.0.0.1:8765/internal/health")
    with pytest.raises(ValueError):
        normalize_discord_webhook_url("http://169.254.169.254/latest/meta-data/")
    assert (
        normalize_discord_webhook_url("https://discord.com/api/webhooks/12345/token/")
        == "https://discord.com/api/webhooks/12345/token"
    )


def test_widget_calendar_fail_closed_and_quota_groups_schema(monkeypatch, tmp_path: Path) -> None:
    jst = timezone(timedelta(hours=9))
    now = datetime(2026, 12, 9, 10, 0, tzinfo=jst)

    # Generic non-admin member must NOT see admin's personal calendar/timetable
    guest = UserProfile(id=9, username="guest_user", display_name="Guest", role="member", default_node="win")
    cal = load_calendar_summary(guest, now_jst=now)
    assert cal.event_days == []
    assert cal.upcoming_events == []

    # Current QuotaResponse schema (groups[*].buckets[*].remaining_fraction) must parse cleanly
    quotas = _extract_top_quotas(
        {
            "groups": [
                {
                    "group_id": "gemini",
                    "display_name": "Gemini Pro",
                    "buckets": [{"label": "Gemini 3 Pro", "remaining_fraction": 0.84}],
                },
                {
                    "group_id": "claude",
                    "display_name": "Claude",
                    "buckets": [{"label": "Claude Opus 4.7", "remaining_fraction": 0.62}],
                },
            ]
        }
    )
    assert len(quotas) == 2
    assert quotas[0].remaining_pct == 84
    assert quotas[1].remaining_pct == 62


async def test_power_manager_probe_failure_is_fail_safe_no_false_shutdown() -> None:
    executed: list[str] = []

    class _FlakyProvider:
        platform_name = "windows"
        supports_tool_approval = False
        fail_tree = False

        async def get_session_tree(self) -> SessionTreeResponse:
            if self.fail_tree:
                raise RuntimeError("transient RPC timeout")
            return SessionTreeResponse(running_session_ids=["s1"])

        async def get_pending_approvals(self, sid: str) -> list[Any]:
            return []

    class _EmptyQueue:
        def total_pending_count(self) -> int:
            return 0

    provider = _FlakyProvider()

    async def _fake_exec(platform_name: str, action: str) -> None:
        executed.append(action)

    mgr = NodePowerManager(
        provider=provider,  # type: ignore[arg-type]
        queue_manager=_EmptyQueue(),  # type: ignore[arg-type]
        enabled=True,
        poll_interval=0.03,
        executor=_fake_exec,
    )
    await mgr.schedule(action="shutdown", armed_by="tester", settle_seconds=0.02, countdown_seconds=0.05)
    provider.fail_tree = True
    await asyncio.sleep(0.18)
    st = mgr.status()
    await mgr.shutdown()
    assert executed == []
    assert st.state == "armed"


async def test_gateway_updater_fail_safe_when_node_probe_fails(tmp_path: Path) -> None:
    cfg = GatewayConfig(
        host="127.0.0.1",
        port=8768,
        db_path=str(tmp_path / "hub.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        cookie_secure=False,
        auto_update_enabled=True,
        auto_update_idle_seconds=30,
        nodes={"win": NodeConfig(name="Win", base_url="http://127.0.0.1:9901")},
    )

    def _node_handler(req: httpx.Request) -> httpx.Response:
        if req.url.path == "/internal/health":
            return httpx.Response(200, json={"status": "healthy", "engine_alive": True})
        # Simulate timeout / 500 while busy
        return httpx.Response(503, text="busy")

    def _gh_handler(req: httpx.Request) -> httpx.Response:
        return httpx.Response(
            200,
            json={
                "tag_name": "v9.9.9",
                "assets": [
                    {"id": 1, "name": "gateway-bundle-v9.9.9.tar.gz", "browser_download_url": "https://example.invalid/gw.tar.gz", "size": 100}
                ],
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(_node_handler)) as node_client, httpx.AsyncClient(
        transport=httpx.MockTransport(_gh_handler)
    ) as gh_client:
        reg = NodeRegistryManager(cfg.nodes, http_client=node_client)
        await reg.probe_all()
        updater = GatewayUpdater(
            config=cfg,
            registry=reg,
            http_client=node_client,
            server_dir=tmp_path,
            web_dir=tmp_path / "web",
            release_http_client=gh_client,
        )
        assert await updater.tick_auto_update(now=1000.0) is False
        assert updater._idle_since is None


async def test_watcher_cleans_up_dead_state_after_task_crash(tmp_agent_env: dict[str, Any]) -> None:
    sid = "dddddddd-dddd-4ddd-8ddd-ddddddddddd1"
    write_transcript_step(
        tmp_agent_env["brain_dir"],
        sid,
        {"step_index": 1, "source": "USER", "type": "USER_INPUT", "status": "DONE", "content": "hi"},
    )
    hub = SessionEventHub(tmp_agent_env["provider"], poll_interval=0.05)

    class _FakeWs:
        def __init__(self) -> None:
            self.sent: list[str] = []

        async def send_text(self, text: str) -> None:
            self.sent.append(text)

    ws1 = _FakeWs()
    await hub.subscribe(ws1, sid)  # type: ignore[arg-type]
    assert sid in hub._sessions
    # Force-kill watcher task to simulate unexpected termination
    old_task = hub._sessions[sid].task
    assert old_task is not None
    old_task.cancel()
    try:
        await old_task
    except asyncio.CancelledError:
        pass
    await asyncio.sleep(0.02)
    assert sid not in hub._sessions

    # New subscriber must cleanly re-create a live watcher task
    ws2 = _FakeWs()
    await hub.subscribe(ws2, sid)  # type: ignore[arg-type]
    assert sid in hub._sessions
    assert hub._sessions[sid].task is not None and not hub._sessions[sid].task.done()
    await hub.shutdown()


def test_agent_updater_portable_script_has_zip_slip_guard_and_env_token(monkeypatch, tmp_path: Path) -> None:
    script = _build_portable_update_ps_script(
        zip_path=tmp_path / "update.zip",
        app_dir=tmp_path / "app",
        agent_exe=tmp_path / "app" / "agent" / "TetraSyncAgent.exe",
    )
    assert "GetFullPath" in script
    assert "Zip Slip" in script

    monkeypatch.setenv("AGY_GITHUB_TOKEN", "ghp_test_secret_value")
    env_map = NodeSelfUpdater._github_auth_git_env(["fetch", "origin"])
    assert env_map["GIT_CONFIG_COUNT"] == "1"
    assert env_map["GIT_CONFIG_KEY_0"] == "http.https://github.com/.extraheader"
    assert "AUTHORIZATION: basic " in env_map["GIT_CONFIG_VALUE_0"]


def test_gateway_v1_v2_rolling_upgrade_and_401_to_502_and_lan_http_cookie(tmp_path: Path) -> None:
    seen_versions: list[str] = []

    def _legacy_agent(req: httpx.Request) -> httpx.Response:
        if req.url.path == "/internal/health":
            return httpx.Response(200, json={"status": "healthy", "version": "3.0.3", "engine_alive": True})
        sig_ver = req.headers.get("x-hub-sig-version", "1")
        seen_versions.append(sig_ver)
        if sig_ver == "2":
            return httpx.Response(401, json={"detail": "Invalid internal request signature"})
        return httpx.Response(200, json={"ok": True, "sig_ver": sig_ver})

    def _bad_secret_agent(req: httpx.Request) -> httpx.Response:
        if req.url.path == "/internal/health":
            return httpx.Response(200, json={"status": "healthy", "version": "3.0.5", "sig_version": 2, "engine_alive": True})
        return httpx.Response(401, json={"detail": "Invalid internal request signature"})

    def _router(req: httpx.Request) -> httpx.Response:
        if req.url.host == "legacy.local":
            return _legacy_agent(req)
        return _bad_secret_agent(req)

    cfg = GatewayConfig(
        db_path=str(tmp_path / "gw.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        cookie_secure=True,
        nodes={
            "legacy": NodeConfig(name="Legacy", base_url="http://legacy.local"),
            "broken": NodeConfig(name="Broken", base_url="http://broken.local"),
        },
    )
    db = HubDatabase(cfg.db_path)
    db.create_user(
        "admin",
        "admin-pass-123",
        role="admin",
        grants=[
            UserPermissionGrant(node_id="legacy", can_write=True, can_delete=True),
            UserPermissionGrant(node_id="broken", can_write=True, can_delete=True),
        ],
    )
    app = create_gateway_app(
        cfg,
        db=db,
        http_client=httpx.AsyncClient(transport=httpx.MockTransport(_router)),
        enable_monitor=True,
    )
    with TestClient(app, base_url="http://192.0.2.21:8768") as client:
        # 1. Direct LAN HTTP login must omit Secure flag so browser keeps cookie
        login_http = client.post("/api/v2/auth/login", json={"username": "admin", "password": "admin-pass-123"})
        assert login_http.status_code == 200
        set_cookies_http = login_http.headers.get_list("set-cookie")
        assert any("agy_access=" in c for c in set_cookies_http)
        assert all("; Secure" not in c for c in set_cookies_http)
        token = login_http.json()["tokens"]["access_token"]
        hdr = {"Authorization": f"Bearer {token}"}

        # 2. Legacy 3.0.3 node automatically receives v1 signature and succeeds
        res_legacy = client.get("/api/v2/nodes/legacy/sessions", headers=hdr)
        assert res_legacy.status_code == 200
        assert res_legacy.json()["sig_ver"] == "1"

        # 3. Upstream Agent 401 (bad secret) must be translated to 502 (never 401 to browser)
        res_broken = client.get("/api/v2/nodes/broken/sessions", headers=hdr)
        assert res_broken.status_code == 502
        assert "internal authentication failed" in res_broken.json()["detail"].lower()

    # 4. HTTPS request preserves Secure flag on cookies
    with TestClient(app, base_url="https://agy.example.com") as https_client:
        login_https = https_client.post("/api/v2/auth/login", json={"username": "admin", "password": "admin-pass-123"})
        assert login_https.status_code == 200
        set_cookies_https = login_https.headers.get_list("set-cookie")
        assert any("agy_access=" in c and "secure" in c.lower() for c in set_cookies_https)
