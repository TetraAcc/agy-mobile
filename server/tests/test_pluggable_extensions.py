"""Tests for pluggable Gateway & Node Agent extension configuration (zero hardcoding, fail-closed)."""

from __future__ import annotations

import json
import sqlite3
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.assistant import AssistantService
from agy_hub.agent.config import AgentConfig
from agy_hub.common.extensions import (
    AgentAssistantExtensionConfig,
    AgentExtensionsConfig,
    AgentMailPluginConfig,
    AgentQuotaPluginConfig,
    AgentWebClassPluginConfig,
    AssistantExtensionConfig,
    CalendarUserProfile,
    GatewayExtensionsConfig,
    WidgetCalendarExtensionConfig,
)
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.schemas import UserPermissionGrant, UserProfile
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig, load_gateway_config
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.widget import load_calendar_summary
from tests.conftest import FakeEngineProvider

_SIGNING = "ext-test-signing-secret-at-least-32-chars"
_INTERNAL = "ext-test-internal-secret-at-least-32-chars"


def _login_headers(client: TestClient, username: str, password: str) -> dict[str, str]:
    res = client.post("/api/v2/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['tokens']['access_token']}"}


def test_clean_gateway_defaults_all_personal_extensions_off(tmp_path: Path) -> None:
    db = HubDatabase(tmp_path / "gw.db")
    db.create_user("admin", "admin-pass-123", display_name="Admin", role="admin")
    db.create_user("alice", "alice-pass-123", display_name="Alice", role="member")

    cfg = GatewayConfig(
        db_path=str(tmp_path / "gw.db"),
        signing_secret=_SIGNING,
        internal_secret=_INTERNAL,
        cookie_secure=False,
        nodes={"win": NodeConfig(name="Win", base_url="http://127.0.0.1:9901")},
    )
    assert cfg.extensions.assistant.is_enabled is False
    assert cfg.extensions.widget_calendar.enabled is False

    # Calendar must be strictly fail-closed even for admin when disabled
    jst = timezone(timedelta(hours=9))
    admin_profile = UserProfile(id=1, username="admin", display_name="Admin", role="admin")
    assert load_calendar_summary(admin_profile, now_jst=datetime(2026, 12, 9, 10, 0, tzinfo=jst)).upcoming_events == []

    app = create_gateway_app(
        cfg,
        db=db,
        http_client=httpx.AsyncClient(transport=httpx.MockTransport(lambda _r: httpx.Response(200, json={}))),
        enable_monitor=False,
    )
    with TestClient(app) as client:
        admin_hdr = _login_headers(client, "admin", "admin-pass-123")
        ext_res = client.get("/api/v2/extensions", headers=admin_hdr)
        assert ext_res.status_code == 200
        ext = ext_res.json()["extensions"]
        assert "livingmemory" not in ext
        assert ext["assistant"]["enabled"] is False
        assert ext["assistant"]["plugins"] == []
        assert ext["assistant"]["can_manage_settings"] is False
        assert ext["widget_calendar"]["enabled"] is False

        # Disabled extensions return 404 even for admin
        assert client.get("/api/v2/assistant/overview", headers=admin_hdr).status_code == 404
        assert client.get("/api/v2/nodes/win/assistant/overview", headers=admin_hdr).status_code == 404


def test_user_scoped_extensions_and_admin_update_persistence(tmp_path: Path) -> None:
    cfg_path = tmp_path / "gateway_config.json"
    cfg_path.write_text(
        json.dumps(
            {
                "db_path": str(tmp_path / "gw.db"),
                "signing_secret": _SIGNING,
                "internal_secret": _INTERNAL,
                "cookie_secure": False,
                "nodes": {"deck": {"name": "Deck", "base_url": "http://127.0.0.1:8769", "is_local": True}},
                "extensions": {
                    "assistant": {
                        "enabled": True,
                        "node_id": "deck",
                        "allowed_roles": ["admin"],
                        "allowed_users": [],
                        "enabled_plugins": ["quota"],
                    },
                    "widget_calendar": {
                        "enabled": True,
                        "profiles": {
                            "alice": {"include_mail": True, "mail_accounts": ["work"]},
                        },
                    },
                },
            }
        ),
        encoding="utf-8",
    )
    cfg = load_gateway_config(cfg_path)
    db = HubDatabase(cfg.db_path)
    db.create_user("admin", "admin-pass-123", role="admin")
    db.create_user("alice", "alice-pass-123", role="member")
    db.create_user("bob", "bob-pass-123", role="member")

    app = create_gateway_app(
        cfg,
        db=db,
        http_client=httpx.AsyncClient(transport=httpx.MockTransport(lambda _r: httpx.Response(200, json={"status": "ok"}))),
        enable_monitor=False,
    )
    with TestClient(app) as client:
        admin_hdr = _login_headers(client, "admin", "admin-pass-123")
        alice_hdr = _login_headers(client, "alice", "alice-pass-123")
        bob_hdr = _login_headers(client, "bob", "bob-pass-123")

        # Admin sees assistant(quota only) + no calendar profile
        a_ext = client.get("/api/v2/extensions", headers=admin_hdr).json()["extensions"]
        assert "livingmemory" not in a_ext
        assert a_ext["assistant"]["enabled"] is True
        assert a_ext["assistant"]["plugins"] == ["quota"]
        assert a_ext["assistant"]["can_manage_settings"] is True
        assert a_ext["widget_calendar"]["enabled"] is False

        # Alice explicitly allowed for widget_calendar, NOT assistant
        al_ext = client.get("/api/v2/extensions", headers=alice_hdr).json()["extensions"]
        assert al_ext["assistant"]["enabled"] is False
        assert al_ext["widget_calendar"]["enabled"] is True
        assert client.get("/api/v2/assistant/overview", headers=alice_hdr).status_code == 403

        # Bob has zero extensions enabled
        b_ext = client.get("/api/v2/extensions", headers=bob_hdr).json()["extensions"]
        assert b_ext["assistant"]["enabled"] is False
        assert b_ext["widget_calendar"]["enabled"] is False
        assert client.get("/api/v2/admin/extensions", headers=bob_hdr).status_code == 403

        # Admin GET/PUT updates assistant extension & persists to disk
        adm_get = client.get("/api/v2/admin/extensions", headers=admin_hdr)
        assert adm_get.status_code == 200
        assert "livingmemory" not in adm_get.json()["extensions"]

        adm_put = client.put(
            "/api/v2/admin/extensions",
            headers=admin_hdr,
            json={
                "extensions": {
                    "assistant": {"enabled": True, "enabled_plugins": ["mail", "quota"]},
                }
            },
        )
        assert adm_put.status_code == 200
        assert adm_put.json()["persisted"] is True
        assert adm_put.json()["extensions"]["assistant"]["enabled_plugins"] == ["mail", "quota"]

        # Reloading from disk reflects persisted changes
        reloaded = load_gateway_config(cfg_path)
        assert reloaded.extensions.assistant.enabled_plugins == ["mail", "quota"]


def test_agent_and_gateway_plugin_level_filtering(tmp_path: Path) -> None:
    # Create a real mail.sqlite3 and quota config on disk, but only enable 'quota' in Gateway
    mail_db = tmp_path / "mail.sqlite3"
    conn = sqlite3.connect(str(mail_db))
    conn.execute("CREATE TABLE accounts (account TEXT, last_read_success TEXT, last_organize_success TEXT)")
    conn.execute("INSERT INTO accounts VALUES ('work', '2026-12-06T08:00:00+09:00', '2026-12-06T08:01:00+09:00')")
    conn.execute("CREATE TABLE items (id TEXT, title TEXT, status TEXT, deadline TEXT, event_at TEXT, event_start TEXT, source_kind TEXT)")
    conn.commit()
    conn.close()

    quota_cfg = tmp_path / "quota.json"
    quota_cfg.write_text(json.dumps({"deepseek_api_keys": ["sk-test-123456789012"]}), encoding="utf-8")

    # 1. Clean AgentConfig defaults assistant to disabled -> unavailable even when files exist
    clean_agent = AgentConfig(internal_secret=_INTERNAL, platform="linux")
    assert AssistantService.from_config(clean_agent.extensions.assistant).is_available() is False

    # 2. Agent enables mail + quota, but Gateway only exposes quota
    agent_cfg = AgentConfig(
        internal_secret=_INTERNAL,
        platform="linux",
        extensions=AgentExtensionsConfig(
            assistant=AgentAssistantExtensionConfig(
                enabled=True,
                webclass=AgentWebClassPluginConfig(enabled=False),
                mail=AgentMailPluginConfig(enabled=True, db_path=str(mail_db)),
                quota=AgentQuotaPluginConfig(enabled=True, local_config_path=str(quota_cfg)),
            )
        ),
    )
    brain_dir = tmp_path / "brain"
    scratch_dir = tmp_path / "scratch"
    brain_dir.mkdir()
    scratch_dir.mkdir()
    reg = RootRegistry()
    provider = FakeEngineProvider(agent_cfg, reg, brain_dir, tmp_path / "state.vscdb", scratch_dir)
    agent_app = create_agent_app(agent_cfg, provider=provider, registry=reg)

    db = HubDatabase(tmp_path / "hub.db")
    db.create_user(
        username="admin",
        password="admin-pass-123",
        role="admin",
        grants=[UserPermissionGrant(node_id="deck", can_write=True, can_delete=True)],
    )
    gw_cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        signing_secret=_SIGNING,
        internal_secret=_INTERNAL,
        cookie_secure=False,
        extensions=GatewayExtensionsConfig(
            assistant=AssistantExtensionConfig(
                enabled=True,
                node_id="deck",
                allowed_roles=["admin"],
                enabled_plugins=["quota"],
            )
        ),
        nodes={"deck": NodeConfig(name="Deck", base_url="http://agent.local", is_local=True)},
    )
    gw_app = create_gateway_app(
        gw_cfg,
        db=db,
        http_client=httpx.AsyncClient(transport=httpx.ASGITransport(app=agent_app), base_url="http://agent.local"),
        enable_monitor=False,
    )
    with TestClient(gw_app) as client:
        hdr = _login_headers(client, "admin", "admin-pass-123")
        # Mail action must be blocked even if client tries to pass ?plugins=mail
        act = client.post(
            "/api/v2/assistant/action?plugins=mail",
            headers=hdr,
            json={"action": "mail_report"},
        )
        assert act.status_code == 200
        assert act.json()["ok"] is False

        # Settings only exposes quota, NOT mail
        st = client.get("/api/v2/assistant/settings?plugins=mail,quota", headers=hdr)
        assert st.status_code == 200
        body = st.json()
        assert body["enabled_plugins"] == ["quota"]
        assert body["quota"]["available"] is True
        assert body["mail"]["available"] is False


def test_legacy_gateway_config_fields_auto_hydrate_extensions(tmp_path: Path) -> None:
    cfg = GatewayConfig(
        db_path=str(tmp_path / "gw.db"),
        signing_secret=_SIGNING,
        internal_secret=_INTERNAL,
        assistant_node="deck",
    )
    assert cfg.extensions.assistant.is_enabled is True
    assert cfg.extensions.assistant.node_id == "deck"
