"""Tests for GatewayUpdater (SHA256 verification, protected files, RBAC, idle auto-update)."""

from __future__ import annotations

import hashlib
import io
import json
import tarfile
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.common.schemas import GatewayAutoUpdateConfigRequest, UserPermissionGrant
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig, load_gateway_config, write_restricted_json
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.registry import NodeRegistryManager
from agy_hub.gateway.updater import GatewayUpdater
from tests.conftest import TEST_INTERNAL_SECRET, TEST_SIGNING_SECRET


def _build_bundle_bytes(
    *,
    version: str = "9.9.9",
    web_marker: str = "NEW_WEB_BUILD",
    include_bad_traversal: bool = False,
) -> bytes:
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as tf:
        def _add(name: str, data: bytes) -> None:
            info = tarfile.TarInfo(name=name)
            info.size = len(data)
            tf.addfile(info, io.BytesIO(data))

        if include_bad_traversal:
            _add("../evil.txt", b"pwned")
        _add("web/index.html", f"<html>{web_marker}</html>".encode("utf-8"))
        _add("web/main.dart.js", f"// {web_marker}".encode("utf-8"))
        _add("server/agy_hub/__init__.py", f'__version__ = "{version}"\n'.encode("utf-8"))
        _add("server/agy_hub/common/sandbox.py", b"# OVERWRITTEN_SANDBOX\n")
        _add("server/agy_hub/im_bridge/secret.py", b"# OVERWRITTEN_BRIDGE\n")
        _add("server/agy_hub/gateway/marker.py", f"MARKER = '{web_marker}'\n".encode("utf-8"))
        _add("server/server.py", b"# OVERWRITTEN_SERVER_PY\n")
        _add("server/pyproject.toml", f'[project]\nversion = "{version}"\n'.encode("utf-8"))
    return buf.getvalue()


def _make_release_client(
    bundle_bytes: bytes,
    *,
    version: str = "9.9.9",
    checksum_override: str | None = None,
    include_checksum: bool = True,
    checksum_text_override: str | None = None,
) -> httpx.AsyncClient:
    bundle_name = f"gateway-bundle-v{version}-b9999.tar.gz"
    digest = checksum_override if checksum_override is not None else hashlib.sha256(bundle_bytes).hexdigest()
    checksum_text = (
        checksum_text_override.encode("utf-8")
        if checksum_text_override is not None
        else f"{digest}  {bundle_name}\n".encode("utf-8")
    )
    assets = [
        {
            "id": 101,
            "name": bundle_name,
            "size": len(bundle_bytes),
            "browser_download_url": f"https://example.invalid/dl/{bundle_name}",
        },
    ]
    if include_checksum:
        assets.append(
            {
                "id": 102,
                "name": "SHA256SUMS-gateway.txt",
                "size": len(checksum_text),
                "browser_download_url": "https://example.invalid/dl/SHA256SUMS-gateway.txt",
            }
        )
    release_json = {
        "tag_name": f"v{version}",
        "html_url": f"https://github.com/TetraAcc/TetraSync/releases/tag/v{version}",
        "published_at": "2026-12-19T12:00:00Z",
        "assets": assets,
    }

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/releases/latest"):
            return httpx.Response(200, json=release_json)
        if request.url.path.endswith(bundle_name) or request.url.path.endswith("/releases/assets/101"):
            return httpx.Response(200, content=bundle_bytes)
        if request.url.path.endswith("SHA256SUMS-gateway.txt") or request.url.path.endswith("/releases/assets/102"):
            return httpx.Response(200, content=checksum_text)
        return httpx.Response(404, json={"detail": "not found"})

    return httpx.AsyncClient(transport=httpx.MockTransport(handler))


def _make_node_client(running_box: dict[str, int]) -> httpx.AsyncClient:
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == "/agent/sessions":
            cnt = int(running_box["count"])
            return httpx.Response(200, json={"running_session_ids": [f"s{i}" for i in range(cnt)]})
        return httpx.Response(200, json={"status": "healthy"})

    return httpx.AsyncClient(transport=httpx.MockTransport(handler))


def _seed_server_dir(tmp_path: Path) -> tuple[Path, Path]:
    server_dir = tmp_path / "server"
    web_dir = tmp_path / "web_dist"
    (server_dir / "agy_hub" / "common").mkdir(parents=True, exist_ok=True)
    (server_dir / "agy_hub" / "im_bridge").mkdir(parents=True, exist_ok=True)
    (server_dir / "agy_hub" / "gateway").mkdir(parents=True, exist_ok=True)
    web_dir.mkdir(parents=True, exist_ok=True)

    (server_dir / "server.py").write_text("# ORIGINAL_SERVER_PY\n", encoding="utf-8")
    (server_dir / "agy_hub" / "common" / "sandbox.py").write_text("# ORIGINAL_SANDBOX\n", encoding="utf-8")
    (server_dir / "agy_hub" / "im_bridge" / "secret.py").write_text("# ORIGINAL_BRIDGE\n", encoding="utf-8")
    (server_dir / "agy_hub" / "gateway" / "obsolete_module.py").write_text("# STALE\n", encoding="utf-8")
    (server_dir / "agy_hub" / "__init__.py").write_text('__version__ = "2.9.13"\n', encoding="utf-8")
    (web_dir / "index.html").write_text("<html>OLD_WEB</html>", encoding="utf-8")
    (web_dir / "main.dart.js").write_text("// OLD_WEB", encoding="utf-8")
    return server_dir, web_dir


@pytest.mark.asyncio
async def test_gateway_updater_apply_protects_private_files_and_validates_sha256(tmp_path: Path) -> None:
    server_dir, web_dir = _seed_server_dir(tmp_path)
    bundle = _build_bundle_bytes(version="9.9.9", web_marker="V999")
    restarted = {"count": 0}
    running = {"count": 0}

    cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        nodes={"home": NodeConfig(name="Home", base_url="http://127.0.0.1:18765")},
    )
    node_client = _make_node_client(running)
    registry = NodeRegistryManager(cfg.nodes, http_client=node_client)
    registry.get_all_nodes()
    await registry.probe_all()

    # 1. Bad SHA256 must abort cleanly
    bad_gh = _make_release_client(bundle, version="9.9.9", checksum_override="0" * 64)
    updater_bad = GatewayUpdater(
        config=cfg,
        registry=registry,
        http_client=node_client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=bad_gh,
        restart_callback=lambda: restarted.__setitem__("count", restarted["count"] + 1),
    )
    res_bad = await updater_bad.apply_update(force=False)
    assert res_bad.ok is False
    assert "SHA256" in res_bad.message
    assert restarted["count"] == 0
    assert "OLD_WEB" in (web_dir / "index.html").read_text(encoding="utf-8")

    # 1b. Missing SHA256SUMS asset must fail-closed
    no_sum_gh = _make_release_client(bundle, version="9.9.9", include_checksum=False)
    updater_no_sum = GatewayUpdater(
        config=cfg,
        registry=registry,
        http_client=node_client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=no_sum_gh,
        restart_callback=lambda: restarted.__setitem__("count", restarted["count"] + 1),
    )
    res_no_sum = await updater_no_sum.apply_update(force=False)
    assert res_no_sum.ok is False
    assert "SHA256SUMS" in res_no_sum.message
    assert restarted["count"] == 0

    # 1c. Missing entry in SHA256SUMS must fail-closed
    empty_sum_gh = _make_release_client(
        bundle,
        version="9.9.9",
        checksum_text_override="a" * 64 + "  other-asset.tar.gz\n",
    )
    updater_empty_sum = GatewayUpdater(
        config=cfg,
        registry=registry,
        http_client=node_client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=empty_sum_gh,
        restart_callback=lambda: restarted.__setitem__("count", restarted["count"] + 1),
    )
    res_empty_sum = await updater_empty_sum.apply_update(force=False)
    assert res_empty_sum.ok is False
    assert "校验条目" in res_empty_sum.message
    assert restarted["count"] == 0

    # 2. Path traversal archive must be rejected
    evil_bundle = _build_bundle_bytes(version="9.9.9", include_bad_traversal=True)
    evil_gh = _make_release_client(evil_bundle, version="9.9.9")
    updater_evil = GatewayUpdater(
        config=cfg,
        registry=registry,
        http_client=node_client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=evil_gh,
        restart_callback=lambda: restarted.__setitem__("count", restarted["count"] + 1),
    )
    res_evil = await updater_evil.apply_update(force=False)
    assert res_evil.ok is False
    assert "Unsafe archive" in res_evil.message
    assert restarted["count"] == 0

    # 3. Valid bundle succeeds, updates web & gateway, preserves protected files
    good_gh = _make_release_client(bundle, version="9.9.9")
    updater_ok = GatewayUpdater(
        config=cfg,
        registry=registry,
        http_client=node_client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=good_gh,
        restart_callback=lambda: restarted.__setitem__("count", restarted["count"] + 1),
    )
    res_ok = await updater_ok.apply_update(force=False)
    assert res_ok.ok is True
    assert res_ok.updated is True
    assert res_ok.restarting is True
    assert restarted["count"] == 1
    assert "V999" in (web_dir / "index.html").read_text(encoding="utf-8")
    assert "V999" in (server_dir / "agy_hub" / "gateway" / "marker.py").read_text(encoding="utf-8")
    assert "ORIGINAL_SERVER_PY" in (server_dir / "server.py").read_text(encoding="utf-8")
    assert "OVERWRITTEN_SANDBOX" in (server_dir / "agy_hub" / "common" / "sandbox.py").read_text(encoding="utf-8")
    assert "ORIGINAL_BRIDGE" in (server_dir / "agy_hub" / "im_bridge" / "secret.py").read_text(encoding="utf-8")
    assert not (server_dir / "agy_hub" / "gateway" / "obsolete_module.py").exists()

    await bad_gh.aclose()
    await no_sum_gh.aclose()
    await empty_sum_gh.aclose()
    await evil_gh.aclose()
    await good_gh.aclose()
    await node_client.aclose()


@pytest.mark.asyncio
async def test_gateway_idle_auto_update_waits_and_resets_on_active_sessions(tmp_path: Path) -> None:
    server_dir, web_dir = _seed_server_dir(tmp_path)
    bundle = _build_bundle_bytes(version="9.9.9", web_marker="AUTO_OK")
    restarted = {"count": 0}
    running = {"count": 1}

    cfg = GatewayConfig(
        db_path=str(tmp_path / "hub.db"),
        signing_secret=TEST_SIGNING_SECRET,
        internal_secret=TEST_INTERNAL_SECRET,
        auto_update_enabled=True,
        auto_update_check_interval_seconds=3600,
        auto_update_idle_seconds=300,
        nodes={"home": NodeConfig(name="Home", base_url="http://127.0.0.1:18765")},
    )
    node_client = _make_node_client(running)
    registry = NodeRegistryManager(cfg.nodes, http_client=node_client)
    await registry.probe_all()
    gh_client = _make_release_client(bundle, version="9.9.9")

    updater = GatewayUpdater(
        config=cfg,
        registry=registry,
        http_client=node_client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=gh_client,
        restart_callback=lambda: restarted.__setitem__("count", restarted["count"] + 1),
    )

    # Active session prevents idle timer from starting or applying
    assert await updater.tick_auto_update(now=1000.0) is False
    assert updater._idle_since is None
    blocked = await updater.apply_update(force=False)
    assert blocked.ok is False
    assert restarted["count"] == 0

    # Idle begins when sessions drop to 0
    running["count"] = 0
    assert await updater.tick_auto_update(now=1010.0) is False
    assert updater._idle_since == 1010.0

    # Before 300s idle elapsed -> no update
    assert await updater.tick_auto_update(now=1200.0) is False
    assert restarted["count"] == 0

    # Session becomes active again -> timer resets
    running["count"] = 1
    assert await updater.tick_auto_update(now=1250.0) is False
    assert updater._idle_since is None

    # Idle again for full 300s -> auto-update triggers
    running["count"] = 0
    assert await updater.tick_auto_update(now=2000.0) is False
    assert await updater.tick_auto_update(now=2301.0) is True
    assert restarted["count"] == 1
    assert "AUTO_OK" in (web_dir / "index.html").read_text(encoding="utf-8")

    await gh_client.aclose()
    await node_client.aclose()


def test_gateway_update_routes_rbac_and_config_persistence(tmp_path: Path) -> None:
    cfg_path = tmp_path / "gateway_config.json"
    db_path = tmp_path / "hub.db"
    write_restricted_json(
        cfg_path,
        {
            "db_path": str(db_path),
            "signing_secret": TEST_SIGNING_SECRET,
            "internal_secret": TEST_INTERNAL_SECRET,
            "cookie_secure": False,
            "nodes": {},
        },
    )
    cfg = load_gateway_config(cfg_path)
    db = HubDatabase(db_path)
    db.create_user(username="admin_u", password="AdminPassword!123", role="admin")
    db.create_user(
        username="mem_u",
        password="MemberPassword!123",
        role="member",
        grants=[UserPermissionGrant(node_id="home", can_write=True, can_delete=False)],
    )
    bundle = _build_bundle_bytes(version="9.9.9")
    gh_client = _make_release_client(bundle, version="9.9.9")
    app = create_gateway_app(cfg, db=db, enable_monitor=False, release_http_client=gh_client)

    with TestClient(app) as client:
        admin_tok = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123"},
        ).json()["tokens"]["access_token"]
        mem_tok = client.post(
            "/api/v2/auth/login",
            json={"username": "mem_u", "password": "MemberPassword!123"},
        ).json()["tokens"]["access_token"]

        # Member forbidden on all gateway update endpoints
        assert client.get("/api/v2/admin/gateway/update/status", headers={"Authorization": f"Bearer {mem_tok}"}).status_code == 403
        assert client.post("/api/v2/admin/gateway/update/apply", headers={"Authorization": f"Bearer {mem_tok}"}).status_code == 403
        assert client.put(
            "/api/v2/admin/gateway/update/config",
            headers={"Authorization": f"Bearer {mem_tok}"},
            json={"auto_update_enabled": True},
        ).status_code == 403

        # Admin status check sees v9.9.9 update available
        st = client.get(
            "/api/v2/admin/gateway/update/status?force=true",
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert st.status_code == 200
        assert st.json()["update_available"] is True
        assert st.json()["can_update"] is True

        # Admin enables idle auto-update and persists to gateway_config.json
        upd_cfg = client.put(
            "/api/v2/admin/gateway/update/config",
            headers={"Authorization": f"Bearer {admin_tok}"},
            json={"auto_update_enabled": True, "auto_update_idle_seconds": 600},
        )
        assert upd_cfg.status_code == 200
        assert upd_cfg.json()["auto_update_enabled"] is True
        assert upd_cfg.json()["auto_update_idle_seconds"] == 600

        saved = json.loads(cfg_path.read_text(encoding="utf-8"))
        assert saved["auto_update_enabled"] is True
        assert saved["auto_update_idle_seconds"] == 600


def test_app_latest_populates_apk_and_windows_sha256(tmp_path: Path) -> None:
    cfg_path = tmp_path / "gateway_config.json"
    db_path = tmp_path / "hub.db"
    write_restricted_json(
        cfg_path,
        {
            "db_path": str(db_path),
            "signing_secret": TEST_SIGNING_SECRET,
            "internal_secret": TEST_INTERNAL_SECRET,
            "cookie_secure": False,
            "nodes": {},
        },
    )
    cfg = load_gateway_config(cfg_path)
    db = HubDatabase(db_path)
    db.create_user(username="admin_u", password="AdminPassword!123", role="admin")
    apk_hash = "a" * 64
    win_hash = "b" * 64
    release_json = {
        "tag_name": "v2.9.16",
        "html_url": "https://github.com/TetraAcc/agy-mobile/releases/tag/v2.9.16",
        "assets": [
            {"id": 1, "name": "app-v2.9.16.apk", "size": 100, "browser_download_url": "https://example.invalid/app.apk"},
            {"id": 2, "name": "agy-remote-windows-v2.9.16.zip", "size": 200, "browser_download_url": "https://example.invalid/win.zip"},
            {"id": 3, "name": "SHA256SUMS-android.txt", "size": 80, "browser_download_url": "https://example.invalid/SHA256SUMS-android.txt"},
            {"id": 4, "name": "SHA256SUMS-windows.txt", "size": 90, "browser_download_url": "https://example.invalid/SHA256SUMS-windows.txt"},
        ],
    }

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/releases/latest"):
            return httpx.Response(200, json=release_json)
        if request.url.path.endswith("SHA256SUMS-android.txt") or request.url.path.endswith("/releases/assets/3"):
            return httpx.Response(200, text=f"{apk_hash}  app-v2.9.16.apk\n")
        if request.url.path.endswith("SHA256SUMS-windows.txt") or request.url.path.endswith("/releases/assets/4"):
            return httpx.Response(200, text=f"{win_hash}  agy-remote-windows-v2.9.16.zip\n")
        return httpx.Response(404)

    gh_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    app = create_gateway_app(cfg, db=db, enable_monitor=False, release_http_client=gh_client)
    with TestClient(app) as client:
        tok = client.post(
            "/api/v2/auth/login",
            json={"username": "admin_u", "password": "AdminPassword!123"},
        ).json()["tokens"]["access_token"]
        resp = client.get("/api/v2/app/latest?force=true", headers={"Authorization": f"Bearer {tok}"})
        assert resp.status_code == 200
        body = resp.json()
        assert body["apk_sha256"] == apk_hash
        assert body["windows_sha256"] == win_hash
