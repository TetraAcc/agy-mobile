from __future__ import annotations

import json
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.deck import DeckEngineProvider
from agy_hub.common.sandbox import RootRegistry


def _make_provider(tmp: Path) -> DeckEngineProvider:
    db_path = tmp / "state.vscdb"
    brain_dir = tmp / "brain"
    brain_dir.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(db_path)
    conn.execute("CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value TEXT)")
    conn.commit()
    conn.close()
    cfg = AgentConfig(
        node_id="test_node",
        node_name="Test",
        internal_secret="test-internal-secret-0123456789",
        db_path=str(db_path),
        brain_dir=str(brain_dir),
    )
    return DeckEngineProvider(cfg, RootRegistry())


def _write_transcript(provider: DeckEngineProvider, sid: str, entries: list[dict]) -> None:
    logs_dir = provider.brain_dir / sid / ".system_generated" / "logs"
    logs_dir.mkdir(parents=True, exist_ok=True)
    tpath = logs_dir / "transcript.jsonl"
    with open(tpath, "w", encoding="utf-8") as f:
        for item in entries:
            f.write(json.dumps(item, ensure_ascii=False) + "\n")


class TestSessionSearchAndIncludeStep(unittest.TestCase):
    def test_cross_session_and_single_session_search(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            provider = _make_provider(Path(td))
            _write_transcript(
                provider,
                "sess-alpha",
                [
                    {
                        "step_index": 0,
                        "source": "USER_EXPLICIT",
                        "msg_type": "USER_INPUT",
                        "status": "DONE",
                        "content": "<USER_REQUEST>\n请排查山形大学 WebClass 定时同步\n</USER_REQUEST>",
                        "timestamp": "2026-12-07T10:00:00Z",
                    },
                    {
                        "step_index": 1,
                        "source": "AGENT",
                        "msg_type": "PLANNER_RESPONSE",
                        "status": "DONE",
                        "content": "已定位到 ntfy 播报脚本异常。",
                        "timestamp": "2026-12-07T10:01:00Z",
                    },
                ],
            )
            _write_transcript(
                provider,
                "sess-archived",
                [
                    {
                        "step_index": 0,
                        "source": "USER_EXPLICIT",
                        "msg_type": "USER_INPUT",
                        "status": "DONE",
                        "content": "旧会话里的山形大学密码备忘",
                        "timestamp": "2026-12-06T09:00:00Z",
                    },
                ],
            )

            with (
                patch.object(provider, "_query_raw_conversation_rows_sync", return_value=None),
                patch.object(provider, "_compute_effective_archived_ids", return_value={"sess-archived"}),
            ):
                res_no_arch = provider._search_sessions_sync("山形大学", include_archived=False)
                self.assertEqual([h.session_id for h in res_no_arch.hits], ["sess-alpha"])
                self.assertEqual(res_no_arch.hits[0].step_index, 0)
                self.assertIn("WebClass", res_no_arch.hits[0].snippet)

                res_with_arch = provider._search_sessions_sync("山形大学", include_archived=True)
                self.assertEqual({h.session_id for h in res_with_arch.hits}, {"sess-alpha", "sess-archived"})

                res_single = provider._search_sessions_sync("ntfy", session_id="sess-alpha")
                self.assertEqual(len(res_single.hits), 1)
                self.assertEqual(res_single.hits[0].step_index, 1)

    def test_include_step_expands_history_window(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            provider = _make_provider(Path(td))
            entries = [
                {
                    "step_index": i,
                    "source": "USER_EXPLICIT" if i % 2 == 0 else "AGENT",
                    "msg_type": "USER_INPUT" if i % 2 == 0 else "PLANNER_RESPONSE",
                    "status": "DONE",
                    "content": f"message step {i}",
                }
                for i in range(90)
            ]
            _write_transcript(provider, "sess-long", entries)

            default_page = provider._get_session_messages_sync("sess-long", limit=30)
            self.assertEqual(default_page.messages[0].step_index, 60)
            self.assertTrue(default_page.has_more)

            targeted_page = provider._get_session_messages_sync("sess-long", limit=30, include_step=15)
            steps = [m.step_index for m in targeted_page.messages]
            self.assertIn(15, steps)
            self.assertEqual(steps[0], 5)
            self.assertEqual(steps[-1], 89)
            self.assertTrue(targeted_page.has_more)
            self.assertEqual(targeted_page.next_before_step, 5)
