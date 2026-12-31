"""Tests for first-run-only admin bootstrap, self-service profile/password updates, node rename, and admin reset."""

from __future__ import annotations

from pathlib import Path

from fastapi.testclient import TestClient

from agy_hub.common.schemas import UserPermissionGrant
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET


def _make_empty_gateway(tmp_path: Path) -> tuple[TestClient, HubDatabase]:
    db = HubDatabase(tmp_path / "hub.db")
    cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        config_path=str(tmp_path / "gateway_config.json"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        allowed_origins=["https://agy.example.com"],
        cookie_secure=False,
        nodes={
            "home": NodeConfig(name="Home PC", base_url="http://127.0.0.1:18765", is_local=False),
            "lab": NodeConfig(name="Lab PC", base_url="http://127.0.0.1:18766", is_local=False),
        },
    )
    app = create_gateway_app(cfg, db=db, enable_monitor=False)
    return TestClient(app), db


def _bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def test_first_run_bootstrap_only_once_and_forces_admin(tmp_path: Path) -> None:
    client, db = _make_empty_gateway(tmp_path)
    with client:
        st = client.get("/api/v2/auth/bootstrap/status")
        assert st.status_code == 200
        assert st.json() == {"needs_bootstrap": True}

        # First bootstrap succeeds and forces role=admin with access to configured nodes
        r1 = client.post(
            "/api/v2/auth/bootstrap",
            json={
                "username": "Owner",
                "password": "StrongPassword!123",
                "display_name": "Site Owner",
                "device_info": "pytest",
            },
        )
        assert r1.status_code == 201
        body = r1.json()
        assert body["user"]["username"] == "owner"
        assert body["user"]["display_name"] == "Site Owner"
        assert body["user"]["role"] == "admin"
        assert set(body["user"]["allowed_nodes"]) == {"home", "lab"}
        assert body["tokens"]["access_token"]

        st2 = client.get("/api/v2/auth/bootstrap/status")
        assert st2.status_code == 200
        assert st2.json() == {"needs_bootstrap": False}

        # Second bootstrap attempt is permanently blocked (403)
        r2 = client.post(
            "/api/v2/auth/bootstrap",
            json={
                "username": "attacker",
                "password": "AttackerPassword!123",
                "display_name": "Evil",
            },
        )
        assert r2.status_code == 403
        assert db.count_users() == 1
        assert db.get_user_profile_by_username("attacker") is None


def test_only_admin_can_create_users_and_reset_passwords(tmp_path: Path) -> None:
    client, db = _make_empty_gateway(tmp_path)
    with client:
        boot = client.post(
            "/api/v2/auth/bootstrap",
            json={"username": "admin1", "password": "AdminPassword!123"},
        )
        assert boot.status_code == 201
        admin_tok = boot.json()["tokens"]["access_token"]

        # Admin creates member with write access only on "home"
        mk_member = client.post(
            "/api/v2/admin/users",
            headers=_bearer(admin_tok),
            json={
                "username": "alice",
                "password": "AlicePassword!123",
                "display_name": "Alice",
                "role": "member",
                "default_node": "home",
                "nodes": [{"node_id": "home", "can_write": True, "can_delete": False}],
            },
        )
        assert mk_member.status_code == 201

        login_alice = client.post(
            "/api/v2/auth/login",
            json={"username": "alice", "password": "AlicePassword!123", "device_info": "pytest"},
        )
        assert login_alice.status_code == 200
        alice_tok = login_alice.json()["tokens"]["access_token"]

        # Member cannot create admin or member accounts
        for target_role in ("admin", "member"):
            denied = client.post(
                "/api/v2/admin/users",
                headers=_bearer(alice_tok),
                json={
                    "username": f"evil_{target_role}",
                    "password": "EvilPassword!123",
                    "role": target_role,
                },
            )
            assert denied.status_code == 403

        # Member cannot reset another user's password
        reset_denied = client.post(
            "/api/v2/admin/users/admin1/password",
            headers=_bearer(alice_tok),
            json={"password": "NewPassword!999"},
        )
        assert reset_denied.status_code == 403

        # Admin can reset member password and revoke sessions
        reset_ok = client.post(
            "/api/v2/admin/users/alice/password",
            headers=_bearer(admin_tok),
            json={"password": "AliceNewPassword!456", "revoke_sessions": True},
        )
        assert reset_ok.status_code == 200
        assert reset_ok.json()["ok"] is True

        # Old password fails; new password succeeds
        old_login = client.post(
            "/api/v2/auth/login",
            json={"username": "alice", "password": "AlicePassword!123"},
        )
        assert old_login.status_code == 401
        new_login = client.post(
            "/api/v2/auth/login",
            json={"username": "alice", "password": "AliceNewPassword!456"},
        )
        assert new_login.status_code == 200


def test_self_service_profile_password_and_node_rename(tmp_path: Path) -> None:
    client, db = _make_empty_gateway(tmp_path)
    with client:
        boot = client.post(
            "/api/v2/auth/bootstrap",
            json={"username": "owner", "password": "OwnerPassword!123", "display_name": "Owner"},
        )
        assert boot.status_code == 201
        admin_tok = boot.json()["tokens"]["access_token"]

        db.create_user(
            username="bob",
            password="BobPassword!123",
            display_name="Bob",
            role="member",
            default_node="home",
            grants=[
                UserPermissionGrant(node_id="home", can_write=True, can_delete=False),
                UserPermissionGrant(node_id="lab", can_write=False, can_delete=False),
            ],
        )
        bob_login = client.post(
            "/api/v2/auth/login",
            json={"username": "bob", "password": "BobPassword!123", "device_info": "pytest-1"},
        )
        assert bob_login.status_code == 200
        bob_tok = bob_login.json()["tokens"]["access_token"]
        bob_refresh = bob_login.json()["tokens"]["refresh_token"]

        # Duplicate username conflict returns 409
        dup = client.patch(
            "/api/v2/auth/me/profile",
            headers=_bearer(bob_tok),
            json={"username": "owner"},
        )
        assert dup.status_code == 409

        # Bob updates own username and display_name
        upd = client.patch(
            "/api/v2/auth/me/profile",
            headers=_bearer(bob_tok),
            json={"username": "bobby", "display_name": "Bobby Chen"},
        )
        assert upd.status_code == 200
        assert upd.json()["username"] == "bobby"
        assert upd.json()["display_name"] == "Bobby Chen"

        # Wrong current password returns 400
        bad_pwd = client.post(
            "/api/v2/auth/me/password",
            headers=_bearer(bob_tok),
            json={"current_password": "WrongPassword!", "new_password": "BobbyNewPassword!789"},
        )
        assert bad_pwd.status_code == 400

        # Correct current password rotates tokens and revokes old refresh session
        good_pwd = client.post(
            "/api/v2/auth/me/password",
            headers=_bearer(bob_tok),
            json={
                "current_password": "BobPassword!123",
                "new_password": "BobbyNewPassword!789",
                "revoke_other_sessions": True,
                "device_info": "pytest-2",
            },
        )
        assert good_pwd.status_code == 200
        new_bob_tok = good_pwd.json()["tokens"]["access_token"]
        assert new_bob_tok

        old_refresh = client.post("/api/v2/auth/refresh", json={"refresh_token": bob_refresh})
        assert old_refresh.status_code == 401

        login_new = client.post(
            "/api/v2/auth/login",
            json={"username": "bobby", "password": "BobbyNewPassword!789"},
        )
        assert login_new.status_code == 200

        # Node rename: writable member succeeds on 'home', denied on read-only 'lab'
        ren_home = client.patch(
            "/api/v2/nodes/home/name",
            headers=_bearer(new_bob_tok),
            json={"name": "Friend Home Rig"},
        )
        assert ren_home.status_code == 200
        assert ren_home.json()["node"]["name"] == "Friend Home Rig"

        ren_lab_denied = client.patch(
            "/api/v2/nodes/lab/name",
            headers=_bearer(new_bob_tok),
            json={"name": "Hacked Lab"},
        )
        assert ren_lab_denied.status_code == 403

        # Admin can rename any node
        ren_lab_admin = client.patch(
            "/api/v2/nodes/lab/name",
            headers=_bearer(admin_tok),
            json={"name": "Lab Primary"},
        )
        assert ren_lab_admin.status_code == 200
        assert ren_lab_admin.json()["node"]["name"] == "Lab Primary"
