"""Regression tests for v3.0 pre-release review fixes (Wave 1 & 2)."""

from __future__ import annotations

import asyncio
import hashlib
import json
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock

import httpx
import pytest
from fastapi.testclient import TestClient

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.message_queue import SessionMessageQueueManager
from agy_hub.common.sandbox import RootRegistry, read_text_file_from_path
from agy_hub.common.schemas import ActionAckResponse
from agy_hub.common.security import sign_internal_request


def _signed_headers(
    secret: str,
    method: str,
    path: str,
    *,
    username: str = "admin",
) -> dict[str, str]:
    perms = json.dumps({"can_write": True, "can_delete": True}, separators=(",", ":"), sort_keys=True)
    return sign_internal_request(secret, method, path, username, perms)


def test_p0_01_concurrent_receive_transfer_no_overwrite(tmp_path: Path) -> None:
    inbox_dir = tmp_path / "inbox"
    brain_dir = tmp_path / "brain"
    brain_dir.mkdir(parents=True, exist_ok=True)
    cfg = AgentConfig(
        node_id="n1",
        node_name="Test",
        internal_secret="s" * 32,
        brain_dir=str(brain_dir),
        transfer_inbox_dir=str(inbox_dir),
        roots={},
    )
    app = create_agent_app(cfg)

    async def _run() -> list[httpx.Response]:
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
            async def _upload(idx: int) -> httpx.Response:
                path = "/agent/files/receive-transfer"
                headers = _signed_headers(cfg.internal_secret, "POST", path)
                return await client.post(
                    f"{path}?root_id=transfer_inbox&filename=hello.txt&overwrite=false",
                    headers=headers,
                    content=f"payload-{idx}".encode("utf-8"),
                )

            return await asyncio.gather(*[_upload(i) for i in range(6)])

    responses = asyncio.run(_run())
    assert all(r.status_code == 200 for r in responses)
    names = {r.json()["name"] for r in responses}
    assert len(names) == 6
    assert "hello.txt" in names
    assert all((inbox_dir / n).exists() for n in names)
    # No leftover temp files
    assert not list(inbox_dir.glob(".tmp_transfer_*"))


def test_p0_02_and_p1_08_sandbox_read_write_integrity(tmp_path: Path) -> None:
    ws = tmp_path / "ws"
    ws.mkdir()
    reg = RootRegistry({"ws": ws})

    # 1. Non-UTF8 file is marked non-editable (lossy_encoding) and refused on write
    bad_file = ws / "latin1.txt"
    bad_file.write_bytes(b"hello \xff world\n")
    preview = reg.read_text_file("ws", "latin1.txt")
    assert preview.editable is False
    assert preview.readonly_reason == "lossy_encoding"

    with pytest.raises(Exception) as exc_info:
        reg.write_text_file("ws", "latin1.txt", "overwrite")
    assert "409" in str(getattr(exc_info.value, "status_code", ""))

    # 2. Truncated large file is bounded and marked non-editable without reading entire file
    big_file = ws / "big.log"
    big_file.write_bytes(b"line\n" * 5000)
    big_preview = read_text_file_from_path(big_file, root_id="ws", display_path="big.log", max_lines=50, max_bytes=128)
    assert big_preview.truncated is True
    assert big_preview.editable is False
    assert big_preview.readonly_reason == "truncated"
    assert big_preview.total_lines <= 50

    # 3. BOM + CRLF + SHA-256 conflict protection
    crlf_file = ws / "win.txt"
    original_bytes = b"\xef\xbb\xbfline1\r\nline2\r\n"
    crlf_file.write_bytes(original_bytes)
    read_win = reg.read_text_file("ws", "win.txt")
    assert read_win.editable is True
    assert read_win.bom is True
    assert read_win.newline == "crlf"
    assert read_win.sha256 == hashlib.sha256(original_bytes).hexdigest()

    # Save with matching sha256 preserves BOM and CRLF
    saved = reg.write_text_file(
        "ws",
        "win.txt",
        "line1\nline2-edited\n",
        expected_sha256=read_win.sha256,
        newline=read_win.newline,
        bom=read_win.bom,
    )
    assert crlf_file.read_bytes() == b"\xef\xbb\xbfline1\r\nline2-edited\r\n"
    assert saved.sha256 == hashlib.sha256(b"\xef\xbb\xbfline1\r\nline2-edited\r\n").hexdigest()

    # Stale sha256 raises 409 even if mtime is close
    with pytest.raises(Exception) as conflict_exc:
        reg.write_text_file("ws", "win.txt", "stale", expected_sha256=read_win.sha256)
    assert getattr(conflict_exc.value, "status_code", None) == 409


def test_p0_03_and_p1_02_queue_durability_and_intent_preservation(tmp_path: Path) -> None:
    brain_dir = tmp_path / "brain"
    brain_dir.mkdir()

    provider = MagicMock()
    provider.brain_dir = brain_dir
    provider.engine_type = "ide"
    provider.platform_name = "windows"
    provider.is_managed_process_running = MagicMock(return_value=False)
    provider.is_session_running = AsyncMock(return_value=False)

    send_started = asyncio.Event()
    allow_send_finish = asyncio.Event()

    async def _slow_send(sid: str, *, content: str, model=None, mode=None, effort=None, execution_model=None) -> ActionAckResponse:
        send_started.set()
        await allow_send_finish.wait()
        return ActionAckResponse(ok=True, session_id=sid)

    provider.send_message = AsyncMock(side_effect=_slow_send)

    async def _run() -> None:
        qm = SessionMessageQueueManager(provider, poll_interval=0.05, cooldown_seconds=0.0)
        item, _ = await qm.enqueue("s1", "hello", model="gpt-5", mode="plan", effort="high")
        assert item.mode == "plan"
        assert item.effort == "high"

        # Start send_item_now and persist from another session while s1 is in flight
        task = asyncio.create_task(qm.send_item_now("s1", item.id))
        await send_started.wait()
        await qm.enqueue("s2", "other")

        # s1's in-flight item MUST still be on disk until send completes!
        persisted = json.loads((brain_dir / ".agy_hub_message_queues.json").read_text(encoding="utf-8"))
        assert len(persisted["s1"]["items"]) == 1
        assert persisted["s1"]["items"][0]["mode"] == "plan"
        assert persisted["s1"]["items"][0]["effort"] == "high"

        allow_send_finish.set()
        ack = await task
        assert ack.ok is True
        provider.send_message.assert_awaited_once_with(
            "s1", content="hello", model="gpt-5", mode="plan", effort="high", execution_model=None
        )

    asyncio.run(_run())


def test_p1_01_gateway_proxy_stream_upload_no_typeerror() -> None:
    """Ensure httpx.AsyncClient.build_request accepts timeout and send(..., stream=True) works."""
    captured: dict[str, object] = {}

    async def _handler(request: httpx.Request) -> httpx.Response:
        captured["body"] = request.read()
        return httpx.Response(200, json={"ok": True})

    async def _run() -> None:
        transport = httpx.MockTransport(_handler)
        async with httpx.AsyncClient(transport=transport) as client:
            req_timeout = httpx.Timeout(connect=10.0, read=600.0, write=600.0, pool=15.0)
            req = client.build_request(
                method="POST",
                url="http://agent.local/agent/files/receive-transfer",
                content=b"stream-bytes",
                timeout=req_timeout,
            )
            resp = await client.send(req, stream=True)
            assert resp.status_code == 200
            await resp.aclose()

    asyncio.run(_run())
    assert captured["body"] == b"stream-bytes"


def test_p1_21_server_init_bootstraps_matching_configs(tmp_path: Path) -> None:
    import server as server_cli

    gw_cfg_path = tmp_path / "gateway_config.json"
    ag_cfg_path = tmp_path / "agent_config.json"
    rc = server_cli.main([
        "init",
        "--gateway-config",
        str(gw_cfg_path),
        "--agent-config",
        str(ag_cfg_path),
    ])
    assert rc == 0
    assert gw_cfg_path.exists()
    assert ag_cfg_path.exists()
    gw_data = json.loads(gw_cfg_path.read_text(encoding="utf-8"))
    ag_data = json.loads(ag_cfg_path.read_text(encoding="utf-8"))
    assert gw_data["internal_secret"] == ag_data["internal_secret"]
    assert len(gw_data["signing_secret"]) >= 32
    assert len(gw_data["internal_secret"]) >= 32


def test_plan_waiting_elicitation_and_notify_user_detected_as_approval() -> None:
    from agy_hub.agent.approvals import build_user_interaction_payload, extract_pending_approvals
    from agy_hub.common.schemas import ApprovalDecisionRequest

    steps = [
        {
            "type": "CORTEX_STEP_TYPE_NOTIFY_USER",
            "status": "CORTEX_STEP_STATUS_WAITING",
            "requestedInteraction": {
                "notifyUser": {"message": "Confirm plan"},
            },
        }
    ]
    items = extract_pending_approvals(steps, session_id="s1", trajectory_id="t1")
    assert len(items) == 1
    assert items[0].approval_id == "t1:0:notifyUser"
    payload = build_user_interaction_payload(
        steps[0],
        trajectory_id="t1",
        step_index=0,
        decision=ApprovalDecisionRequest(
            step_index=0,
            trajectory_id="t1",
            interaction_field="notifyUser",
            decision="allow",
        ),
    )
    assert payload["notifyUser"] == {"confirm": True}


def test_n01_cancelled_persist_does_not_overwrite_newer_queue(tmp_path: Path) -> None:
    brain_dir = tmp_path / "brain"
    brain_dir.mkdir()
    provider = MagicMock()
    provider.brain_dir = brain_dir

    async def _run() -> None:
        qm = SessionMessageQueueManager(provider, poll_interval=0.05, cooldown_seconds=0.0)
        qm._queues["s1"] = MagicMock(paused=False, last_error="", items=[])
        qm._queues.clear()

        await qm.enqueue("s1", "first")
        orig_write = qm._write_snapshot_sync
        entered_a = asyncio.Event()
        release_a = asyncio.Event()

        def _slow_write(serializable: dict, seq: int | None = None) -> None:
            if seq == 2:
                entered_a.set()
                import time
                deadline = time.monotonic() + 2.0
                while not release_a.is_set() and time.monotonic() < deadline:
                    time.sleep(0.01)
            orig_write(serializable, seq=seq)

        # Simulate enqueue A (seq=2) cancelled while thread writes, then enqueue B (seq=3) succeeds, then A finishes
        qm._write_snapshot_sync = _slow_write  # type: ignore[method-assign]
        t_a = asyncio.create_task(qm.enqueue("s1", "A"))
        await asyncio.sleep(0.02)
        t_a.cancel()
        try:
            await t_a
        except asyncio.CancelledError:
            pass

        release_a.set()
        await qm.enqueue("s1", "B")
        qm2 = SessionMessageQueueManager(provider, poll_interval=0.05, cooldown_seconds=0.0)
        contents = [i.content for i in qm2.get_queue("s1").items]
        assert "B" in contents

    asyncio.run(_run())


def test_n02_plan_session_never_falls_back_to_unconstrained_create(tmp_path: Path) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.windows import WindowsEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    cfg = AgentConfig(node_id="win", platform="windows", internal_secret="s" * 32)
    provider = WindowsEngineProvider(cfg, RootRegistry())
    called_conv_rpc = False

    async def _fake_rpc(method: str, payload: dict, timeout: float = 8.0) -> dict:
        if method == "StartCascade":
            return {"cascadeId": "11111111-1111-4111-8111-111111111111"}
        raise AssertionError(f"Unexpected RPC {method}")

    async def _fake_send(*args, **kwargs):
        return ActionAckResponse(ok=False, session_id="11111111-1111-4111-8111-111111111111", message="rejected")

    async def _fake_conv_rpc(*args, **kwargs):
        nonlocal called_conv_rpc
        called_conv_rpc = True
        return {"conversationId": "22222222-2222-4222-8222-222222222222"}

    provider._rpc_post = _fake_rpc  # type: ignore[method-assign]
    provider.send_message = _fake_send  # type: ignore[method-assign]
    provider._conversation_rpc_post = _fake_conv_rpc  # type: ignore[method-assign]

    res = asyncio.run(provider.create_session("plan something", mode="plan"))
    assert res.ok is False
    assert called_conv_rpc is False


def test_n06_server_init_preserves_pairing_when_agent_recreated(tmp_path: Path) -> None:
    import server as server_cli

    gw_cfg = tmp_path / "gateway_config.json"
    ag_cfg = tmp_path / "agent_config.json"
    assert server_cli.main(["init", "--gateway-config", str(gw_cfg), "--agent-config", str(ag_cfg)]) == 0
    ag_cfg.unlink()
    assert server_cli.main(["init", "--gateway-config", str(gw_cfg), "--agent-config", str(ag_cfg)]) == 0
    gw_data = json.loads(gw_cfg.read_text(encoding="utf-8"))
    ag_data = json.loads(ag_cfg.read_text(encoding="utf-8"))
    assert gw_data["internal_secret"] == ag_data["internal_secret"]
    assert gw_data["host"] == "127.0.0.1"


def test_p0_02_concurrent_same_sha256_writes_serialized(tmp_path: Path) -> None:
    from concurrent.futures import ThreadPoolExecutor

    ws = tmp_path / "ws"
    ws.mkdir()
    target = ws / "doc.txt"
    target.write_text("v0\n", encoding="utf-8")
    reg = RootRegistry()
    reg.register_root("ws", ws, readonly=False)
    sha0 = reg.read_text_file("ws", "doc.txt").sha256

    def _try_write(body: str) -> bool:
        try:
            reg.write_text_file("ws", "doc.txt", body, expected_sha256=sha0)
            return True
        except Exception as exc:
            assert getattr(exc, "status_code", None) == 409
            return False

    with ThreadPoolExecutor(max_workers=2) as pool:
        r1 = pool.submit(_try_write, "v1\n")
        r2 = pool.submit(_try_write, "v2\n")
        results = [r1.result(), r2.result()]
    assert results.count(True) == 1
    assert results.count(False) == 1
