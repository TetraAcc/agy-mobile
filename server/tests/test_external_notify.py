from __future__ import annotations

import asyncio
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig, NotifyRouteTarget
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.notifier import DiscordNotificationMonitor
from agy_hub.gateway.registry import NodeRegistryManager


@pytest.mark.asyncio
async def test_per_node_notify_routes_isolate_recipients(monkeypatch: pytest.MonkeyPatch) -> None:
    sent: list[tuple[str, str, str]] = []

    async def fake_cmd_sender(_cmd: str, channel: str, title: str, _message: str, to: str = "") -> tuple[bool, str]:
        sent.append((channel, to, title))
        return True, "ok"

    cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret="test-shared-secret-at-least-32-chars-long",
        notify_command="/usr/local/bin/agy-notify",
        notify_channels=["qq", "discord"],
        notify_command_nodes=["peer_pc", "windows"],
        notify_node_routes={
            "peer_pc": [NotifyRouteTarget(channel="qq", to="TARGET_PEER_CHANNEL_ID")],
            "windows": [
                NotifyRouteTarget(channel="qq", to=""),
                NotifyRouteTarget(channel="discord", to=""),
            ],
        },
        nodes={
            "peer_pc": NodeConfig(name="Peer PC", base_url="http://127.0.0.1:8765"),
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:8766"),
            "silent_node": NodeConfig(name="Silent", base_url="http://127.0.0.1:8767"),
        },
    )
    registry = NodeRegistryManager(cfg.nodes, http_client=httpx.AsyncClient())
    monitor = DiscordNotificationMonitor(
        cfg,
        registry=registry,
        http_client=httpx.AsyncClient(),
        command_sender=fake_cmd_sender,
    )

    assert monitor._is_command_node_allowed("peer_pc") is True
    assert monitor._is_command_node_allowed("windows") is True
    assert monitor._is_command_node_allowed("silent_node") is False

    await monitor._dispatch_notification(
        node_id="peer_pc",
        node_cfg=cfg.nodes["peer_pc"],
        title="[Peer PC] 任务已完成",
        description="done",
        ntfy_hint="done",
        color=0x10B981,
        ntfy_priority=3,
        ntfy_tags=["white_check_mark"],
        event_label="completion",
        session_title="测试会话",
    )
    assert sent == [("qq", "TARGET_PEER_CHANNEL_ID", "[Peer PC] 任务已完成")]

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
        channel="qq", title="t", message="m", to="TARGET_PEER_CHANNEL_ID"
    )
    ok2, _ = await real_monitor._post_external_channel(channel="qq", title="t", message="m", to="")
    assert ok1 is True and ok2 is True
    assert "--to" in captured_argvs[0] and "TARGET_PEER_CHANNEL_ID" in captured_argvs[0]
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
