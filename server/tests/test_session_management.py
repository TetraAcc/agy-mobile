"""Tests for session rename, archive/restore RPC sync, and permanent delete."""

from __future__ import annotations

import json
import sqlite3
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.windows import WindowsEngineProvider
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.schemas import UserPermissionGrant
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.db import HubDatabase
from tests.conftest import FakeEngineProvider


def _seed_session_db(tmp_path: Path, sid: str, title: str = "旧标题") -> tuple[Path, Path, Path]:
    brain_dir = tmp_path / "brain"
    scratch_dir = tmp_path / "scratch"
    brain_dir.mkdir(parents=True, exist_ok=True)
    scratch_dir.mkdir(parents=True, exist_ok=True)
    (brain_dir / sid).mkdir(parents=True, exist_ok=True)

    db_path = tmp_path / "conversation_summaries.db"
    conn = sqlite3.connect(db_path)
    conn.execute(
        "CREATE TABLE conversation_summaries ("
        "conversation_id TEXT PRIMARY KEY, title TEXT, preview TEXT, workspace_uris TEXT, last_modified_time TEXT)"
    )
    conn.execute(
        "INSERT INTO conversation_summaries VALUES (?, ?, ?, ?, ?)",
        (sid, title, "preview", json.dumps([scratch_dir.resolve().as_uri()]), "2026-11-28T10:00:00Z"),
    )
    conn.commit()
    conn.close()
    return brain_dir, scratch_dir, db_path


def test_base_provider_rename_pbtxt_and_permanent_delete(tmp_path: Path) -> None:
    sid = "11111111-1111-4111-8111-111111111101"
    brain_dir, scratch_dir, db_path = _seed_session_db(tmp_path, sid, title="原始标题")
    convo_db = tmp_path / "conversations" / f"{sid}.db"
    convo_db.parent.mkdir(parents=True, exist_ok=True)
    convo_db.write_text("dummy", encoding="utf-8")

    cfg = AgentConfig(platform="windows", internal_secret="s" * 32, data_dir=tmp_path / "agent")
    reg = RootRegistry({"brain": brain_dir, "scratch": scratch_dir})
    provider = FakeEngineProvider(cfg, reg, brain_dir, db_path, scratch_dir)

    # Rename writes annotations/<sid>.pbtxt with escaped quotes and overrides SQLite title in tree
    import asyncio

    res = asyncio.run(provider.rename_session(sid, '  新标题 "Alpha"  '))
    assert res.ok is True
    assert res.title == '新标题 "Alpha"'

    ann_file = provider.annotations_dir / f"{sid}.pbtxt"
    assert ann_file.exists()
    assert 'title:"新标题 \\"Alpha\\""' in ann_file.read_text(encoding="utf-8")

    tree = asyncio.run(provider.get_session_tree())
    all_items = [*tree.general_sessions, *[s for items in tree.projects.values() for s in items]]
    assert len(all_items) == 1
    assert all_items[0].title == '新标题 "Alpha"'

    # Permanent delete removes brain dir, annotation pbtxt, and conversation db
    del_res = asyncio.run(provider.archive_session(sid, purge_disk=True))
    assert del_res.ok is True
    assert del_res.archived is False
    assert not (brain_dir / sid).exists()
    assert not ann_file.exists()
    assert not convo_db.exists()


@pytest.mark.asyncio
async def test_windows_provider_conversation_rpc_rename_and_delete(tmp_path: Path) -> None:
    sid = "22222222-2222-4222-8222-222222222202"
    brain_dir, scratch_dir, db_path = _seed_session_db(tmp_path, sid)
    daemon_dir = tmp_path / "daemon"
    daemon_dir.mkdir(parents=True, exist_ok=True)

    calls: list[tuple[str, dict[str, Any]]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        method = request.url.path.rsplit("/", 1)[-1]
        body = json.loads(request.content.decode("utf-8"))
        calls.append((method, body))
        return httpx.Response(200, json={"id": sid})

    cfg = AgentConfig(
        platform="windows",
        internal_secret="s" * 32,
        brain_dir=str(brain_dir),
        db_path=str(db_path),
        daemon_dir=str(daemon_dir),
        default_workspace=str(scratch_dir),
    )
    reg = RootRegistry({"brain": brain_dir, "scratch": scratch_dir})
    mock_http = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    provider = WindowsEngineProvider(cfg, reg, http_client=mock_http)
    provider._discover_hub_sync = lambda: {"port": 19998, "csrf_token": "tok-1", "pid": 1}  # type: ignore[method-assign]

    r_res = await provider.rename_session(sid, "周四微处理器（整理版）")
    assert r_res.ok is True
    assert r_res.title == "周四微处理器（整理版）"
    assert calls[-1] == (
        "UpdateConversation",
        {"conversationId": sid, "annotations": {"title": "周四微处理器（整理版）"}},
    )

    a_res = await provider.archive_session(sid, purge_disk=False)
    assert a_res.archived is True
    assert calls[-1] == (
        "UpdateConversation",
        {"conversationId": sid, "annotations": {"archived": True}},
    )

    u_res = await provider.restore_session(sid)
    assert u_res.archived is False
    assert calls[-1] == (
        "UpdateConversation",
        {"conversationId": sid, "annotations": {"archived": False}},
    )

    d_res = await provider.archive_session(sid, purge_disk=True)
    assert d_res.archived is False
    assert calls[-1] == ("DeleteConversation", {"conversationId": sid})
    assert not (brain_dir / sid).exists()

    await mock_http.aclose()


def test_gateway_rename_and_permanent_delete_rbac(tmp_path: Path) -> None:
    sid = "33333333-3333-4333-8333-333333333303"
    brain_dir, scratch_dir, db_path = _seed_session_db(tmp_path, sid, title="原始任务")

    secret = "internal-secret-session-mgmt-test-123"
    agent_cfg = AgentConfig(platform="windows", internal_secret=secret, data_dir=tmp_path / "agent")
    reg = RootRegistry({"brain": brain_dir, "scratch": scratch_dir})
    provider = FakeEngineProvider(agent_cfg, reg, brain_dir, db_path, scratch_dir)
    agent_app = create_agent_app(agent_cfg, provider=provider, registry=reg)
    http_client = httpx.AsyncClient(transport=httpx.ASGITransport(app=agent_app), base_url="http://agent.local")

    db = HubDatabase(tmp_path / "hub.db")
    db.create_user(
        username="viewer",
        password="viewer-password-123",
        display_name="Viewer",
        role="member",
        default_node="win",
        grants=[UserPermissionGrant(node_id="win", can_write=False, can_delete=False)],
    )
    db.create_user(
        username="writer",
        password="writer-password-123",
        display_name="Writer",
        role="member",
        default_node="win",
        grants=[UserPermissionGrant(node_id="win", can_write=True, can_delete=True)],
    )
    gw_cfg = GatewayConfig(
        signing_secret="jwt-secret-key-for-testing-only-32bytes",
        internal_secret=secret,
        nodes={"win": NodeConfig(name="Windows PC", base_url="http://agent.local", is_local=False)},
    )
    gw_app = create_gateway_app(gw_cfg, db=db, http_client=http_client, enable_monitor=True)

    with TestClient(gw_app) as client:
        v_tok = client.post(
            "/api/v2/auth/login",
            json={"username": "viewer", "password": "viewer-password-123"},
        ).json()["tokens"]["access_token"]
        w_tok = client.post(
            "/api/v2/auth/login",
            json={"username": "writer", "password": "writer-password-123"},
        ).json()["tokens"]["access_token"]
        v_hdr = {"Authorization": f"Bearer {v_tok}"}
        w_hdr = {"Authorization": f"Bearer {w_tok}"}

        assert client.post(f"/api/v2/nodes/win/sessions/{sid}/rename", headers=v_hdr, json={"title": "越权改名"}).status_code == 403
        assert client.delete(f"/api/v2/nodes/win/sessions/{sid}?purge_disk=true", headers=v_hdr).status_code == 403

        # Blank title rejected
        assert client.post(f"/api/v2/nodes/win/sessions/{sid}/rename", headers=w_hdr, json={"title": "   "}).status_code == 400

        # Valid rename
        ren = client.post(f"/api/v2/nodes/win/sessions/{sid}/rename", headers=w_hdr, json={"title": "重构后标题"})
        assert ren.status_code == 200
        assert ren.json()["title"] == "重构后标题"

        # Permanent delete
        rem = client.delete(f"/api/v2/nodes/win/sessions/{sid}?purge_disk=true", headers=w_hdr)
        assert rem.status_code == 200
        assert rem.json()["archived"] is False
        assert not (brain_dir / sid).exists()
