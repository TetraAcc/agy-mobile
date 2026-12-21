"""Tests for rewind step ceiling preventing stale DB/transcript flushes from resurrecting reverted steps."""

from __future__ import annotations

import json
import sqlite3
from pathlib import Path

from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.base import BaseEngineProvider
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.schemas import ActionAckResponse, CreateSessionResponse, QuotaResponse


class _StubProvider(BaseEngineProvider):
    def __init__(self, tmp_path: Path) -> None:
        self._brain = tmp_path / "brain"
        self._brain.mkdir(parents=True, exist_ok=True)
        self._ws = tmp_path / "ws"
        self._ws.mkdir(parents=True, exist_ok=True)
        self._db_dir = tmp_path
        cfg = AgentConfig(
            internal_secret="a" * 32,
            roots={"scratch": str(self._ws)},
        )
        super().__init__(cfg, RootRegistry())

    @property
    def brain_dir(self) -> Path:
        return self._brain

    @property
    def db_path(self) -> Path:
        return self._db_dir / "conversation_summaries.db"

    @property
    def default_workspace(self) -> Path:
        return self._ws

    async def is_engine_alive(self) -> bool:
        return True

    async def send_message(self, session_id, content, model=None, workspace_path=None, mode=None, effort=None, execution_model=None) -> ActionAckResponse:
        self.clear_revert_ceiling(session_id)
        return ActionAckResponse(ok=True)

    async def create_session(self, content, model=None, mode="auto", workspace_path=None, effort=None, execution_model=None) -> CreateSessionResponse:
        return CreateSessionResponse(ok=True, session_id="s-new")

    async def stop_session(self, session_id) -> ActionAckResponse:
        return ActionAckResponse(ok=True)

    async def fetch_quota(self, force: bool = False) -> QuotaResponse:
        return QuotaResponse()


def test_revert_ceiling_hides_stale_steps_until_cleared_or_transcript_grows(tmp_path: Path) -> None:
    sid = "sess-revert-1"
    provider = _StubProvider(tmp_path)
    logs_dir = provider.brain_dir / sid / ".system_generated" / "logs"
    logs_dir.mkdir(parents=True, exist_ok=True)
    tpath = logs_dir / "transcript.jsonl"
    lines = [
        json.dumps({"step_index": i, "source": "USER" if i % 2 == 0 else "ASSISTANT", "msg_type": "USER_INPUT" if i % 2 == 0 else "PLANNER_RESPONSE", "status": "DONE", "content": f"msg-{i}"})
        for i in range(6)
    ]
    tpath.write_text("\n".join(lines) + "\n", encoding="utf-8")

    # Simulate stale SQLite conversation DB that still has MAX(idx) == 5
    conv_dir = tmp_path / "conversations"
    conv_dir.mkdir(parents=True, exist_ok=True)
    conv_db = conv_dir / f"{sid}.db"
    conn = sqlite3.connect(conv_db)
    conn.execute("CREATE TABLE steps (idx INTEGER PRIMARY KEY)")
    conn.executemany("INSERT INTO steps (idx) VALUES (?)", [(i,) for i in range(6)])
    conn.commit()
    conn.close()

    # Record rewind to step_index=2 -> max allowed step is 1
    provider.record_revert_ceiling(sid, 2)
    resp = provider._get_session_messages_sync(sid, before_step=None, limit=60)
    assert [m.step_index for m in resp.messages] == [0, 1]

    # When transcript grows (new turn written), ceiling clears automatically
    with open(tpath, "a", encoding="utf-8") as f:
        f.write(json.dumps({"step_index": 2, "source": "USER", "msg_type": "USER_INPUT", "status": "DONE", "content": "msg-2-new"}) + "\n")
    resp_after_growth = provider._get_session_messages_sync(sid, before_step=None, limit=60)
    assert 2 in [m.step_index for m in resp_after_growth.messages]
