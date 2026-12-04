"""Tests for Step 3: CLI auth health reporting, tunnel timeout defaults, and hot node management."""

from __future__ import annotations

import json
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.deck import CliEngineProvider
from agy_hub.agent.providers.windows import IdeEngineProvider
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.schemas import UserPermissionGrant
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import NodeConfig, load_gateway_config
from agy_hub.gateway.db import HubDatabase
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET


@pytest.mark.asyncio
async def test_cli_auth_and_ide_health_detail_in_internal_health(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    # 1) Missing CLI binary -> engine_status="missing_binary"
    missing_bin = tmp_path / "missing_agy"
    cli_cfg = AgentConfig(
        platform="linux",
        engine="cli",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(tmp_path / "cli_brain"),
        db_path=str(tmp_path / "cli.db"),
        default_workspace=str(tmp_path),
        agy_bin=str(missing_bin),
    )
    cli_prov = CliEngineProvider(cli_cfg, RootRegistry())
    with TestClient(create_agent_app(cli_cfg, provider=cli_prov)) as client:
        r_missing = client.get("/internal/health")
        assert r_missing.status_code == 200
        body = r_missing.json()
        assert body["engine_alive"] is False
        assert body["engine_status"] == "missing_binary"
        assert "missing_agy" in body["engine_message"]

    # 2) Existing binary + auth failure -> "auth_required", recovered after ok execution
    real_bin = tmp_path / "agy"
    real_bin.write_text("#!/bin/sh\n", encoding="utf-8")
    cli_cfg_ok = cli_cfg.model_copy(update={"agy_bin": str(real_bin)})
    cli_prov_ok = CliEngineProvider(cli_cfg_ok, RootRegistry())
    with TestClient(create_agent_app(cli_cfg_ok, provider=cli_prov_ok)) as client:
        # Generic mention of "keyring" (e.g. Python package error) must NOT false-positive as auth_required
        cli_prov_ok._record_cli_auth_outcome(ok=False, error_text="ModuleNotFoundError: No module named 'keyring'")
        r_generic = client.get("/internal/health")
        assert r_generic.status_code == 200
        assert r_generic.json()["engine_alive"] is True
        assert r_generic.json()["engine_status"] == "ok"

        cli_prov_ok._record_cli_auth_outcome(ok=False, error_text="Error: authentication required (keyring locked)")
        assert await cli_prov_ok.is_engine_alive() is False
        r_auth = client.get("/internal/health")
        assert r_auth.status_code == 200
        assert r_auth.json()["engine_alive"] is False
        assert r_auth.json()["engine_status"] == "auth_required"
        assert "authentication required" in r_auth.json()["engine_message"]

        cli_prov_ok._record_cli_auth_outcome(ok=True)
        assert await cli_prov_ok.is_engine_alive() is True
        r_ok = client.get("/internal/health")
        assert r_ok.status_code == 200
        assert r_ok.json()["engine_alive"] is True
        assert r_ok.json()["engine_status"] == "ok"
        assert r_ok.json()["engine_message"] == ""

    # 3) IDE provider without active daemon hub -> "ide_not_running"
    ide_cfg = AgentConfig(
        platform="windows",
        engine="ide",
        internal_secret=TEST_INTERNAL_SECRET,
        brain_dir=str(tmp_path / "ide_brain"),
        db_path=str(tmp_path / "ide.db"),
        daemon_dir=str(tmp_path / "empty_daemon"),
        default_workspace=str(tmp_path),
    )
    ide_prov = IdeEngineProvider(ide_cfg, RootRegistry())
    with TestClient(create_agent_app(ide_cfg, provider=ide_prov)) as client:
        r_ide = client.get("/internal/health")
        assert r_ide.status_code == 200
        assert r_ide.json()["engine_alive"] is False
        assert r_ide.json()["engine_status"] == "ide_not_running"


def test_public_tunnel_node_auto_timeout_defaults() -> None:
    tunnel_node = NodeConfig(name="School", base_url="https://abc-xyz.trycloudflare.com")
    assert tunnel_node.health_timeout_seconds == 5.0

    lan_node = NodeConfig(name="Deck", base_url="http://192.168.0.21:8765")
    assert lan_node.health_timeout_seconds == 2.0

    local_https_node = NodeConfig(name="LocalHttps", base_url="https://127.0.0.1:8765")
    assert local_https_node.health_timeout_seconds == 2.0

    explicit_node = NodeConfig(
        name="Custom",
        base_url="https://abc-xyz.trycloudflare.com",
        health_timeout_seconds=8.5,
    )
    assert explicit_node.health_timeout_seconds == 8.5


def test_admin_hot_node_upsert_delete_persists_and_cleans_permissions(tmp_path: Path) -> None:
    cfg_path = tmp_path / "gateway_config.json"
    db_path = tmp_path / "hub.db"
    cfg_path.write_text(
        json.dumps(
            {
                "host": "127.0.0.1",
                "port": 8768,
                "db_path": str(db_path),
                "signing_secret": TEST_SIGNING_SECRET,
                "internal_secret": TEST_INTERNAL_SECRET,
                "allowed_origins": ["http://127.0.0.1"],
                "cookie_secure": False,
                "discord_webhook_url": "https://discord.com/api/webhooks/123/abc",
                "nodes": {
                    "deck": {
                        "name": "Steam Deck",
                        "base_url": "http://127.0.0.1:8765",
                        "is_local": True,
                    }
                },
            },
            indent=2,
        ),
        encoding="utf-8",
    )
    gw_cfg = load_gateway_config(cfg_path)

    db = HubDatabase(db_path)
    db.create_user(
        username="admin_u",
        password="AdminPassword!123",
        display_name="Admin",
        role="admin",
        default_node="deck",
        grants=[UserPermissionGrant(node_id="deck", can_write=True, can_delete=True)],
    )
    db.create_user(
        username="member_u",
        password="MemberPassword!123",
        display_name="Member",
        role="member",
        default_node="deck",
        grants=[UserPermissionGrant(node_id="deck", can_write=True, can_delete=False)],
    )

    def _mock_handler(request: httpx.Request) -> httpx.Response:
        if request.url.host == "school.trycloudflare.com" and request.url.path == "/internal/health":
            return httpx.Response(
                200,
                json={
                    "status": "healthy",
                    "version": "2.4.7",
                    "platform": "deck",
                    "engine": "cli",
                    "os": "linux",
                    "engine_alive": False,
                    "engine_status": "auth_required",
                    "engine_message": "Error: authentication required",
                },
            )
        if request.url.host == "127.0.0.1" and request.url.path == "/internal/health":
            return httpx.Response(
                200,
                json={
                    "status": "healthy",
                    "version": "2.4.7",
                    "platform": "deck",
                    "engine": "cli",
                    "os": "linux",
                    "engine_alive": True,
                    "engine_status": "ok",
                    "engine_message": "",
                },
            )
        return httpx.Response(404)

    gw_app = create_gateway_app(
        gw_cfg,
        db=db,
        http_client=httpx.AsyncClient(transport=httpx.MockTransport(_mock_handler)),
        enable_monitor=False,
    )

    with TestClient(gw_app) as client:
        member_login = client.post("/api/v2/auth/login", json={"username": "member_u", "password": "MemberPassword!123"})
        member_hdr = {"Authorization": f"Bearer {member_login.json()['tokens']['access_token']}"}
        r_mem = client.put(
            "/api/v2/admin/nodes/school_pc",
            headers=member_hdr,
            json={"name": "School PC", "base_url": "https://school.trycloudflare.com"},
        )
        assert r_mem.status_code == 403

        admin_login = client.post("/api/v2/auth/login", json={"username": "admin_u", "password": "AdminPassword!123"})
        admin_hdr = {"Authorization": f"Bearer {admin_login.json()['tokens']['access_token']}"}

        # Hot upsert school_pc -> persists + auto-grants admin + probes immediately
        r_put = client.put(
            "/api/v2/admin/nodes/school_pc",
            headers=admin_hdr,
            json={"name": "School PC", "base_url": "https://school.trycloudflare.com"},
        )
        assert r_put.status_code == 200
        put_body = r_put.json()
        assert put_body["ok"] is True
        assert put_body["persisted"] is True
        assert put_body["node"]["id"] == "school_pc"
        assert put_body["node"]["online"] is True
        assert put_body["node"]["engine"] == "cli"
        assert put_body["node"]["os"] == "linux"
        assert put_body["node"]["engine_status"] == "auth_required"
        assert "authentication required" in put_body["node"]["engine_message"]

        # Verify gateway_config.json persisted school_pc with 5.0s tunnel timeout & preserved other keys
        disk_cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
        assert disk_cfg["discord_webhook_url"] == "https://discord.com/api/webhooks/123/abc"
        assert disk_cfg["nodes"]["school_pc"]["health_timeout_seconds"] == 5.0

        # Reject invalid URL schemes and attempts to downgrade is_local on gateway node
        for bad_url in ("file:///etc/passwd", "ws://127.0.0.1:8765", "https://", "http://127.0.0.1:8765?x=1"):
            r_bad_url = client.put(
                "/api/v2/admin/nodes/bad_node",
                headers=admin_hdr,
                json={"name": "Bad", "base_url": bad_url},
            )
            assert r_bad_url.status_code == 422

        r_downgrade_local = client.put(
            "/api/v2/admin/nodes/deck",
            headers=admin_hdr,
            json={"name": "Steam Deck", "base_url": "http://127.0.0.1:8765", "is_local": False},
        )
        assert r_downgrade_local.status_code == 400

        # Cannot delete local gateway node
        r_del_local = client.delete("/api/v2/admin/nodes/deck", headers=admin_hdr)
        assert r_del_local.status_code == 400

        # Grant member_u access and set default_node, then delete school_pc -> cleans DB & config
        db.grant_node("member_u", "school_pc", can_write=True, can_delete=False)
        db.set_user_permissions(
            "member_u",
            [
                UserPermissionGrant(node_id="deck", can_write=True, can_delete=False),
                UserPermissionGrant(node_id="school_pc", can_write=True, can_delete=False),
            ],
            default_node="school_pc",
        )
        r_del = client.delete("/api/v2/admin/nodes/school_pc", headers=admin_hdr)
        assert r_del.status_code == 200
        assert r_del.json()["ok"] is True
        assert r_del.json()["persisted"] is True

        disk_after = json.loads(cfg_path.read_text(encoding="utf-8"))
        assert "school_pc" not in disk_after["nodes"]
        member_profile = db.get_user_profile_by_username("member_u")
        assert member_profile is not None
        assert "school_pc" not in member_profile.node_permissions
        assert member_profile.default_node == "deck"
