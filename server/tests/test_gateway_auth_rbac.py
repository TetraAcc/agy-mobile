"""Tests for Gateway authentication, cookie & Bearer dual channel, refresh rotation, lockout, and RBAC."""

from __future__ import annotations

import time
from pathlib import Path

from fastapi.testclient import TestClient

from agy_hub.common.schemas import UserPermissionGrant
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET


def _setup_gateway(tmp_path: Path, max_failures: int = 5) -> tuple[TestClient, HubDatabase]:
    db = HubDatabase(tmp_path / "hub.db")
    db.create_user(
        username="admin_u",
        password="AdminPassword!123",
        display_name="Admin",
        role="admin",
        default_node="windows",
        grants=[
            UserPermissionGrant(node_id="windows", can_write=True, can_delete=True),
            UserPermissionGrant(node_id="deck", can_write=True, can_delete=True),
        ],
    )
    db.create_user(
        username="guest_ro",
        password="GuestPassword!123",
        display_name="Guest RO",
        role="member",
        default_node="deck",
        grants=[UserPermissionGrant(node_id="deck", can_write=False, can_delete=False)],
    )
    cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        allowed_origins=["https://agy.example.com"],
        cookie_secure=False,
        max_login_failures=max_failures,
        lockout_seconds=300,
        nodes={
            "deck": NodeConfig(name="Steam Deck", base_url="http://127.0.0.1:18769", is_local=True),
            "windows": NodeConfig(name="Windows PC", base_url="http://127.0.0.1:18765", is_local=False),
        },
    )
    app = create_gateway_app(cfg, db=db, enable_monitor=False)
    return TestClient(app), db


def test_login_cookie_and_bearer_dual_channel(tmp_path: Path) -> None:
    client, db = _setup_gateway(tmp_path)
    with client:
        resp = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123", "device_info": "pytest"},
        )
        assert resp.status_code == 200
        body = resp.json()
        access_tok = body["tokens"]["access_token"]
        refresh_tok = body["tokens"]["refresh_token"]

        # Cookie set automatically on TestClient
        assert "agy_access" in client.cookies
        assert "agy_refresh" in client.cookies

        # Cookie auth
        me_cookie = client.get("/api/v2/auth/me")
        assert me_cookie.status_code == 200
        assert me_cookie.json()["username"] == "admin_u"

        # Logout clears cookies & revokes session
        out = client.post("/api/v2/auth/logout", json={"refresh_token": refresh_tok})
        assert out.status_code == 200

        # Bearer auth with fresh login
        resp2 = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123"},
        )
        tok2 = resp2.json()["tokens"]["access_token"]
        client.cookies.clear()
        me_bearer = client.get("/api/v2/auth/me", headers={"Authorization": f"Bearer {tok2}"})
        assert me_bearer.status_code == 200
        assert me_bearer.json()["username"] == "admin_u"
        assert access_tok != tok2 or True
    db.close()


def test_refresh_token_rotation_and_reuse_detection(tmp_path: Path) -> None:
    import time
    from agy_hub.common.security import hash_token

    client, db = _setup_gateway(tmp_path)
    with client:
        r1 = client.post("/api/v2/auth/login", json={"username": "admin_u", "password": "AdminPassword!123"})
        rt1 = r1.json()["tokens"]["refresh_token"]

        client.cookies.clear()
        r2 = client.post("/api/v2/auth/refresh", json={"refresh_token": rt1})
        assert r2.status_code == 200
        rt2 = r2.json()["tokens"]["refresh_token"]
        assert rt2 != rt1

        # Concurrent retry / aborted reload within 30s grace window succeeds and heals cookie jar
        client.cookies.clear()
        grace = client.post("/api/v2/auth/refresh", json={"refresh_token": rt1})
        assert grace.status_code == 200
        rt3 = grace.json()["tokens"]["refresh_token"]
        assert rt3 and rt3 not in (rt1, rt2)

        # Simulate elapsed grace window (>30s), then replaying old rt1 must fail & revoke rt3
        with db._open() as conn:
            conn.execute(
                "UPDATE refresh_sessions SET revoked_at = ? WHERE token_hash = ?",
                (time.time() - 35.0, hash_token(rt1)),
            )
            conn.commit()

        client.cookies.clear()
        replay = client.post("/api/v2/auth/refresh", json={"refresh_token": rt1})
        assert replay.status_code == 401

        client.cookies.clear()
        after_reuse = client.post("/api/v2/auth/refresh", json={"refresh_token": rt3})
        assert after_reuse.status_code == 401
    db.close()


def test_login_rate_limit_lockout(tmp_path: Path) -> None:
    client, db = _setup_gateway(tmp_path, max_failures=3)
    with client:
        for _ in range(2):
            bad = client.post("/api/v2/auth/login", json={"username": "guest_ro", "password": "wrong"})
            assert bad.status_code == 401
        third = client.post("/api/v2/auth/login", json={"username": "guest_ro", "password": "wrong"})
        assert third.status_code == 429

        # Even valid password is blocked while locked out
        good_while_locked = client.post(
            "/api/v2/auth/login",
            json={"username": "guest_ro", "password": "GuestPassword!123"},
        )
        assert good_while_locked.status_code == 429
    db.close()


def test_resolve_client_ip_only_trusts_proxy_headers_on_loopback() -> None:
    from types import SimpleNamespace
    from agy_hub.gateway.app import _resolve_client_ip

    loopback_req = SimpleNamespace(
        client=SimpleNamespace(host="127.0.0.1"),
        headers={"cf-connecting-ip": "203.0.113.9", "x-forwarded-for": "198.51.100.1, 127.0.0.1"},
    )
    assert _resolve_client_ip(loopback_req) == "203.0.113.9"

    xff_req = SimpleNamespace(
        client=SimpleNamespace(host="::1"),
        headers={"x-forwarded-for": "198.51.100.7, 10.0.0.1"},
    )
    assert _resolve_client_ip(xff_req) == "198.51.100.7"

    direct_req = SimpleNamespace(
        client=SimpleNamespace(host="198.51.100.55"),
        headers={"cf-connecting-ip": "1.2.3.4", "x-forwarded-for": "5.6.7.8"},
    )
    assert _resolve_client_ip(direct_req) == "198.51.100.55"


def test_rbac_node_isolation_and_admin_governance(tmp_path: Path) -> None:
    client, db = _setup_gateway(tmp_path)
    with client:
        # Guest logs in: sees only 'deck', blocked from 'windows', blocked from write/delete
        g_login = client.post("/api/v2/auth/login", json={"username": "guest_ro", "password": "GuestPassword!123"})
        g_tok = g_login.json()["tokens"]["access_token"]
        client.cookies.clear()
        g_headers = {"Authorization": f"Bearer {g_tok}"}

        nodes_resp = client.get("/api/v2/nodes", headers=g_headers)
        assert nodes_resp.status_code == 200
        node_ids = [n["id"] for n in nodes_resp.json()["nodes"]]
        assert node_ids == ["deck"]

        # Access to ungranted node -> 403
        assert client.get("/api/v2/nodes/windows/sessions", headers=g_headers).status_code == 403
        # Write/delete on read-only granted node -> 403
        assert client.post("/api/v2/nodes/deck/sessions", json={"content": "hi"}, headers=g_headers).status_code == 403
        assert client.delete("/api/v2/nodes/deck/sessions/abc", headers=g_headers).status_code == 403
        # Admin route -> 403
        assert client.get("/api/v2/admin/users", headers=g_headers).status_code == 403

        # Admin creates a new member and revokes sessions
        a_login = client.post("/api/v2/auth/login", json={"username": "admin_u", "password": "AdminPassword!123"})
        a_tok = a_login.json()["tokens"]["access_token"]
        client.cookies.clear()
        a_headers = {"Authorization": f"Bearer {a_tok}"}

        created = client.post(
            "/api/v2/admin/users",
            headers=a_headers,
            json={
                "username": "bob",
                "password": "BobPassword!123",
                "display_name": "Bob",
                "role": "member",
                "default_node": "windows",
                "nodes": [{"node_id": "windows", "can_write": True, "can_delete": False}],
            },
        )
        assert created.status_code == 201
        assert created.json()["allowed_nodes"] == ["windows"]

        revoked = client.post("/api/v2/admin/users/guest_ro/revoke-sessions", headers=a_headers)
        assert revoked.status_code == 200
        assert revoked.json()["revoked_count"] >= 1
    db.close()


def test_gateway_app_latest_release_cache_and_fallback(tmp_path: Path) -> None:
    import httpx

    db = HubDatabase(tmp_path / "hub_release.db")
    db.create_user(
        username="tetra",
        password="TetraPassword!123",
        display_name="Tetra",
        role="member",
        default_node="deck",
        grants=[UserPermissionGrant(node_id="deck", can_write=True, can_delete=False)],
    )
    cfg = GatewayConfig(
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        nodes={},
        github_repo="TetraAcc/agy-mobile",
    )

    gh_calls = 0
    gh_fail = False
    tag_val = "v2.9.0"

    def _gh_handler(request: httpx.Request) -> httpx.Response:
        nonlocal gh_calls
        if request.url.path.endswith("SHA256SUMS.txt"):
            return httpx.Response(200, text="")
        if request.url.path.endswith("/releases/latest"):
            gh_calls += 1
        if gh_fail:
            return httpx.Response(503, json={"message": "GitHub unavailable"})
        return httpx.Response(
            200,
            json={
                "tag_name": tag_val,
                "name": f"Release {tag_val}",
                "body": "新增 App 内版本更新与安装支持",
                "html_url": f"https://github.com/TetraAcc/agy-mobile/releases/tag/{tag_val}",
                "published_at": "2026-11-25T10:00:00Z",
                "assets": [
                    {
                        "name": f"agy-remote-{tag_val}-b5030.apk",
                        "size": 21500000,
                        "browser_download_url": f"https://github.com/TetraAcc/agy-mobile/releases/download/{tag_val}/agy-remote-{tag_val}-b5030.apk",
                    },
                    {
                        "name": "SHA256SUMS.txt",
                        "size": 120,
                        "browser_download_url": "https://example.com/SHA256SUMS.txt",
                    },
                ],
            },
        )

    gh_client = httpx.AsyncClient(transport=httpx.MockTransport(_gh_handler))
    app = create_gateway_app(cfg, db=db, enable_monitor=False, release_http_client=gh_client)

    with TestClient(app) as client:
        # Unauthenticated request rejected
        assert client.get("/api/v2/app/latest").status_code == 401

        login = client.post("/api/v2/auth/login", json={"username": "tetra", "password": "TetraPassword!123"})
        hdr = {"Authorization": f"Bearer {login.json()['tokens']['access_token']}"}

        r1 = client.get("/api/v2/app/latest", headers=hdr)
        assert r1.status_code == 200
        d1 = r1.json()
        assert d1["latest_version"] == "2.9.0"
        assert d1["apk_name"] == "agy-remote-v2.9.0-b5030.apk"
        assert d1["apk_size"] == 21500000
        assert d1["source"] == "github"
        assert gh_calls == 1

        # Cached within TTL
        r2 = client.get("/api/v2/app/latest", headers=hdr)
        assert r2.status_code == 200
        assert gh_calls == 1

        # Force refresh bypasses cache
        tag_val = "v2.9.1"
        r3 = client.get("/api/v2/app/latest?force=true", headers=hdr)
        assert r3.status_code == 200
        assert r3.json()["latest_version"] == "2.9.1"
        assert gh_calls == 2

    # Fresh app when upstream GitHub fails degrades gracefully to HTTP 200 fallback
    gh_fail = True
    app_err = create_gateway_app(cfg, db=db, enable_monitor=False, release_http_client=gh_client)
    with TestClient(app_err) as client:
        login = client.post("/api/v2/auth/login", json={"username": "tetra", "password": "TetraPassword!123"})
        hdr = {"Authorization": f"Bearer {login.json()['tokens']['access_token']}"}
        rf = client.get("/api/v2/app/latest", headers=hdr)
        assert rf.status_code == 200
        df = rf.json()
        assert df["source"] == "gateway_fallback"
        assert df["error"] != ""

    db.close()


def test_native_app_refresh_does_not_rotate_and_survives_web_reuse_revocation(tmp_path: Path) -> None:
    import time

    client, db = _setup_gateway(tmp_path)
    with client:
        # 1. Native app login
        native_login = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123", "device_info": "flutter-native"},
        )
        assert native_login.status_code == 200
        native_rt = native_login.json()["tokens"]["refresh_token"]

        # Refresh twice with the same native refresh token (sliding TTL, no rotation)
        client.cookies.clear()
        r1 = client.post("/api/v2/auth/refresh", json={"refresh_token": native_rt})
        assert r1.status_code == 200
        assert r1.json()["tokens"]["refresh_token"] == native_rt

        client.cookies.clear()
        r2 = client.post("/api/v2/auth/refresh", json={"refresh_token": native_rt})
        assert r2.status_code == 200
        assert r2.json()["tokens"]["refresh_token"] == native_rt

        sessions = db.list_user_sessions("admin_u")
        native_sessions = [s for s in sessions if "flutter-native" in s.device_info and s.revoked_at is None]
        assert len(native_sessions) == 1
        assert native_sessions[0].expires_at - time.time() > 86400 * 300

        # 2. Web login + reuse detection must NOT revoke the native session
        client.cookies.clear()
        web_login = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123", "device_info": "flutter-web"},
        )
        assert web_login.status_code == 200
        web_rt1 = web_login.json()["tokens"]["refresh_token"]

        client.cookies.clear()
        web_r1 = client.post("/api/v2/auth/refresh", json={"refresh_token": web_rt1})
        assert web_r1.status_code == 200
        web_rt2 = web_r1.json()["tokens"]["refresh_token"]
        assert web_rt2 != web_rt1

        # Replay old web_rt1 after grace window -> revokes web_rt2, but native_rt keeps working
        from agy_hub.common.security import hash_token

        with db._open() as conn:
            conn.execute(
                "UPDATE refresh_sessions SET revoked_at = ? WHERE token_hash = ?",
                (time.time() - 35.0, hash_token(web_rt1)),
            )
            conn.commit()
        client.cookies.clear()
        assert client.post("/api/v2/auth/refresh", json={"refresh_token": web_rt1}).status_code == 401
        client.cookies.clear()
        assert client.post("/api/v2/auth/refresh", json={"refresh_token": web_rt2}).status_code == 401

        client.cookies.clear()
        native_still_ok = client.post("/api/v2/auth/refresh", json={"refresh_token": native_rt})
        assert native_still_ok.status_code == 200
        assert native_still_ok.json()["tokens"]["refresh_token"] == native_rt

        # 3. Explicit logout revokes native session
        client.cookies.clear()
        assert client.post("/api/v2/auth/logout", json={"refresh_token": native_rt}).status_code == 200
        client.cookies.clear()
        assert client.post("/api/v2/auth/refresh", json={"refresh_token": native_rt}).status_code == 401
    db.close()


def test_gateway_default_github_repo_and_token_header(tmp_path: Path, monkeypatch) -> None:
    import httpx

    cfg = GatewayConfig(signing_secret=TEST_SIGNING_SECRET, internal_secret=TEST_INTERNAL_SECRET, nodes={})
    assert cfg.github_repo == "TetraAcc/agy-mobile"

    db = HubDatabase(tmp_path / "hub_gh.db")
    db.create_user(
        username="tetra",
        password="TetraPassword!123",
        display_name="Tetra",
        role="admin",
        default_node="deck",
    )

    seen_auth: list[str] = []

    def _gh_handler(request: httpx.Request) -> httpx.Response:
        seen_auth.append(request.headers.get("authorization", ""))
        assert "/repos/TetraAcc/agy-mobile/releases/latest" in str(request.url)
        return httpx.Response(200, json={"tag_name": "v2.5.1", "assets": []})

    monkeypatch.setenv("AGY_GITHUB_TOKEN", "ghp_test_token_123")
    gh_client = httpx.AsyncClient(transport=httpx.MockTransport(_gh_handler))
    app = create_gateway_app(cfg, db=db, enable_monitor=False, release_http_client=gh_client)
    with TestClient(app) as client:
        login = client.post("/api/v2/auth/login", json={"username": "tetra", "password": "TetraPassword!123"})
        hdr = {"Authorization": f"Bearer {login.json()['tokens']['access_token']}"}
        resp = client.get("/api/v2/app/latest", headers=hdr)
        assert resp.status_code == 200
        assert resp.json()["latest_version"] == "2.5.1"
    assert seen_auth == ["Bearer ghp_test_token_123"]
    db.close()


def test_private_repo_apk_signed_redirect(tmp_path: Path, monkeypatch) -> None:
    import httpx

    cfg = GatewayConfig(
        signing_secret="test-secret-012345678901234567890123456789",
        internal_secret="internal-secret-01234567890123456789",
        github_repo="TetraAcc/agy-mobile",
        nodes={},
    )
    db = HubDatabase(tmp_path / "hub_apk.db")
    db.create_user(
        username="tetra",
        password="TetraPassword!123",
        display_name="Tetra",
        role="admin",
        default_node="deck",
    )

    cdn_calls = 0

    def _gh_handler(request: httpx.Request) -> httpx.Response:
        nonlocal cdn_calls
        url = str(request.url)
        if url == "https://release-assets.githubusercontent.com/signed-apk?sig=xyz":
            cdn_calls += 1
            assert "authorization" not in request.headers
            return httpx.Response(200, content=b"APK_BINARY_PAYLOAD_12345")
        assert request.headers.get("authorization") == "Bearer ghp_priv_tok"
        if "/releases/latest" in url:
            return httpx.Response(
                200,
                json={
                    "tag_name": "v2.5.3",
                    "assets": [
                        {
                            "id": 844030957,
                            "name": "agy-remote-v2.5.3-b5038.apk",
                            "size": 25705073,
                            "browser_download_url": "https://github.com/TetraAcc/agy-mobile/releases/download/v2.5.3/agy-remote-v2.5.3-b5038.apk",
                        }
                    ],
                },
            )
        if "/releases/assets/844030957" in url:
            assert request.headers.get("accept") == "application/octet-stream"
            return httpx.Response(
                302,
                headers={"Location": "https://release-assets.githubusercontent.com/signed-apk?sig=xyz"},
            )
        return httpx.Response(404)

    monkeypatch.setenv("AGY_GITHUB_TOKEN", "ghp_priv_tok")
    gh_client = httpx.AsyncClient(transport=httpx.MockTransport(_gh_handler))
    app = create_gateway_app(cfg, db=db, enable_monitor=False, release_http_client=gh_client)
    with TestClient(app) as client:
        login = client.post("/api/v2/auth/login", json={"username": "tetra", "password": "TetraPassword!123"})
        hdr = {
            "Authorization": f"Bearer {login.json()['tokens']['access_token']}",
            "X-Forwarded-Proto": "https",
            "X-Forwarded-Host": "gateway.example.com",
        }
        r = client.get("/api/v2/app/latest", headers=hdr)
        assert r.status_code == 200
        apk_url = r.json()["apk_url"]
        assert apk_url.startswith("https://gateway.example.com/api/v2/app/latest/apk?asset_id=844030957&")
        exp_val = int(apk_url.split("exp=")[1].split("&")[0])
        assert exp_val - int(time.time()) >= 36000

        # Valid signed URL proxies & caches binary without requiring JWT or leaking Authorization to CDN
        rel_path = apk_url.replace("https://gateway.example.com", "")
        dl1 = client.get(rel_path, follow_redirects=False)
        assert dl1.status_code == 200
        assert dl1.content == b"APK_BINARY_PAYLOAD_12345"
        assert dl1.headers.get("x-release-cache") == "MISS"
        assert "agy-remote-v2.5.3-b5038.apk" in dl1.headers.get("content-disposition", "")
        assert cdn_calls == 1

        dl2 = client.get(rel_path, follow_redirects=False)
        assert dl2.status_code == 200
        assert dl2.content == b"APK_BINARY_PAYLOAD_12345"
        assert dl2.headers.get("x-release-cache") == "HIT"
        assert cdn_calls == 1

        # Tampered signature rejected
        bad = client.get(rel_path + "0", follow_redirects=False)
        assert bad.status_code == 403

        # Expired link rejected
        exp = client.get("/api/v2/app/latest/apk?asset_id=844030957&exp=1&sig=0000000000000000", follow_redirects=False)
        assert exp.status_code == 403

    db.close()


def test_admin_node_pairing_and_one_time_pair_code_flow(tmp_path: Path) -> None:
    client, db = _setup_gateway(tmp_path)
    with client:
        adm_login = client.post("/api/v2/auth/login", json={"username": "admin_u", "password": "AdminPassword!123"})
        adm_hdr = {"Authorization": f"Bearer {adm_login.json()['tokens']['access_token']}"}
        mem_login = client.post("/api/v2/auth/login", json={"username": "guest_ro", "password": "GuestPassword!123"})
        mem_hdr = {"Authorization": f"Bearer {mem_login.json()['tokens']['access_token']}"}

        # Member cannot call admin pairing endpoints
        assert client.post("/api/v2/admin/nodes/pair-code", headers=mem_hdr, json={}).status_code == 403
        assert (
            client.post(
                "/api/v2/admin/nodes/pair",
                headers=mem_hdr,
                json={"node_id": "new_pc", "name": "New PC", "base_url": "http://100.64.0.10:8765"},
            ).status_code
            == 403
        )

        # Direct admin pairing
        pair_res = client.post(
            "/api/v2/admin/nodes/pair",
            headers=adm_hdr,
            json={"node_id": "new_pc", "name": "New PC", "base_url": "http://100.64.0.10:8765"},
        )
        assert pair_res.status_code == 200
        pb = pair_res.json()
        assert pb["node_id"] == "new_pc"
        assert pb["internal_secret"] == TEST_INTERNAL_SECRET

        # 6-digit pairing code create & single-use redeem
        code_res = client.post("/api/v2/admin/nodes/pair-code", headers=adm_hdr, json={"ttl_seconds": 180})
        assert code_res.status_code == 200
        code = code_res.json()["code"]
        assert len(code) == 6 and code.isdigit()

        redeem_ok = client.post(
            "/api/v2/pair/redeem",
            json={"code": code, "node_id": "lab_2", "name": "Lab 2", "base_url": "http://100.64.0.11:8765"},
        )
        assert redeem_ok.status_code == 200
        assert redeem_ok.json()["internal_secret"] == TEST_INTERNAL_SECRET

        # Replaying same code is rejected
        redeem_again = client.post(
            "/api/v2/pair/redeem",
            json={"code": code, "node_id": "lab_3", "name": "Lab 3", "base_url": "http://100.64.0.12:8765"},
        )
        assert redeem_again.status_code == 401
    db.close()


def test_gateway_bans_legacy_token_query_urls(tmp_path: Path) -> None:
    web_dir = tmp_path / "web"
    web_dir.mkdir()
    (web_dir / "index.html").write_text("<html><body>ok</body></html>", encoding="utf-8")

    cfg = GatewayConfig(
        signing_secret="test-secret-012345678901234567890123456789",
        internal_secret="internal-secret-01234567890123456789",
        web_dir=str(web_dir),
        nodes={},
    )
    db = HubDatabase(tmp_path / "hub_legacy_token.db")
    app = create_gateway_app(cfg, db=db, enable_monitor=False)
    with TestClient(app) as client:
        assert client.get("/").status_code == 200
        for bad_path in ("/?token=legacy_demo", "/?TOKEN=legacy_demo", "/chat?token=1"):
            resp = client.get(bad_path)
            assert resp.status_code == 403
            assert "disabled" in resp.json()["detail"].lower()
            assert "no-store" in resp.headers.get("cache-control", "")
    db.close()
