from __future__ import annotations

from datetime import datetime, timezone
from pathlib import Path

import httpx
from fastapi.testclient import TestClient

from agy_hub.common.schemas import NodeStatus, UserPermissionGrant, UserProfile
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.registry import NodeRegistryManager
from agy_hub.gateway.widget import load_calendar_summary


def test_load_calendar_summary_without_ics_returns_empty(monkeypatch) -> None:
    monkeypatch.delenv("AGY_WIDGET_ICS_PATH", raising=False)
    user = UserProfile(id=1, username="alice", display_name="Alice", role="admin")
    summary = load_calendar_summary(user, now=datetime(2026, 12, 8, 9, 0, tzinfo=timezone.utc))
    assert summary.event_days == []
    assert summary.upcoming_events == []


def test_load_calendar_summary_parses_standard_ics(tmp_path: Path, monkeypatch) -> None:
    ics_file = tmp_path / "calendar.ics"
    ics_file.write_text(
        "\r\n".join(
            [
                "BEGIN:VCALENDAR",
                "VERSION:2.0",
                "BEGIN:VEVENT",
                "UID:evt-1",
                "DTSTART:20261208T103000Z",
                "SUMMARY:项目周会 Sync",
                "LOCATION:线上会议室",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:evt-2",
                "DTSTART;VALUE=DATE:20261210",
                "SUMMARY:版本发布 Deadline",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:evt-past",
                "DTSTART:20261201T080000Z",
                "SUMMARY:已过期事件",
                "END:VEVENT",
                "END:VCALENDAR",
            ]
        ),
        encoding="utf-8",
    )
    monkeypatch.setenv("AGY_WIDGET_ICS_PATH", str(ics_file))
    user = UserProfile(id=1, username="alice", display_name="Alice", role="admin")
    summary = load_calendar_summary(user, now=datetime(2026, 12, 8, 9, 0, tzinfo=timezone.utc))

    assert summary.event_days == [1, 8, 10]
    assert len(summary.upcoming_events) == 2
    assert summary.upcoming_events[0].title == "项目周会 Sync"
    assert summary.upcoming_events[0].time_label == "今天 10:30"
    assert summary.upcoming_events[0].subtitle == "线上会议室"
    assert summary.upcoming_events[0].color == "green"
    assert summary.upcoming_events[1].title == "版本发布 Deadline"
    assert summary.upcoming_events[1].time_label == "12/10 全天"
    assert summary.upcoming_events[1].date_iso == "2026-12-10"
    assert summary.upcoming_events[1].color == "blue"


def test_widget_summary_endpoint_aggregates_and_enforces_rbac(tmp_path: Path, monkeypatch) -> None:
    monkeypatch.delenv("AGY_WIDGET_ICS_PATH", raising=False)

    def _node_handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == "/agent/quota":
            return httpx.Response(
                200,
                json={
                    "groups": [
                        {"display_name": "Gemini", "buckets": [{"remaining_fraction": 0.85, "reset_time": "2026-12-09T00:00:00Z"}]},
                        {"display_name": "Claude / GPT", "buckets": [{"remaining_fraction": 0.62, "reset_time": "2026-12-09T00:00:00Z"}]},
                    ]
                },
            )
        if request.url.path == "/agent/sessions":
            return httpx.Response(
                200,
                json={
                    "projects": {
                        "demo": [
                            {
                                "id": "sess-1",
                                "title": "修复构建脚本",
                                "preview": "已完成配置更新",
                                "updated_at": "2026-12-08",
                                "is_running": True,
                            }
                        ]
                    },
                    "general_sessions": [],
                },
            )
        return httpx.Response(404)

    cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret="test-shared-secret-at-least-32-chars-long",
        nodes={
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:8765"),
            "hidden_node": NodeConfig(name="Hidden", base_url="http://127.0.0.1:8766"),
        },
    )
    db = HubDatabase(tmp_path / "hub_widget.db")
    db.create_user(
        username="member_u",
        password="MemberPassword!123",
        display_name="Member",
        role="member",
        default_node="windows",
    )
    db.set_user_permissions(
        "member_u",
        [UserPermissionGrant(node_id="windows", can_write=False)],
        default_node="windows",
    )

    async def _fake_fetch(*, node_cfg, upstream_path, **_kwargs):
        resp = _node_handler(httpx.Request("GET", f"{node_cfg.base_url}{upstream_path}"))
        return resp.json() if resp.status_code == 200 else None

    monkeypatch.setattr("agy_hub.gateway.widget._fetch_node_json", _fake_fetch)

    monkeypatch.setattr(
        "agy_hub.gateway.registry.NodeRegistryManager.get_visible_nodes",
        lambda self, user: [
            NodeStatus(id="windows", name="Windows PC", online=True, engine_alive=True, can_write=False),
        ],
    )
    gw_app = create_gateway_app(cfg, db=db, enable_monitor=False)
    with TestClient(gw_app) as client:

        tok = client.post(
            "/api/v2/auth/login",
            json={"username": "member_u", "password": "MemberPassword!123"},
        ).json()["tokens"]["access_token"]
        hdr = {"Authorization": f"Bearer {tok}"}

        res = client.post(
            "/api/v2/widget/summary",
            headers=hdr,
            json={
                "pinned_sessions": [
                    {"node_id": "windows", "session_id": "sess-1", "title": "Fallback"},
                    {"node_id": "hidden_node", "session_id": "sess-secret", "title": "ShouldHide"},
                ]
            },
        )
        assert res.status_code == 200
        body = res.json()
        assert [n["id"] for n in body["nodes"]] == ["windows"]
        assert len(body["quotas"]) == 2
        assert len(body["pinned_sessions"]) == 1
        assert body["pinned_sessions"][0]["title"] == "修复构建脚本"
        assert body["pinned_sessions"][0]["status"] == "running"
    db.close()
