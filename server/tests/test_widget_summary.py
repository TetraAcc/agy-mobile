from __future__ import annotations

import sqlite3
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import httpx
from fastapi.testclient import TestClient

from agy_hub.common.extensions import (
    CalendarUserProfile,
    GatewayExtensionsConfig,
    WidgetCalendarExtensionConfig,
)
from agy_hub.common.schemas import UserPermissionGrant, UserProfile
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.widget import load_calendar_summary

_JST = timezone(timedelta(hours=9))


def _create_mail_db(db_path: Path, now_jst: datetime) -> None:
    conn = sqlite3.connect(db_path)
    conn.execute(
        """
        CREATE TABLE items (
            id TEXT PRIMARY KEY,
            account TEXT,
            title TEXT,
            status TEXT,
            deadline TEXT,
            deadline_precision TEXT,
            as_of TEXT,
            source_kind TEXT,
            original_url TEXT,
            additional_source_url TEXT,
            event_at TEXT,
            event_start TEXT,
            event_end TEXT,
            note TEXT,
            updated_at TEXT
        )
        """
    )
    in_two_days = (now_jst + timedelta(days=2)).replace(hour=10, minute=0, second=0, microsecond=0).isoformat()
    in_three_days = (now_jst + timedelta(days=3)).replace(hour=17, minute=0, second=0, microsecond=0).isoformat()
    conn.execute(
        "INSERT INTO items (id, account, title, status, event_start, note) VALUES (?, ?, ?, ?, ?, ?)",
        ("ev1", "personal", "【面接】カネテック 人事面接", "registered", in_two_days, "地点: Teams"),
    )
    conn.execute(
        "INSERT INTO items (id, account, title, status, deadline, note) VALUES (?, ?, ?, ?, ?, ?)",
        ("ev2", "school", "【DDL】情報知能工学实验 报告", "registered", in_three_days, ""),
    )
    conn.execute(
        "INSERT INTO items (id, account, title, status, event_start, note) VALUES (?, ?, ?, ?, ?, ?)",
        ("ev3", "alice_mail", "【面接】日语采购初面", "registered", in_two_days, "地点: 腾讯会议"),
    )
    conn.execute(
        "INSERT INTO items (id, account, title, status, event_start, note) VALUES (?, ?, ?, ?, ?, ?)",
        ("ev4", "personal", "【DDL】已完成项应隐藏", "completed_verified", in_two_days, ""),
    )
    conn.commit()
    conn.close()


def _sample_calendar_config(
    *,
    mail_db: Path,
    timetable_path: Path | None = None,
    webclass_path: Path | None = None,
) -> WidgetCalendarExtensionConfig:
    return WidgetCalendarExtensionConfig(
        enabled=True,
        default_mail_db=str(mail_db),
        default_timetable_path=str(timetable_path) if timetable_path else "",
        default_webclass_path=str(webclass_path) if webclass_path else "",
        room_labels={"9807": "9807研究室"},
        profiles={
            "role:admin": CalendarUserProfile(
                include_mail=True,
                exclude_mail_accounts=["alice_mail"],
                include_timetable=timetable_path is not None,
                include_webclass=webclass_path is not None,
                timetable_dedup_prefixes=["lab-pbl-", "lab-semi-"],
            ),
            "alice": CalendarUserProfile(
                include_mail=True,
                mail_accounts=["alice_mail"],
                account_labels={"alice_mail": "个人日程"},
                include_timetable=False,
                include_webclass=False,
            ),
        },
    )


def test_load_calendar_summary_account_isolation(tmp_path: Path, monkeypatch) -> None:
    now = datetime(2026, 12, 6, 22, 0, tzinfo=_JST)
    db_path = tmp_path / "mail.sqlite3"
    _create_mail_db(db_path, now)
    cal_cfg = _sample_calendar_config(mail_db=db_path)

    admin = UserProfile(id=1, username="tetra", display_name="Tetra", role="admin", default_node="windows", node_permissions={})
    admin_cal = load_calendar_summary(admin, now_jst=now, calendar_config=cal_cfg)
    assert admin_cal.year == 2026
    assert admin_cal.month == 12
    assert admin_cal.today_day == 6
    assert sorted(admin_cal.event_days) == [8, 9]
    titles = [e.title for e in admin_cal.upcoming_events]
    assert "カネテック 人事面接" in titles
    assert "情報知能工学实验 报告" in titles
    assert "日语采购初面" not in titles
    assert "已完成项应隐藏" not in titles

    alice = UserProfile(id=2, username="alice", display_name="Alice", role="member", default_node="alice_pc", node_permissions={})
    alice_cal = load_calendar_summary(alice, now_jst=now, calendar_config=cal_cfg)
    alice_titles = [e.title for e in alice_cal.upcoming_events]
    assert alice_titles == ["日语采购初面"]
    assert alice_cal.event_days == [8]

    # Without calendar_config enabled, no user reads any personal DB (fail-closed)
    assert load_calendar_summary(admin, now_jst=now).upcoming_events == []
    assert load_calendar_summary(alice, now_jst=now).upcoming_events == []


def test_load_calendar_summary_missing_db_graceful(tmp_path: Path, monkeypatch) -> None:
    cal_cfg = _sample_calendar_config(mail_db=tmp_path / "missing.sqlite3")
    user = UserProfile(id=1, username="tetra", display_name="Tetra", role="admin", default_node="windows", node_permissions={})
    cal = load_calendar_summary(user, now_jst=datetime(2026, 12, 6, 22, 0, tzinfo=_JST), calendar_config=cal_cfg)
    assert cal.event_days == []
    assert cal.upcoming_events == []


def test_widget_summary_endpoint_filters_nodes_and_sessions(tmp_path: Path, monkeypatch) -> None:
    db_path = tmp_path / "mail.sqlite3"
    _create_mail_db(db_path, datetime.now(_JST))
    monkeypatch.setenv("AGY_ASSISTANT_MAIL_DB", str(db_path))

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == "/internal/health":
            return httpx.Response(200, json={"online": True, "engine_alive": True, "version": "2.5.2"})
        if request.url.path == "/agent/quota":
            return httpx.Response(
                200,
                json={
                    "models": [
                        {"label": "Gemini 3.0 Pro", "remaining_percent": 82},
                        {"label": "Claude 4.5 Sonnet", "remaining_percent": 64},
                    ]
                },
            )
        if request.url.path == "/agent/sessions":
            return httpx.Response(
                200,
                json={
                    "general_sessions": [
                        {
                            "id": "sess-1",
                            "title": "TetraSync 小组件",
                            "is_running": True,
                            "last_message_preview": "正在构建中",
                            "last_modified": "2026-12-06T22:00:00+09:00",
                        }
                    ],
                    "projects": {},
                },
            )
        return httpx.Response(404)

    mock_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        jwt_secret="test-secret-012345678901234567890123456789",
        signing_secret="test-signing-012345678901234567890123",
        internal_secret="test-internal-012345678901234567890123",
        extensions=GatewayExtensionsConfig(
            widget_calendar=_sample_calendar_config(mail_db=db_path),
        ),
        nodes={
            "windows": NodeConfig(id="windows", name="Win PC", base_url="http://win.local"),
            "alice_pc": NodeConfig(id="alice_pc", name="Alice PC", base_url="http://alice.local"),
        },
    )
    hub_db = HubDatabase(cfg.db_path)
    hub_db.create_user(
        username="alice",
        password="pass1234",
        display_name="Alice",
        role="member",
        default_node="alice_pc",
    )
    hub_db.grant_node("alice", "alice_pc", can_write=True, can_delete=False)

    app = create_gateway_app(cfg, db=hub_db, http_client=mock_client, enable_monitor=True)
    with TestClient(app) as client:
        login_res = client.post("/api/v2/auth/login", json={"username": "alice", "password": "pass1234"})
        assert login_res.status_code == 200
        token = login_res.json()["tokens"]["access_token"]

        resp = client.post(
            "/api/v2/widget/summary",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "pinned_sessions": [
                    {"node_id": "windows", "session_id": "secret-admin-sess", "title": "偷窥"},
                    {"node_id": "alice_pc", "session_id": "sess-1", "title": "旧标题"},
                ]
            },
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["username"] == "alice"
        # Strictly scoped to alice_pc only
        assert [n["id"] for n in body["nodes"]] == ["alice_pc"]
        # Cross-account pinned session stripped
        assert len(body["pinned_sessions"]) == 1
        assert body["pinned_sessions"][0]["node_id"] == "alice_pc"
        assert body["pinned_sessions"][0]["title"] == "TetraSync 小组件"
        assert body["pinned_sessions"][0]["status"] == "running"
        assert len(body["quotas"]) == 2
        assert [e["title"] for e in body["calendar"]["upcoming_events"]] == ["日语采购初面"]


def test_widget_timetable_and_webclass_pending_plan_a(tmp_path: Path, monkeypatch) -> None:
    import json
    from datetime import datetime, timedelta, timezone
    from agy_hub.common.schemas import UserProfile
    from agy_hub.gateway.widget import load_calendar_summary

    jst = timezone(timedelta(hours=9))
    db_path = tmp_path / "mail.sqlite3"
    conn = sqlite3.connect(str(db_path))
    conn.execute(
        """
        CREATE TABLE items (
            id TEXT PRIMARY KEY,
            account TEXT,
            title TEXT,
            status TEXT,
            deadline TEXT,
            deadline_precision TEXT,
            as_of TEXT,
            source_kind TEXT,
            original_url TEXT,
            additional_source_url TEXT,
            event_at TEXT,
            event_start TEXT,
            event_end TEXT,
            note TEXT,
            updated_at TEXT
        )
        """
    )
    conn.execute(
        "INSERT INTO items (id, account, title, status, deadline, event_at, event_start, note) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        ("lab-pbl-20261209", "personal", "【研究室】PBL演習", "registered", "", "2026-12-09T13:00:00+09:00", "", "地点/場所: 研究室"),
    )
    conn.execute(
        "INSERT INTO items (id, account, title, status, deadline, event_at, event_start, note) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        ("ceair-1209", "personal", "东航超级星期三", "registered", "", "2026-12-09T11:00:00+09:00", "", ""),
    )
    conn.execute(
        "INSERT INTO items (id, account, title, status, deadline, event_at, event_start, note) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        ("alice-only", "alice_mail", "仅 Alice 可见", "registered", "", "2026-12-09T12:00:00+09:00", "", ""),
    )
    conn.commit()
    conn.close()

    tt_path = tmp_path / "timetable.json"
    tt_path.write_text(
        json.dumps(
            {
                "start_date": "2026-10-01",
                "end_date": "2027-02-10",
                "holidays": [{"start": "2026-12-24", "end": "2027-01-11"}],
                "cancellations": [{"date": "2026-12-09", "period": 4}],
                "extra_sessions": [
                    {"date": "2026-12-10", "start": "15:00", "end": "16:30", "title": "研究室ゼミ 第9回（振替）", "room": "9807"}
                ],
                "weekly": {
                    "wed": [
                        {"period": 3, "start": "13:00", "end": "14:30", "title": "PBL演習", "room": "9807"},
                        {"period": 4, "start": "14:40", "end": "16:10", "title": "研究室ゼミ", "room": "9807"},
                    ],
                    "fri": [
                        {"period": 3, "start": "13:00", "end": "14:30", "title": "エレクトロニクス実験Ⅰ", "room": "机房"},
                        {"period": 4, "start": "14:40", "end": "16:10", "title": "エレクトロニクス実験Ⅰ", "room": "机房"},
                    ],
                },
            }
        ),
        encoding="utf-8",
    )

    wc_path = tmp_path / "webclass.json"
    wc_path.write_text(
        json.dumps(
            {
                "assignments": [
                    {"course": "53561　ディジタル画像処理", "title": "レポート課題３", "deadline": "2026-12-10 17:00", "status": "未提出"},
                    {"course": "53561　ディジタル画像処理", "title": "レポート課題１", "deadline": "2026-11-12", "status": "提出済"},
                ]
            }
        ),
        encoding="utf-8",
    )

    cal_cfg = _sample_calendar_config(mail_db=db_path, timetable_path=tt_path, webclass_path=wc_path)
    admin = UserProfile(id=1, username="tetra", display_name="Tetra", role="admin", default_node="deck")

    # Wed 2026-12-09 10:00: Period 4 cancelled, PBL pinned first, lab-pbl-* deduped, WebClass DDL + ceair included
    wed_summary = load_calendar_summary(admin, now_jst=datetime(2026, 12, 9, 10, 0, tzinfo=jst), calendar_config=cal_cfg)
    wed_titles = [e.title for e in wed_summary.upcoming_events]
    assert wed_titles == ["PBL演習", "东航超级星期三", "【作业】レポート課題３"]
    assert wed_summary.upcoming_events[0].subtitle == "9807研究室"
    assert wed_summary.upcoming_events[0].time_label == "今日 13:00"
    assert wed_summary.upcoming_events[0].color == "green"
    assert wed_summary.upcoming_events[2].color == "blue"
    assert 10 in wed_summary.event_days

    # Thu 2026-12-10 10:00: Extra seminar appears
    thu_summary = load_calendar_summary(admin, now_jst=datetime(2026, 12, 10, 10, 0, tzinfo=jst), calendar_config=cal_cfg)
    assert thu_summary.upcoming_events[0].title == "研究室ゼミ 第9回（振替）"
    assert thu_summary.upcoming_events[0].subtitle == "9807研究室"
    assert thu_summary.upcoming_events[0].time_label == "今日 15:00"

    # Fri 2026-12-11 09:00: Consecutive period 3+4 merged into 13:00–16:10
    fri_summary = load_calendar_summary(admin, now_jst=datetime(2026, 12, 11, 9, 0, tzinfo=jst), calendar_config=cal_cfg)
    assert fri_summary.upcoming_events[0].title == "エレクトロニクス実験Ⅰ"
    assert fri_summary.upcoming_events[0].time_label == "今日 13:00–16:10"
    assert fri_summary.upcoming_events[0].subtitle == "机房"

    # Holiday 2026-12-25: no classes
    hol_summary = load_calendar_summary(admin, now_jst=datetime(2026, 12, 25, 9, 0, tzinfo=jst), calendar_config=cal_cfg)
    assert hol_summary.upcoming_events == []

    # alice account stays isolated from timetable & WebClass
    alice = UserProfile(id=2, username="alice", display_name="Alice", role="member", default_node="alice_pc")
    alice_summary = load_calendar_summary(alice, now_jst=datetime(2026, 12, 9, 10, 0, tzinfo=jst), calendar_config=cal_cfg)
    assert [e.title for e in alice_summary.upcoming_events] == ["仅 Alice 可见"]


def test_widget_session_summary_deduplicates_matching_title() -> None:
    from agy_hub.gateway.widget import _build_widget_session_summary, _index_sessions_payload

    indexed = _index_sessions_payload(
        {
            "general_sessions": [
                {
                    "id": "s-dup-plain",
                    "title": "平板操作",
                    "preview": "平板操作",
                    "updated_at": "2026-12-26",
                    "is_running": False,
                },
                {
                    "id": "s-distinct",
                    "title": "Xiaomi S4表盘",
                    "preview": "已完成表盘编译与真机校验",
                    "updated_at": "2026-12-23",
                    "is_running": False,
                },
            ],
            "projects": {
                "求职资料": [
                    {
                        "id": "s-dup-proj",
                        "title": "职业规划",
                        "preview": "职业规划",
                        "updated_at": "2026-12-29",
                        "is_running": False,
                    },
                    {
                        "id": "s-dup-running",
                        "title": "Neon2Sync",
                        "preview": "  neon2sync  ",
                        "last_modified": "2026-12-31T12:00:00Z",
                        "is_running": True,
                    },
                ]
            },
        }
    )

    assert (
        _build_widget_session_summary(indexed["s-dup-proj"], title="职业规划", is_running=False)
        == "求职资料 · 12-29"
    )
    assert (
        _build_widget_session_summary(indexed["s-dup-running"], title="Neon2Sync", is_running=True)
        == "运行中 · 求职资料 · 12-31"
    )
    assert (
        _build_widget_session_summary(indexed["s-dup-plain"], title="平板操作", is_running=False)
        == "12-26"
    )
    assert (
        _build_widget_session_summary(indexed["s-distinct"], title="Xiaomi S4表盘", is_running=False)
        == "已完成表盘编译与真机校验"
    )
