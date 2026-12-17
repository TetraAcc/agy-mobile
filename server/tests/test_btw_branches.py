from __future__ import annotations

from pathlib import Path

import pytest

from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.base import BtwBranchNotFoundError
from agy_hub.agent.providers.windows import WindowsEngineProvider
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.schemas import BtwHistoryItem


def _make_provider(tmp_path: Path) -> WindowsEngineProvider:
    cfg = AgentConfig(
        node_id="win",
        node_name="Windows",
        platform="windows",
        internal_secret="test-internal-secret-1234567890",
        brain_dir=str(tmp_path / "brain"),
        db_path=str(tmp_path / "conversation_summaries.db"),
        default_workspace=str(tmp_path / "scratch"),
        daemon_dir=str(tmp_path / "daemon"),
    )
    registry = RootRegistry([])
    return WindowsEngineProvider(cfg, registry)


@pytest.mark.asyncio
async def test_windows_btw_preserves_native_branch_and_supports_followup_stop_delete(tmp_path: Path) -> None:
    provider = _make_provider(tmp_path)
    parent_sid = "11111111-1111-4111-8111-111111111111"
    branch_sid = "22222222-2222-4222-8222-222222222222"

    rpc_calls: list[tuple[str, dict]] = []
    sent_messages: list[str] = []
    branch_steps: list[dict] = [
        {"type": "CORTEX_STEP_TYPE_USER_INPUT", "status": "CORTEX_STEP_STATUS_DONE", "userInput": {"userResponse": "parent q"}},
        {"type": "CORTEX_STEP_TYPE_PLANNER_RESPONSE", "status": "CORTEX_STEP_STATUS_DONE", "plannerResponse": {"response": "parent a"}},
    ]
    deleted_ids: list[str] = []
    cancelled_ids: list[str] = []

    async def fake_rpc_post(method: str, payload: dict, timeout: float = 5.0):
        rpc_calls.append((method, payload))
        if method == "StartCascade":
            return {"cascadeId": branch_sid}
        if method == "GetCascadeTrajectorySteps":
            return {"steps": list(branch_steps)}
        if method == "SendUserCascadeMessage":
            msg = str(payload.get("messageText") or "")
            sent_messages.append(msg)
            branch_steps.append(
                {
                    "type": "CORTEX_STEP_TYPE_USER_INPUT",
                    "status": "CORTEX_STEP_STATUS_DONE",
                    "userInput": {"userResponse": msg},
                }
            )
            branch_steps.append(
                {
                    "type": "CORTEX_STEP_TYPE_PLANNER_RESPONSE",
                    "status": "CORTEX_STEP_STATUS_DONE",
                    "plannerResponse": {
                        "response": f"reply #{len(sent_messages)}",
                        "thinking": "brief reasoning",
                    },
                }
            )
            return {}
        if method == "GetAllCascadeTrajectories":
            if branch_sid in deleted_ids:
                return {"trajectorySummaries": {}}
            return {
                "trajectorySummaries": {
                    branch_sid: {
                        "status": "CASCADE_RUN_STATUS_IDLE",
                        "stepCount": len(branch_steps),
                    }
                }
            }
        if method == "CancelCascadeInvocation":
            cancelled_ids.append(str(payload.get("cascadeId") or ""))
            return {}
        if method == "DeleteCascadeTrajectory":
            deleted_ids.append(str(payload.get("cascadeId") or ""))
            return {}
        return {}

    provider._rpc_post = fake_rpc_post  # type: ignore[method-assign]
    provider._resolve_model_or_alias = lambda m: _async_none()  # type: ignore[method-assign]

    # 1. First question creates native branch and does NOT delete it
    r1 = await provider.ask_btw(
        parent_sid,
        "这里为什么用 Connect-RPC？",
        history=[BtwHistoryItem(role="user", content="ignored old text")],
        async_mode=True,
    )
    assert r1.ok is True
    assert r1.is_native_branch is True
    assert r1.branch_id == branch_sid
    assert r1.is_running is True
    assert not deleted_ids
    assert "[本次 /btw 历史追问]" not in sent_messages[0]
    assert provider._is_hidden_side_branch(branch_sid) is True

    # 2. Follow-up on same branch reuses branch_id without StartCascade or history拼接
    r2 = await provider.ask_btw(
        parent_sid,
        "那怎么停止它？",
        branch_id=branch_sid,
        async_mode=True,
    )
    assert r2.ok is True
    assert r2.branch_id == branch_sid
    assert sum(1 for m, _ in rpc_calls if m == "StartCascade") == 1
    assert sent_messages[1] == "[SIDE QUESTION (/btw) — READ-ONLY]\n\n那怎么停止它？"

    # 3. list_btw_branches & get_btw_branch_messages exclude parent's 2 initial steps
    blist = await provider.list_btw_branches(parent_sid)
    assert blist.supports_native_branches is True
    assert len(blist.branches) == 1
    assert blist.branches[0].branch_id == branch_sid

    bmsgs = await provider.get_btw_branch_messages(parent_sid, branch_sid)
    assert bmsgs.ok is True
    assert len(bmsgs.messages) == 4
    assert bmsgs.messages[0].role == "user"
    assert bmsgs.messages[0].content == "这里为什么用 Connect-RPC？"
    assert bmsgs.messages[1].thinking == "brief reasoning"
    assert bmsgs.messages[2].content == "那怎么停止它？"

    # 4. stop_btw_branch calls CancelCascadeInvocation
    stop_res = await provider.stop_btw_branch(parent_sid, branch_sid)
    assert stop_res.ok is True
    assert cancelled_ids == [branch_sid]

    # 5. delete_btw_branch deletes trajectory and removes index
    del_res = await provider.delete_btw_branch(parent_sid, branch_sid)
    assert del_res.ok is True
    assert deleted_ids == [branch_sid]
    blist_after = await provider.list_btw_branches(parent_sid)
    assert blist_after.branches == []
    assert provider._is_hidden_side_branch(branch_sid) is False


@pytest.mark.asyncio
async def test_windows_btw_rejects_foreign_branch_and_cascades_cleanup(tmp_path: Path) -> None:
    provider = _make_provider(tmp_path)
    parent_sid = "11111111-1111-4111-8111-111111111111"
    other_sid = "33333333-3333-4333-8333-333333333333"
    foreign_main_sid = "44444444-4444-4444-8444-444444444444"

    deleted_ids: list[str] = []
    rpc_calls: list[str] = []
    seq = 0

    async def fake_rpc_post(method: str, payload: dict, timeout: float = 5.0):
        nonlocal seq
        rpc_calls.append(method)
        if method == "StartCascade":
            seq += 1
            return {"cascadeId": f"55555555-5555-4555-8555-{seq:012d}"}
        if method == "GetCascadeTrajectorySteps":
            return {"steps": []}
        if method == "SendUserCascadeMessage":
            return {}
        if method == "DeleteCascadeTrajectory":
            deleted_ids.append(str(payload.get("cascadeId") or ""))
            return {}
        return {}

    async def fake_conv_rpc(method: str, payload: dict, timeout: float = 5.0):
        return {}

    provider._rpc_post = fake_rpc_post  # type: ignore[method-assign]
    provider._conversation_rpc_post = fake_conv_rpc  # type: ignore[method-assign]
    provider._resolve_model_or_alias = lambda m: _async_none()  # type: ignore[method-assign]

    # Foreign main session cannot be hijacked or deleted via /btw endpoints
    for fn in (
        lambda: provider.ask_btw(parent_sid, "hi", branch_id=foreign_main_sid, async_mode=True),
        lambda: provider.get_btw_branch_messages(parent_sid, foreign_main_sid),
        lambda: provider.stop_btw_branch(parent_sid, foreign_main_sid),
        lambda: provider.delete_btw_branch(parent_sid, foreign_main_sid),
    ):
        with pytest.raises(BtwBranchNotFoundError):
            await fn()
    assert provider._is_hidden_side_branch(foreign_main_sid) is False
    assert foreign_main_sid not in deleted_ids

    # Create a branch under parent_sid and verify other_sid cannot access it
    res = await provider.ask_btw(parent_sid, "q1", async_mode=True)
    with pytest.raises(BtwBranchNotFoundError):
        await provider.delete_btw_branch(other_sid, res.branch_id)

    # Creating 41 branches evicts the oldest one and removes it from b2p
    for i in range(41):
        await provider.ask_btw(parent_sid, f"q-{i}", async_mode=True)
    assert len(deleted_ids) >= 1
    assert provider._is_hidden_side_branch(res.branch_id) is False

    # Archiving parent with purge_disk=True cascades cleanup to remaining branches
    await provider.archive_session(parent_sid, purge_disk=True)
    blist = await provider.list_btw_branches(parent_sid)
    assert blist.branches == []
    assert len(deleted_ids) >= 40


async def _async_none():
    return None
