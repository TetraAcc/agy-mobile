"""Tests for Gateway Discord Webhook offline notification monitor and HTTP endpoints."""

from __future__ import annotations

import base64
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.common.schemas import UserPermissionGrant
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.notifier import DiscordNotificationMonitor
from agy_hub.gateway.registry import NodeRegistryManager
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET


def _make_config(
    tmp_path,
    *,
    webhook_url: str = "https://discord.com/api/webhooks/123/abc",
    ntfy_url: str = "",
    ntfy_token: str = "",
    ntfy_nodes: list[str] | None = None,
    public_base_url: str = "",
    nodes: dict[str, NodeConfig] | None = None,
) -> GatewayConfig:
    return GatewayConfig(
        host="127.0.0.1",
        port=8768,
        db_path=str(tmp_path / "hub.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        cookie_secure=False,
        discord_webhook_url=webhook_url,
        ntfy_url=ntfy_url,
        ntfy_token=ntfy_token,
        ntfy_nodes=ntfy_nodes or [],
        public_base_url=public_base_url,
        notify_min_run_seconds=15.0,
        notify_ask_question_delay_seconds=10.0,
        nodes=nodes
        or {
            "win": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:9901", is_local=False),
        },
    )


async def test_discord_notifier_rules_completion_error_ask_question_and_anti_spam(tmp_path) -> None:
    cfg = _make_config(tmp_path)
    now_holder = {"t": 100.0}

    tree_state: dict[str, Any] = {
        "projects": {
            "agy_mobile": [
                {"id": "s-short", "title": "短任务", "is_running": True},
            ],
        },
        "general_sessions": [],
        "running_session_ids": ["s-short"],
    }
    messages_by_sid: dict[str, list[dict[str, Any]]] = {
        "s-short": [],
        "s-long": [],
        "s-err": [],
    }

    def handler(request: httpx.Request) -> httpx.Response:
        path = request.url.path
        if path == "/internal/health":
            return httpx.Response(200, json={"status": "healthy", "engine_alive": True})
        if path == "/agent/sessions":
            return httpx.Response(200, json=tree_state)
        for sid in ("s-short", "s-long", "s-err"):
            if path == f"/agent/sessions/{sid}/messages":
                return httpx.Response(200, json={"session_id": sid, "messages": messages_by_sid.get(sid, [])})
        return httpx.Response(404)

    sent_payloads: list[dict[str, Any]] = []

    async def fake_webhook_sender(_url: str, payload: dict[str, Any]) -> tuple[bool, str]:
        sent_payloads.append(payload)
        return True, "ok"

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        registry = NodeRegistryManager(cfg.nodes, http_client=client)
        await registry.probe_all()
        assert registry.is_node_online("win")

        monitor = DiscordNotificationMonitor(
            cfg,
            registry,
            http_client=client,
            webhook_sender=fake_webhook_sender,
            time_fn=lambda: now_holder["t"],
        )

        # 1. Initial prime scan: should establish baseline without notifying
        await monitor.poll_once()
        assert len(sent_payloads) == 0

        # 2. Short session finishes in 5s (< 15s) -> NO completion notification
        now_holder["t"] = 105.0
        tree_state["projects"]["agy_mobile"][0]["is_running"] = False
        tree_state["running_session_ids"] = []
        messages_by_sid["s-short"] = [
            {"step_index": 2, "msg_type": "PLANNER_RESPONSE", "status": "DONE", "content": "已回复"}
        ]
        await monitor.poll_once()
        assert len(sent_payloads) == 0

        # 3. Long task starts at t=110, user has active WS subscription -> finishes at t=130 -> suppressed!
        now_holder["t"] = 110.0
        tree_state["projects"]["agy_mobile"].append({"id": "s-long", "title": "长耗时任务", "is_running": True})
        tree_state["running_session_ids"] = ["s-long"]
        await monitor.poll_once()

        monitor.on_ws_subscription_change("win", "s-long", True)
        now_holder["t"] = 130.0
        tree_state["projects"]["agy_mobile"][-1]["is_running"] = False
        tree_state["running_session_ids"] = []
        messages_by_sid["s-long"] = [
            {"step_index": 5, "msg_type": "PLANNER_RESPONSE", "status": "DONE", "content": "全量测试通过"}
        ]
        await monitor.poll_once()
        assert len(sent_payloads) == 0  # suppressed because active WS client was watching

        # 4. Now unsubscribe WS and run a long task again -> >= 15s completion sends GREEN embed
        monitor.on_ws_subscription_change("win", "s-long", False)
        now_holder["t"] = 140.0
        tree_state["projects"]["agy_mobile"][-1]["is_running"] = True
        tree_state["running_session_ids"] = ["s-long"]
        messages_by_sid["s-long"] = []
        await monitor.poll_once()

        # 4a. Midway at t=142, AI triggers ask_question -> wait until 10s elapses
        now_holder["t"] = 142.0
        messages_by_sid["s-long"] = [
            {
                "step_index": 8,
                "msg_type": "PLANNER_RESPONSE",
                "status": "DONE",
                "content": "",
                "tool_calls": [
                    {
                        "name": "ask_question",
                        "args": {"questions": [{"question": "是否同步部署到 Steam Deck？"}]},
                    }
                ],
            }
        ]
        # Even if client has WS subscribed, unconfirmed ask_question >= 10s forces amber alert once
        monitor.on_ws_subscription_change("win", "s-long", True)
        await monitor.poll_once()
        assert len(sent_payloads) == 0  # only seen for 0s

        now_holder["t"] = 149.0  # +7s (< 10s) -> still not sent
        await monitor.poll_once()
        assert len(sent_payloads) == 0

        now_holder["t"] = 152.0  # +10s -> forced amber embed!
        await monitor.poll_once()
        assert len(sent_payloads) == 1
        ask_embed = sent_payloads[0]["embeds"][0]
        assert ask_embed["color"] == 0xF59E0B
        assert "需要你确认选项" in ask_embed["title"]
        assert "是否同步部署到 Steam Deck" in ask_embed["description"]

        # Same ask_question step should NOT spam on next poll
        now_holder["t"] = 160.0
        await monitor.poll_once()
        assert len(sent_payloads) == 1

        # 4b. User disconnects WS and task finishes at t=175 -> GREEN embed
        monitor.on_ws_subscription_change("win", "s-long", False)
        now_holder["t"] = 175.0
        tree_state["projects"]["agy_mobile"][-1]["is_running"] = False
        tree_state["running_session_ids"] = []
        messages_by_sid["s-long"].append(
            {"step_index": 9, "msg_type": "PLANNER_RESPONSE", "status": "DONE", "content": "已同步部署完成。"}
        )
        await monitor.poll_once()
        assert len(sent_payloads) == 2
        done_embed = sent_payloads[1]["embeds"][0]
        assert done_embed["color"] == 0x10B981
        assert "任务已完成" in done_embed["title"]
        assert any(f["name"] == "耗时" and f["value"] == "35s" for f in done_embed["fields"])

        # 5. Error ending even if < 15s -> RED embed
        now_holder["t"] = 180.0
        tree_state["projects"]["agy_mobile"].append({"id": "s-err", "title": "报错任务", "is_running": True})
        tree_state["running_session_ids"] = ["s-err"]
        await monitor.poll_once()

        now_holder["t"] = 184.0
        tree_state["projects"]["agy_mobile"][-1]["is_running"] = False
        tree_state["running_session_ids"] = []
        messages_by_sid["s-err"] = [
            {"step_index": 3, "msg_type": "PLANNER_RESPONSE", "status": "ERROR", "content": "Upstream timeout"}
        ]
        await monitor.poll_once()
        assert len(sent_payloads) == 3
        err_embed = sent_payloads[2]["embeds"][0]
        assert err_embed["color"] == 0xEF4444
        assert "任务异常中断" in err_embed["title"]


def test_gateway_notification_status_and_admin_test_endpoint(tmp_path) -> None:
    cfg = _make_config(tmp_path, webhook_url="https://discord.com/api/webhooks/secret_id/secret_token")
    db = HubDatabase(cfg.db_path)
    db.create_user(
        username="admin",
        password="AdminPassword!123",
        display_name="Admin",
        role="admin",
        default_node="win",
        grants=[UserPermissionGrant(node_id="win", can_write=True, can_delete=True)],
    )
    db.create_user(
        username="member",
        password="MemberPassword!123",
        display_name="Member",
        role="member",
        default_node="win",
        grants=[UserPermissionGrant(node_id="win", can_write=True, can_delete=False)],
    )

    posted: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if "discord.com/api/webhooks" in str(request.url):
            posted.append(str(request.url))
            return httpx.Response(204)
        return httpx.Response(200, json={"status": "healthy"})

    with httpx.Client(transport=httpx.MockTransport(handler)) as _:
        pass

    async_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    app = create_gateway_app(cfg, db=db, http_client=async_client, enable_monitor=False)

    with TestClient(app) as client:
        # Admin login
        r_admin = client.post("/api/v2/auth/login", json={"username": "admin", "password": "AdminPassword!123"})
        assert r_admin.status_code == 200
        admin_tok = r_admin.json()["tokens"]["access_token"]

        # Status must NOT leak secret webhook URL
        st_resp = client.get("/api/v2/notifications/status", headers={"Authorization": f"Bearer {admin_tok}"})
        assert st_resp.status_code == 200
        st_json = st_resp.json()
        assert st_json["discord_configured"] is True
        assert st_json["ask_question_delay_seconds"] == 10.0
        assert "secret_token" not in st_resp.text

        # Admin can trigger test notification
        test_resp = client.post("/api/v2/notifications/test", headers={"Authorization": f"Bearer {admin_tok}"})
        assert test_resp.status_code == 200
        assert test_resp.json()["ok"] is True
        assert len(posted) == 1

        # Member cannot trigger test notification
        r_member = client.post("/api/v2/auth/login", json={"username": "member", "password": "MemberPassword!123"})
        mem_tok = r_member.json()["tokens"]["access_token"]
        mem_test = client.post("/api/v2/notifications/test", headers={"Authorization": f"Bearer {mem_tok}"})
        assert mem_test.status_code == 403


def _decode_rfc2047(raw: str) -> str:
    if raw.startswith("=?UTF-8?B?") and raw.endswith("?="):
        b64_part = raw[len("=?UTF-8?B?") : -2]
        return base64.b64decode(b64_part).decode("utf-8")
    return raw


def test_ntfy_config_validation_and_normalization(tmp_path) -> None:
    with pytest.raises(ValueError, match="ntfy_url"):
        _make_config(tmp_path, webhook_url="", ntfy_url="ftp://ntfy.sh/test")

    cfg = _make_config(
        tmp_path,
        webhook_url="",
        ntfy_url="https://ntfy.sh/example-topic/ ",
        ntfy_token="  tk_secret_123  ",
        ntfy_nodes=[" windows ", "", "deck"],
    )
    assert cfg.ntfy_url == "https://ntfy.sh/example-topic"
    assert cfg.ntfy_token == "tk_secret_123"
    assert cfg.ntfy_nodes == ["windows", "deck"]


async def test_ntfy_only_poll_priorities_tags_utf8_headers_and_node_filter(tmp_path) -> None:
    cfg = _make_config(
        tmp_path,
        webhook_url="",
        ntfy_url="https://ntfy.sh/example-topic",
        ntfy_token="tk_private_token",
        ntfy_nodes=["windows"],
        public_base_url="https://gateway.example.com/",
        nodes={
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:9901", is_local=False),
            "deck": NodeConfig(name="Steam Deck", base_url="http://127.0.0.1:9902", is_local=True),
        },
    )
    now_holder = {"t": 100.0}

    win_tree: dict[str, Any] = {
        "projects": {"agy_mobile": []},
        "general_sessions": [],
        "running_session_ids": [],
    }
    deck_tree: dict[str, Any] = {
        "projects": {"deck_proj": [{"id": "d1", "title": "Deck任务", "is_running": True}]},
        "general_sessions": [],
        "running_session_ids": ["d1"],
    }
    win_messages: dict[str, dict[str, Any]] = {}
    ntfy_requests: list[tuple[dict[str, str], str]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if str(request.url) == "https://ntfy.sh/example-topic":
            hdrs = {k.lower(): v for k, v in request.headers.items()}
            ntfy_requests.append((hdrs, request.content.decode("utf-8")))
            return httpx.Response(200, json={"id": "ok"})
        if request.url.port == 9901:
            if request.url.path == "/internal/health":
                return httpx.Response(200, json={"status": "healthy", "engine_alive": True})
            if request.url.path == "/agent/sessions":
                return httpx.Response(200, json=win_tree)
            for sid, payload in win_messages.items():
                if request.url.path == f"/agent/sessions/{sid}/messages":
                    return httpx.Response(200, json=payload)
        if request.url.port == 9902:
            if request.url.path == "/internal/health":
                return httpx.Response(200, json={"status": "healthy", "engine_alive": True})
            if request.url.path == "/agent/sessions":
                return httpx.Response(200, json=deck_tree)
            if request.url.path == "/agent/sessions/d1/messages":
                return httpx.Response(
                    200,
                    json={
                        "session_id": "d1",
                        "messages": [
                            {"step_index": 2, "msg_type": "PLANNER_RESPONSE", "status": "ERROR", "content": "boom"}
                        ],
                    },
                )
        return httpx.Response(404)

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        registry = NodeRegistryManager(cfg.nodes, http_client=client)
        await registry.probe_all()
        monitor = DiscordNotificationMonitor(cfg, registry, http_client=client, time_fn=lambda: now_holder["t"])
        assert monitor.is_enabled is True
        assert monitor.discord_enabled is False
        assert monitor.ntfy_enabled is True

        # Prime baseline
        await monitor.poll_once()
        assert len(ntfy_requests) == 0

        # Deck finishes with ERROR -> must be filtered out because ntfy_nodes == ["windows"]
        now_holder["t"] = 120.0
        deck_tree["projects"]["deck_proj"][0]["is_running"] = False
        deck_tree["running_session_ids"] = []
        await monitor.poll_once()
        assert len(ntfy_requests) == 0

        # Windows task triggers tool approval -> ask_question -> long completion -> error
        now_holder["t"] = 130.0
        win_tree["projects"]["agy_mobile"] = [{"id": "w1", "title": "中文会话标题", "is_running": True}]
        win_tree["running_session_ids"] = ["w1"]
        win_messages["w1"] = {
            "session_id": "w1",
            "messages": [
                {
                    "step_index": 4,
                    "msg_type": "PLANNER_RESPONSE",
                    "status": "DONE",
                    "content": "",
                    "tool_calls": [{"name": "ask_question", "args": {"questions": [{"question": "是否继续发布？"}]}}],
                }
            ],
            "pending_approvals": [
                {
                    "approval_id": "ap-1",
                    "title": "执行系统命令",
                    "action_label": "run_command",
                    "target": "pytest -q",
                }
            ],
        }
        await monitor.poll_once()
        assert len(ntfy_requests) == 0

        now_holder["t"] = 141.0  # +11s triggers both ask_question (4/question) & approval (4/warning)
        await monitor.poll_once()
        assert len(ntfy_requests) == 2

        ask_hdr, ask_body = ntfy_requests[0]
        assert ask_hdr["authorization"] == "Bearer tk_private_token"
        assert ask_hdr["click"] == "https://gateway.example.com"
        assert ask_hdr["priority"] == "4"
        assert ask_hdr["tags"] == "question"
        assert _decode_rfc2047(ask_hdr["title"]) == "[Windows PC] 需要你确认选项"
        assert "中文会话标题" in ask_body
        assert "存在待确认交互选项" in ask_body
        assert "是否继续发布" not in ask_body

        ap_hdr, ap_body = ntfy_requests[1]
        assert ap_hdr["priority"] == "4"
        assert ap_hdr["tags"] == "warning"
        assert _decode_rfc2047(ap_hdr["title"]) == "[Windows PC] 等待工具审批"
        assert "存在待审批操作" in ap_body
        assert "pytest -q" not in ap_body

        # Finish at t=155 (+25s >= 15s) -> priority 3, white_check_mark
        now_holder["t"] = 155.0
        win_tree["projects"]["agy_mobile"][0]["is_running"] = False
        win_tree["running_session_ids"] = []
        win_messages["w1"] = {
            "session_id": "w1",
            "messages": [
                {"step_index": 5, "msg_type": "PLANNER_RESPONSE", "status": "DONE", "content": "中文测试全部通过。"}
            ],
            "pending_approvals": [],
        }
        await monitor.poll_once()
        assert len(ntfy_requests) == 3
        done_hdr, done_body = ntfy_requests[2]
        assert done_hdr["priority"] == "3"
        assert done_hdr["tags"] == "white_check_mark"
        assert _decode_rfc2047(done_hdr["title"]) == "[Windows PC] 任务已完成"
        assert "中文会话标题" in done_body
        assert "耗时: 25s" in done_body
        assert "中文测试全部通过" not in done_body

        # Error task -> priority 5, rotating_light
        now_holder["t"] = 160.0
        win_tree["projects"]["agy_mobile"] = [{"id": "w2", "title": "异常任务", "is_running": True}]
        win_tree["running_session_ids"] = ["w2"]
        win_messages["w2"] = {"session_id": "w2", "messages": []}
        await monitor.poll_once()

        now_holder["t"] = 164.0
        win_tree["projects"]["agy_mobile"][0]["is_running"] = False
        win_tree["running_session_ids"] = []
        win_messages["w2"] = {
            "session_id": "w2",
            "messages": [{"step_index": 2, "msg_type": "PLANNER_RESPONSE", "status": "ERROR", "content": "模型超时"}],
        }
        await monitor.poll_once()
        assert len(ntfy_requests) == 4
        err_hdr, err_body = ntfy_requests[3]
        assert err_hdr["priority"] == "5"
        assert err_hdr["tags"] == "rotating_light"
        assert _decode_rfc2047(err_hdr["title"]) == "[Windows PC] 任务异常中断"
        assert "异常任务" in err_body
        assert "执行异常中断" in err_body
        assert "模型超时" not in err_body


async def test_ntfy_filter_does_not_affect_discord_when_both_enabled(tmp_path) -> None:
    cfg = _make_config(
        tmp_path,
        webhook_url="https://discord.com/api/webhooks/123/abc",
        ntfy_url="https://ntfy.sh/example-topic",
        ntfy_nodes=["windows"],
        nodes={
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:9901", is_local=False),
            "deck": NodeConfig(name="Steam Deck", base_url="http://127.0.0.1:9902", is_local=True),
        },
    )
    now_holder = {"t": 100.0}
    deck_tree: dict[str, Any] = {
        "projects": {"deck_proj": [{"id": "d1", "title": "Deck任务", "is_running": True}]},
        "general_sessions": [],
        "running_session_ids": ["d1"],
    }
    win_tree: dict[str, Any] = {"projects": {}, "general_sessions": [], "running_session_ids": []}
    discord_calls: list[str] = []
    ntfy_calls: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.port == 9901:
            if request.url.path == "/internal/health":
                return httpx.Response(200, json={"status": "healthy", "engine_alive": True})
            return httpx.Response(200, json=win_tree)
        if request.url.port == 9902:
            if request.url.path == "/internal/health":
                return httpx.Response(200, json={"status": "healthy", "engine_alive": True})
            if request.url.path == "/agent/sessions":
                return httpx.Response(200, json=deck_tree)
            return httpx.Response(
                200,
                json={
                    "session_id": "d1",
                    "messages": [{"step_index": 1, "msg_type": "PLANNER_RESPONSE", "status": "ERROR", "content": "err"}],
                },
            )
        return httpx.Response(404)

    async def fake_discord(_url: str, payload: dict[str, Any]) -> tuple[bool, str]:
        discord_calls.append(payload["embeds"][0]["title"])
        return True, "ok-discord"

    async def fake_ntfy(_url: str, body: str, _hdrs: dict[str, str]) -> tuple[bool, str]:
        ntfy_calls.append(body)
        return True, "ok-ntfy"

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        registry = NodeRegistryManager(cfg.nodes, http_client=client)
        await registry.probe_all()
        monitor = DiscordNotificationMonitor(
            cfg,
            registry,
            http_client=client,
            webhook_sender=fake_discord,
            ntfy_sender=fake_ntfy,
            time_fn=lambda: now_holder["t"],
        )
        await monitor.poll_once()
        now_holder["t"] = 105.0
        deck_tree["projects"]["deck_proj"][0]["is_running"] = False
        deck_tree["running_session_ids"] = []
        await monitor.poll_once()

        # Deck error goes to Discord, skipped for ntfy
        assert len(discord_calls) == 1
        assert "Steam Deck" in discord_calls[0]
        assert len(ntfy_calls) == 0


def test_gateway_ntfy_only_status_and_admin_test_endpoint(tmp_path) -> None:
    cfg = _make_config(
        tmp_path,
        webhook_url="",
        ntfy_url="https://ntfy.sh/example_secret_topic",
        ntfy_token="tk_hidden_token",
        ntfy_nodes=["windows"],
        nodes={
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:9901", is_local=False),
        },
    )
    db = HubDatabase(cfg.db_path)
    db.create_user(
        username="admin",
        password="AdminPassword!123",
        display_name="Admin",
        role="admin",
        default_node="windows",
        grants=[UserPermissionGrant(node_id="windows", can_write=True, can_delete=True)],
    )

    ntfy_posted: list[tuple[str, str, dict[str, str]]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if "ntfy.sh" in str(request.url):
            ntfy_posted.append(
                (str(request.url), request.content.decode("utf-8"), {k.lower(): v for k, v in request.headers.items()})
            )
            return httpx.Response(200, json={"id": "msg1"})
        return httpx.Response(200, json={"status": "healthy"})

    async_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    app = create_gateway_app(cfg, db=db, http_client=async_client, enable_monitor=False)

    with TestClient(app) as client:
        r_admin = client.post("/api/v2/auth/login", json={"username": "admin", "password": "AdminPassword!123"})
        admin_tok = r_admin.json()["tokens"]["access_token"]

        st_resp = client.get("/api/v2/notifications/status", headers={"Authorization": f"Bearer {admin_tok}"})
        assert st_resp.status_code == 200
        st_json = st_resp.json()
        assert st_json["discord_configured"] is False
        assert st_json["ntfy_configured"] is True
        assert st_json["ntfy_nodes"] == ["windows"]
        assert "example_secret_topic" not in st_resp.text
        assert "tk_hidden_token" not in st_resp.text

        test_resp = client.post("/api/v2/notifications/test", headers={"Authorization": f"Bearer {admin_tok}"})
        assert test_resp.status_code == 200
        assert test_resp.json()["ok"] is True
        assert len(ntfy_posted) == 1
        url, body, hdrs = ntfy_posted[0]
        assert url == "https://ntfy.sh/example_secret_topic"
        assert hdrs["authorization"] == "Bearer tk_hidden_token"
        assert hdrs["priority"] == "3"
        assert hdrs["tags"] == "white_check_mark"
        assert "ntfy 推送已连通" in _decode_rfc2047(hdrs["title"])
        assert "windows" in body


async def test_send_test_notification_aggregates_both_channels(tmp_path) -> None:
    cfg = _make_config(
        tmp_path,
        webhook_url="https://discord.com/api/webhooks/123/abc",
        ntfy_url="https://ntfy.sh/example-topic",
    )

    async def ok_discord(_u: str, _p: dict[str, Any]) -> tuple[bool, str]:
        return True, "通知已发送到 Discord"

    async def fail_ntfy(_u: str, _b: str, _h: dict[str, str]) -> tuple[bool, str]:
        return False, "ntfy 返回 HTTP 500"

    async with httpx.AsyncClient() as client:
        registry = NodeRegistryManager(cfg.nodes, http_client=client)
        monitor = DiscordNotificationMonitor(
            cfg,
            registry,
            http_client=client,
            webhook_sender=ok_discord,
            ntfy_sender=fail_ntfy,
        )
        ok, msg = await monitor.send_test_notification()
        assert ok is False
        assert "Discord" in msg
        assert "ntfy 返回 HTTP 500" in msg


def test_gateway_update_notification_config_hot_reload_and_persist(tmp_path: Path) -> None:
    import json
    from fastapi.testclient import TestClient
    from agy_hub.common.schemas import UserPermissionGrant
    from agy_hub.gateway.app import create_gateway_app
    from agy_hub.gateway.config import load_gateway_config
    from agy_hub.gateway.db import HubDatabase

    cfg_file = tmp_path / "gateway_config.json"
    cfg_file.write_text(
        json.dumps(
            {
                "db_path": ":memory:",
                "signing_secret": "signing-secret-test-value-0123456789",
                "internal_secret": "internal-secret-test-value-0123456789",
                "allowed_origins": ["http://localhost:8080"],
                "cookie_secure": False,
                "nodes": {},
            }
        ),
        encoding="utf-8",
    )

    cfg = load_gateway_config(cfg_file)
    db = HubDatabase(":memory:")
    db.create_user(
        username="admin",
        password="AdminStrongPassword!1",
        display_name="Admin",
        role="admin",
        default_node="win",
        grants=[UserPermissionGrant(node_id="win", can_write=True, can_delete=True)],
    )
    db.create_user(
        username="member",
        password="MemberStrongPassword!1",
        display_name="Member",
        role="member",
        default_node="win",
        grants=[UserPermissionGrant(node_id="win", can_write=True, can_delete=False)],
    )

    app = create_gateway_app(cfg, db=db, enable_monitor=False)
    with TestClient(app) as client:
        admin_tok = client.post(
            "/api/v2/auth/login",
            json={"username": "admin", "password": "AdminStrongPassword!1"},
        ).json()["tokens"]["access_token"]
        mem_tok = client.post(
            "/api/v2/auth/login",
            json={"username": "member", "password": "MemberStrongPassword!1"},
        ).json()["tokens"]["access_token"]

        # Non-admin forbidden
        forbidden = client.put(
            "/api/v2/notifications/config",
            headers={"Authorization": f"Bearer {mem_tok}"},
            json={"discord_webhook_url": "https://discord.com/api/webhooks/12345678/secrettoken"},
        )
        assert forbidden.status_code == 403

        # Invalid Discord URL rejected
        bad = client.put(
            "/api/v2/notifications/config",
            headers={"Authorization": f"Bearer {admin_tok}"},
            json={"discord_webhook_url": "https://discord.com/channels/123/456"},
        )
        assert bad.status_code == 400

        # Valid legacy discordapp.com URL normalized, hot-applied, masked in response, and persisted to JSON
        ok_resp = client.put(
            "/api/v2/notifications/config",
            headers={"Authorization": f"Bearer {admin_tok}"},
            json={
                "discord_webhook_url": "https://discordapp.com/api/webhooks/1234567890/supersecrettoken/",
                "min_run_seconds": 25,
                "ask_question_delay_seconds": 12,
            },
        )
        assert ok_resp.status_code == 200
        body = ok_resp.json()
        assert body["ok"] is True
        assert body["persisted"] is True
        assert body["discord_configured"] is True
        assert body["discord_webhook_masked"] == "https://discord.com/api/webhooks/123456…/***"
        assert "supersecrettoken" not in str(body)
        assert body["min_run_seconds"] == 25.0
        assert body["ask_question_delay_seconds"] == 12.0

        saved = json.loads(cfg_file.read_text(encoding="utf-8"))
        assert saved["discord_webhook_url"] == "https://discord.com/api/webhooks/1234567890/supersecrettoken"
        assert saved["notify_min_run_seconds"] == 25.0
        assert saved["notify_ask_question_delay_seconds"] == 12.0
        assert saved["signing_secret"] == "signing-secret-test-value-0123456789"

        # Clear discord webhook
        clr = client.put(
            "/api/v2/notifications/config",
            headers={"Authorization": f"Bearer {admin_tok}"},
            json={"clear_discord": True},
        )
        assert clr.status_code == 200
        assert clr.json()["discord_configured"] is False
        saved_after = json.loads(cfg_file.read_text(encoding="utf-8"))
        assert saved_after["discord_webhook_url"] == ""
