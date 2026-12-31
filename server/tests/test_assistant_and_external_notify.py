"""Tests for external notification channels (QQ/Discord DM) and Personal Assistant gateway/agent routes."""

from __future__ import annotations

import sqlite3
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.assistant import AssistantPaths, AssistantService
from agy_hub.agent.config import AgentConfig
from agy_hub.common.schemas import UserPermissionGrant
from agy_hub.common.sandbox import RootRegistry
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.notifier import DiscordNotificationMonitor
from agy_hub.gateway.registry import NodeRegistryManager
from tests.conftest import FakeEngineProvider


@pytest.mark.asyncio
async def test_external_command_notifier_test_and_dispatch(tmp_path: Path) -> None:
    sent: list[tuple[str, str, str, str]] = []

    async def fake_cmd_sender(cmd: str, channel: str, title: str, message: str) -> tuple[bool, str]:
        sent.append((cmd, channel, title, message))
        return True, f"sent {channel}"

    cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret="test-shared-secret-at-least-32-chars-long",
        notify_command="/usr/local/bin/agy-notify",
        notify_channels=["qq", "discord"],
        nodes={"deck": NodeConfig(name="Steam Deck", base_url="http://127.0.0.1:8769", is_local=True)},
    )
    registry = NodeRegistryManager(cfg.nodes, http_client=httpx.AsyncClient())
    monitor = DiscordNotificationMonitor(
        cfg,
        registry=registry,
        http_client=httpx.AsyncClient(),
        command_sender=fake_cmd_sender,
    )
    assert monitor.command_enabled is True
    assert monitor.is_enabled is True

    ok_single, msg_single = await monitor.send_test_notification(channel="qq")
    assert ok_single is True
    assert "sent qq" in msg_single
    assert len(sent) == 1
    assert sent[0][1] == "qq"

    sent.clear()
    ok_all, _ = await monitor.send_test_notification()
    assert ok_all is True
    assert [row[1] for row in sent] == ["qq", "discord"]


@pytest.mark.asyncio
async def test_assistant_service_graceful_unavailable_and_db_read(tmp_path: Path) -> None:
    missing_paths = AssistantPaths(
        webclass_bin=tmp_path / "missing_wc",
        mail_db=tmp_path / "missing.sqlite3",
        mail_runner=tmp_path / "missing_run.py",
        mail_runtime_dir=tmp_path / "runtime",
        quota_bin=tmp_path / "missing_quota",
    )
    svc_empty = AssistantService(paths=missing_paths)
    assert await svc_empty.get_overview() == {"available": False}

    db_path = tmp_path / "mail.sqlite3"
    conn = sqlite3.connect(str(db_path))
    conn.execute("CREATE TABLE accounts (account TEXT, last_read_success TEXT, last_organize_success TEXT)")
    conn.execute("INSERT INTO accounts VALUES ('personal', '2026-12-06T08:00:00+09:00', '2026-12-06T08:01:00+09:00')")
    conn.execute(
        "CREATE TABLE items (id TEXT, title TEXT, status TEXT, deadline TEXT, event_at TEXT, event_start TEXT, source_kind TEXT)"
    )
    conn.execute(
        "INSERT INTO items VALUES ('ev1', '【生活】测试日程', 'registered', '', '2099-12-09T11:00:00+09:00', '2099-12-09T11:00:00+09:00', 'manual_entry')"
    )
    conn.commit()
    conn.close()

    svc = AssistantService(
        paths=AssistantPaths(
            webclass_bin=tmp_path / "missing_wc",
            mail_db=db_path,
            mail_runner=tmp_path / "missing_run.py",
            mail_runtime_dir=tmp_path / "runtime",
            quota_bin=tmp_path / "missing_quota",
        )
    )
    ov = await svc.get_overview()
    assert ov["available"] is True
    assert ov["mail"]["available"] is True
    assert ov["mail"]["active_todos"] == 1
    assert ov["mail"]["accounts"][0]["account"] == "personal"


def test_gateway_assistant_silent_routing_and_rbac(tmp_path: Path) -> None:
    secret = "test-shared-secret-at-least-32-chars-long"
    agent_cfg = AgentConfig(internal_secret=secret, platform="linux")
    brain_dir = tmp_path / "brain"
    scratch_dir = tmp_path / "scratch"
    brain_dir.mkdir()
    scratch_dir.mkdir()
    registry = RootRegistry()
    provider = FakeEngineProvider(agent_cfg, registry, brain_dir, tmp_path / "state.vscdb", scratch_dir)
    agent_app = create_agent_app(agent_cfg, provider=provider, registry=registry)
    agent_app.state.assistant_service = AssistantService(
        paths=AssistantPaths(
            webclass_bin=tmp_path / "no_wc",
            mail_db=tmp_path / "no_mail.db",
            mail_runner=tmp_path / "no_run.py",
            mail_runtime_dir=tmp_path / "rt",
            quota_bin=tmp_path / "no_q",
        )
    )

    transport = httpx.ASGITransport(app=agent_app)
    http_client = httpx.AsyncClient(transport=transport, base_url="http://agent.local")

    db = HubDatabase(tmp_path / "hub.db")
    db.create_user(
        username="viewer",
        password="viewer-password-123",
        display_name="Viewer",
        role="member",
        default_node="deck",
        grants=[UserPermissionGrant(node_id="deck", can_write=False, can_delete=False)],
    )
    gw_cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret=secret,
        assistant_node="deck",
        nodes={"deck": NodeConfig(name="Steam Deck", base_url="http://agent.local", is_local=True)},
    )
    gw_app = create_gateway_app(gw_cfg, db=db, http_client=http_client, enable_monitor=False)

    with TestClient(gw_app) as client:
        tok = client.post(
            "/api/v2/auth/login",
            json={"username": "viewer", "password": "viewer-password-123"},
        ).json()["tokens"]["access_token"]
        headers = {"Authorization": f"Bearer {tok}"}

        r_ov = client.get("/api/v2/assistant/overview", headers=headers)
        assert r_ov.status_code == 200
        assert r_ov.json()["available"] is False

        r_act = client.post("/api/v2/assistant/action", headers=headers, json={"action": "mail_organize"})
        assert r_act.status_code == 403


@pytest.mark.asyncio
async def test_external_command_per_node_routing_isolates_recipients(monkeypatch: pytest.MonkeyPatch) -> None:
    import asyncio
    from agy_hub.gateway.config import NotifyRouteTarget

    sent: list[tuple[str, str, str]] = []

    async def fake_cmd_sender(_cmd: str, channel: str, title: str, _message: str, to: str = "") -> tuple[bool, str]:
        sent.append((channel, to, title))
        return True, f"sent {channel}"

    cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret="test-shared-secret-at-least-32-chars-long",
        notify_command="/usr/local/bin/agy-notify",
        notify_channels=["qq", "discord"],
        notify_node_routes={
            "alice_pc": [NotifyRouteTarget(channel="qq", to="00000000000000000000000000000001")],
            "silent_node": [],
        },
        nodes={
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:8765"),
            "alice_pc": NodeConfig(name="Alice PC", base_url="http://127.0.0.1:8766"),
            "silent_node": NodeConfig(name="Silent Node", base_url="http://127.0.0.1:8767"),
        },
    )
    registry = NodeRegistryManager(cfg.nodes, http_client=httpx.AsyncClient())
    monitor = DiscordNotificationMonitor(
        cfg,
        registry=registry,
        http_client=httpx.AsyncClient(),
        command_sender=fake_cmd_sender,
    )

    assert monitor._resolve_command_targets("alice_pc") == [("qq", "00000000000000000000000000000001")]
    assert monitor._resolve_command_targets("windows") == [("qq", ""), ("discord", "")]
    assert monitor._resolve_command_targets("silent_node") == []
    assert monitor._is_command_node_allowed("silent_node") is False

    await monitor._dispatch_notification(
        node_id="alice_pc",
        node_cfg=cfg.nodes["alice_pc"],
        title="[Alice PC] 任务已完成",
        description="done",
        ntfy_hint="done",
        color=0x10B981,
        ntfy_priority=3,
        ntfy_tags=["white_check_mark"],
        event_label="completion",
        session_title="测试会话",
    )
    assert sent == [("qq", "00000000000000000000000000000001", "[Alice PC] 任务已完成")]

    sent.clear()
    await monitor._dispatch_notification(
        node_id="windows",
        node_cfg=cfg.nodes["windows"],
        title="[Windows PC] 任务已完成",
        description="done",
        ntfy_hint="done",
        color=0x10B981,
        ntfy_priority=3,
        ntfy_tags=["white_check_mark"],
        event_label="completion",
        session_title="测试会话",
    )
    assert sent == [("qq", "", "[Windows PC] 任务已完成"), ("discord", "", "[Windows PC] 任务已完成")]

    sent.clear()
    await monitor._dispatch_notification(
        node_id="silent_node",
        node_cfg=cfg.nodes["silent_node"],
        title="[Silent] 任务已完成",
        description="done",
        ntfy_hint="done",
        color=0x10B981,
        ntfy_priority=3,
        ntfy_tags=["white_check_mark"],
        event_label="completion",
        session_title="测试会话",
    )
    assert sent == []

    # Verify subprocess argv includes --to only when non-empty
    captured_argvs: list[tuple[str, ...]] = []

    class _FakeProc:
        returncode = 0

        async def communicate(self, input: bytes | None = None) -> tuple[bytes, bytes]:
            return b"ok", b""

    async def fake_exec(*argv: str, **_kwargs: object) -> _FakeProc:
        captured_argvs.append(argv)
        return _FakeProc()

    monkeypatch.setattr(asyncio, "create_subprocess_exec", fake_exec)
    real_monitor = DiscordNotificationMonitor(cfg, registry=registry, http_client=httpx.AsyncClient())
    ok1, _ = await real_monitor._post_external_channel(
        channel="qq", title="t", message="m", to="00000000000000000000000000000001"
    )
    ok2, _ = await real_monitor._post_external_channel(channel="qq", title="t", message="m", to="")
    assert ok1 is True and ok2 is True
    assert "--to" in captured_argvs[0] and "00000000000000000000000000000001" in captured_argvs[0]
    assert "--to" not in captured_argvs[1]


@pytest.mark.asyncio
async def test_qq_concise_hint_and_notification_channel_toggles(tmp_path: Path) -> None:
    sent: list[tuple[str, str]] = []

    async def fake_cmd_sender(_cmd: str, channel: str, _title: str, message: str, _to: str = "") -> tuple[bool, str]:
        sent.append((channel, message))
        return True, f"sent {channel}"

    cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret="test-shared-secret-at-least-32-chars-long",
        notify_command="/usr/local/bin/agy-notify",
        notify_channels=["qq", "discord"],
        ntfy_url="https://ntfy.sh/test-topic",
        discord_webhook_url="https://discord.com/api/webhooks/123456/abcdef",
        nodes={"windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:8765")},
    )
    registry = NodeRegistryManager(cfg.nodes, http_client=httpx.AsyncClient())
    monitor = DiscordNotificationMonitor(
        cfg,
        registry=registry,
        http_client=httpx.AsyncClient(),
        command_sender=fake_cmd_sender,
    )

    await monitor._dispatch_notification(
        node_id="windows",
        node_cfg=cfg.nodes["windows"],
        title="[Windows PC] 任务已完成",
        description="这是一段非常长的模型回复正文，不应该直接塞进 QQ 通知里。",
        ntfy_hint="任务已执行完毕，请打开客户端查看。",
        color=0x10B981,
        ntfy_priority=3,
        ntfy_tags=["white_check_mark"],
        event_label="completion",
        session_title="测试会话",
    )
    qq_msg = next(msg for ch, msg in sent if ch == "qq")
    dc_msg = next(msg for ch, msg in sent if ch == "discord")
    assert "任务已执行完毕，请打开客户端查看。" in qq_msg
    assert "不应该直接塞进 QQ" not in qq_msg
    assert "不应该直接塞进 QQ" in dc_msg

    # Verify Gateway config API updates channel toggles cleanly
    db = HubDatabase(tmp_path / "hub_notify.db")
    db.create_user(
        username="admin_u",
        password="AdminPassword!123",
        display_name="Admin",
        role="admin",
        default_node="windows",
    )
    gw_app = create_gateway_app(cfg, db=db, enable_monitor=False)
    with TestClient(gw_app) as client:
        tok = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123"},
        ).json()["tokens"]["access_token"]
        hdr = {"Authorization": f"Bearer {tok}"}

        st0 = client.get("/api/v2/notifications/status", headers=hdr).json()
        assert st0["available_external_channels"] == ["qq", "discord"]
        assert st0["external_channels"] == ["qq", "discord"]
        assert st0["ntfy_enabled"] is True
        assert st0["discord_webhook_enabled"] is True

        upd = client.put(
            "/api/v2/notifications/config",
            headers=hdr,
            json={"external_channels": ["discord"], "ntfy_enabled": False, "discord_webhook_enabled": False},
        )
        assert upd.status_code == 200
        d = upd.json()
        assert d["external_channels"] == ["discord"]
        assert d["ntfy_enabled"] is False
        assert d["discord_webhook_enabled"] is False
    db.close()


def test_assistant_three_plugins_settings_read_mask_and_update(tmp_path: Path) -> None:
    import json
    from agy_hub.agent.assistant import AssistantPaths, AssistantService

    wc_cfg = tmp_path / "webclass" / "config.json"
    wc_cfg.parent.mkdir(parents=True)
    wc_cfg.write_text(
        json.dumps(
            {
                "timezone": "Asia/Tokyo",
                "daily_time": "19:00",
                "webclass_entry": "https://example.edu/webclass/",
                "enable_schedule_after_acceptance": False,
                "auth": {"username": "243757", "password": "SuperSecretPassword"},
                "rclone": {"remote": "gdrive:", "root_folder_id": "root123"},
                "shared_state_id": "st1",
                "shared_report_id": "rp1",
            }
        ),
        encoding="utf-8",
    )

    mail_dir = tmp_path / "mail"
    (mail_dir / "tokens").mkdir(parents=True)
    (mail_dir / "tokens" / "personal-token.json").write_text("{}", encoding="utf-8")
    mail_cfg = mail_dir / "config.json"
    mail_cfg.write_text(
        json.dumps(
            {
                "daily_time": "09:00",
                "timezone": "Asia/Tokyo",
                "dry_run": False,
                "trash_enabled": True,
                "permanent_delete_allowed": False,
                "initial_lookback_days": 7,
                "incremental_overlap_hours": 48,
                "priority_hours": 72,
                "delivery": {"enabled": True},
                "backup": {"enabled": False, "existing_remote": "gdrive:"},
                "accounts": {
                    "personal": {"email": "a@example.com", "enabled": True},
                    "school": {"email": "b@example.edu", "enabled": True},
                },
            }
        ),
        encoding="utf-8",
    )

    quota_astr = tmp_path / "astr_quota.json"
    quota_local = tmp_path / "local_quota.json"
    quota_astr.write_text(
        json.dumps(
            {
                "api_keys": ["tvly-dev-1234567890abcdef"],
                "alert_thresholds": {"tavily_min_remaining": 100},
            }
        ),
        encoding="utf-8",
    )

    paths = AssistantPaths(
        webclass_bin=tmp_path / "missing-wc",
        mail_db=tmp_path / "missing.sqlite3",
        mail_runner=tmp_path / "missing.py",
        mail_runtime_dir=mail_dir,
        quota_bin=tmp_path / "missing-quota",
        webclass_config=wc_cfg,
        mail_config=mail_cfg,
        quota_local_config=quota_local,
        quota_astr_config=quota_astr,
    )
    svc = AssistantService(paths=paths)
    s0 = svc.get_settings_sync()
    assert s0["available"] is True
    # Secrets must never leak in plaintext
    dumped = json.dumps(s0)
    assert "SuperSecretPassword" not in dumped
    assert "tvly-dev-1234567890abcdef" not in dumped
    assert s0["webclass"]["has_password"] is True
    assert s0["mail"]["accounts"][0]["token_ready"] is True

    # Add & remove quota key + threshold
    tavily_before = next(x for x in s0["quota"]["services"] if x["service"] == "tavily")
    old_id = tavily_before["keys"][0]["id"]
    r_q = svc.update_settings_sync(
        "quota",
        {
            "add_keys": {"tavily": ["tvly-new-999999999999"]},
            "remove_key_ids": {"tavily": [old_id]},
            "thresholds": {"tavily_min_remaining": 250},
        },
    )
    assert r_q["ok"] is True
    saved_q = json.loads(quota_local.read_text(encoding="utf-8"))
    assert saved_q["api_keys"] == ["tvly-new-999999999999"]
    assert saved_q["alert_thresholds"]["tavily_min_remaining"] == 250.0

    # Update webclass without password keeps existing password
    r_wc = svc.update_settings_sync("webclass", {"daily_time": "20:30", "enable_schedule_after_acceptance": True})
    assert r_wc["ok"] is True
    saved_wc = json.loads(wc_cfg.read_text(encoding="utf-8"))
    assert saved_wc["daily_time"] == "20:30"
    assert saved_wc["auth"]["password"] == "SuperSecretPassword"

    # Update mail
    r_m = svc.update_settings_sync(
        "mail",
        {"dry_run": True, "priority_hours": 96, "accounts": [{"name": "school", "enabled": False}]},
    )
    assert r_m["ok"] is True
    saved_m = json.loads(mail_cfg.read_text(encoding="utf-8"))
    assert saved_m["dry_run"] is True
    assert saved_m["priority_hours"] == 96
    assert saved_m["permanent_delete_allowed"] is False
    assert saved_m["accounts"]["school"]["enabled"] is False
