"""Tests for transcript parsing, tag cleaning, tool_calls normalization, and workspace URI parsing."""

from __future__ import annotations

import json
import sqlite3
from pathlib import Path

from agy_hub.common.transcript import (
    clean_display_content,
    parse_project_name_and_path,
    parse_transcript_line,
    read_conversation_db_error_steps,
    read_conversation_db_latest_user_models,
)


def test_clean_display_content_extracts_user_request_and_filters_noise() -> None:
    raw = """
<USER_REQUEST>
实现快速排序
</USER_REQUEST>
<ADDITIONAL_METADATA>Time: 2026-11-23</ADDITIONAL_METADATA>
<SYSTEM_MESSAGE>Internal prompt</SYSTEM_MESSAGE>
"""
    assert clean_display_content(raw) == "实现快速排序"

    noise = "Created At: 2026-11-23T01:00:00Z\nCommand output:\nok"
    assert clean_display_content(noise) == ""


def test_parse_transcript_line_normalizes_tool_calls_to_args() -> None:
    ignored = json.dumps({"type": "SYSTEM_MESSAGE", "content": "hidden"})
    assert parse_transcript_line(ignored) is None

    step_json = json.dumps(
        {
            "step_index": 5,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "content": "完成修改",
            "thinking": "分析中",
            "model": "gemini-4-neon-high",
            "created_at": "2026-11-23T01:00:00Z",
            "tool_calls": [
                {"function": {"name": "edit_file", "arguments": '{"Path": "a.py"}'}},
                {"function": {"name": "run_command", "arguments": {"toolSummary": "Run tests"}}},
            ],
        }
    )
    parsed = parse_transcript_line(step_json)
    assert parsed is not None
    assert parsed.step_index == 5
    assert parsed.model == "gemini-4-neon-high"
    assert parsed.tool_calls[0].name == "edit_file"
    assert parsed.tool_calls[0].args == {"Path": "a.py"}
    assert parsed.tool_calls[1].args == {"toolSummary": "Run tests"}


def test_parse_transcript_line_extracts_external_user_media_and_metadata_fallback() -> None:
    line_with_media = json.dumps(
        {
            "step_index": 12,
            "source": "USER_EXPLICIT",
            "type": "USER_INPUT",
            "status": "DONE",
            "content": (
                "<USER_REQUEST>\n看这张图\n</USER_REQUEST>\n"
                "<ADDITIONAL_METADATA>\n"
                "The user has uploaded 2 image(s):\n"
                "- C:/Users/dev/.gemini/antigravity/brain/s1/.user_uploaded/a.jpg\n"
                "- C:/Users/dev/.gemini/antigravity/brain/s1/.user_uploaded/b.png\n"
                "</ADDITIONAL_METADATA>"
            ),
            "media": [
                {
                    "mime_type": "image/png",
                    "uri": "file:///C:/Users/dev/.gemini/antigravity/brain/s1/.user_uploaded/a.jpg",
                }
            ],
        }
    )
    parsed = parse_transcript_line(line_with_media)
    assert parsed is not None
    assert parsed.content == "看这张图"
    # a.jpg deduplicated across media[] and ADDITIONAL_METADATA; b.png recovered from fallback
    assert [m.filename for m in parsed.media] == ["a.jpg", "b.png"]
    assert parsed.media[0].uri == "C:/Users/dev/.gemini/antigravity/brain/s1/.user_uploaded/a.jpg"
    assert parsed.media[1].mime_type == "image/png"


def test_parse_project_name_and_path_handles_drive_roots_and_posix() -> None:
    name_z, path_z = parse_project_name_and_path(json.dumps(["file:///Z:/"]))
    assert name_z == "Z:"
    assert path_z == "Z:\\"

    name_win, path_win = parse_project_name_and_path(json.dumps(["file:///C:/Users/dev/my_app"]))
    assert name_win == "my_app"
    assert path_win == r"C:\Users\dev\my_app"

    name_posix, path_posix = parse_project_name_and_path(json.dumps(["file:///home/deck/scripts"]))
    assert name_posix == "scripts"
    assert path_posix == "/home/deck/scripts"


def _encode_varint(val: int) -> bytes:
    out = bytearray()
    while True:
        b = val & 0x7F
        val >>= 7
        if val:
            out.append(b | 0x80)
        else:
            out.append(b)
            break
    return bytes(out)


def _pb_field_varint(field_num: int, val: int) -> bytes:
    return _encode_varint((field_num << 3) | 0) + _encode_varint(val)


def _pb_field_bytes(field_num: int, data: bytes) -> bytes:
    return _encode_varint((field_num << 3) | 2) + _encode_varint(len(data)) + data


def test_parse_transcript_line_extracts_error_message_field() -> None:
    raw_line = json.dumps(
        {
            "step_index": 172,
            "source": "SYSTEM",
            "type": "ERROR_MESSAGE",
            "status": "DONE",
            "error": "API error (attempt 1): UNAVAILABLE (code 503): No capacity available",
            "created_at": "2026-11-24T14:35:51Z",
        },
        ensure_ascii=False,
    )
    parsed = parse_transcript_line(raw_line)
    assert parsed is not None
    assert parsed.step_index == 172
    assert parsed.msg_type == "ERROR_MESSAGE"
    assert parsed.status == "ERROR"
    assert "UNAVAILABLE (code 503)" in parsed.content


def test_read_conversation_db_error_steps_parses_quota_429_protobuf(tmp_path: Path) -> None:
    user_msg = "Third-party quota reached. Please switch to Gemini models or upgrade your subscription to increase your limits. Resets in 50m3s."
    detail_msg = f"RESOURCE_EXHAUSTED (code 429): {user_msg}"
    err_info = json.dumps(
        {
            "@type": "type.googleapis.com/google.rpc.ErrorInfo",
            "reason": "QUOTA_EXHAUSTED",
            "metadata": {"model": "claude-sonnet-5-5-medium", "quotaResetDelay": "50m3.9s"},
        }
    )

    msg_5_1 = _pb_field_varint(1, 1795573489)
    msg_5 = _pb_field_bytes(1, msg_5_1)
    msg_24_3 = (
        _pb_field_bytes(1, user_msg.encode("utf-8"))
        + _pb_field_bytes(2, detail_msg.encode("utf-8"))
        + _pb_field_bytes(10, err_info.encode("utf-8"))
    )
    msg_24 = _pb_field_bytes(3, msg_24_3)
    payload = _pb_field_varint(1, 17) + _pb_field_bytes(5, msg_5) + _pb_field_bytes(24, msg_24)

    db_path = tmp_path / "conv.db"
    conn = sqlite3.connect(db_path)
    conn.execute("CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, step_payload BLOB)")
    conn.execute("INSERT INTO steps (idx, step_type, step_payload) VALUES (67, 132, ?)", (b"",))
    conn.execute("INSERT INTO steps (idx, step_type, step_payload) VALUES (68, 17, ?)", (payload,))
    conn.commit()
    conn.close()

    steps = read_conversation_db_error_steps(db_path)
    assert len(steps) == 1
    step = steps[0]
    assert step.step_index == 68
    assert step.msg_type == "ERROR_MESSAGE"
    assert step.status == "ERROR"
    assert "RESOURCE_EXHAUSTED (code 429)" in step.content
    assert "Resets in 50m3s." in step.content
    assert "claude-sonnet-5-5-medium" in step.content
    assert step.timestamp.endswith("Z") and "T" in step.timestamp

    # Verify min_step_index filter
    assert read_conversation_db_error_steps(db_path, min_step_index=68) == []


def test_read_conversation_db_latest_user_models_detects_orchestrator_dual_model(tmp_path: Path) -> None:
    # Build USER_INPUT (step_type=14) protobuf payload with r.19.13.1.1=1532 and r.19.13.1.60.1=1525
    inner_1 = _pb_field_varint(1, 1532) + _pb_field_bytes(60, _pb_field_varint(1, 1525))
    payload_orch = _pb_field_bytes(19, _pb_field_bytes(13, _pb_field_bytes(1, inner_1)))

    db_path = tmp_path / "orch.db"
    conn = sqlite3.connect(db_path)
    conn.execute("CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, step_payload BLOB)")
    conn.execute("INSERT INTO steps (idx, step_type, step_payload) VALUES (10, 14, ?)", (payload_orch,))
    conn.commit()
    conn.close()

    plan_enum, exec_enum = read_conversation_db_latest_user_models(db_path)
    assert plan_enum == 1532
    assert exec_enum == 1525


def test_parse_transcript_line_decodes_json_string_ask_question_args() -> None:
    from agy_hub.common.transcript import parse_transcript_line

    questions_payload = [
        {
            "question": "先确认最顶层的第 1 个分叉点？",
            "options": ["(Recommended) 方案 A", "方案 B"],
            "is_multi_select": False,
        }
    ]
    line = json.dumps(
        {
            "step_index": 9,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "status": "DONE",
            "content": "请确认：",
            "tool_calls": [
                {
                    "name": "ask_question",
                    "args": {"questions": json.dumps(questions_payload, ensure_ascii=False)},
                }
            ],
        },
        ensure_ascii=False,
    )
    step = parse_transcript_line(line)
    assert step is not None
    assert len(step.tool_calls) == 1
    assert step.tool_calls[0].name == "ask_question"
    assert isinstance(step.tool_calls[0].args["questions"], list)
    assert step.tool_calls[0].args["questions"][0]["question"] == "先确认最顶层的第 1 个分叉点？"


def test_read_conversation_db_max_step_index(tmp_path: Path) -> None:
    from agy_hub.common.transcript import read_conversation_db_max_step_index

    missing = tmp_path / "missing.db"
    assert read_conversation_db_max_step_index(missing) is None

    db_path = tmp_path / "conv.db"
    conn = sqlite3.connect(db_path)
    conn.execute("CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, step_payload BLOB)")
    conn.commit()
    conn.close()
    assert read_conversation_db_max_step_index(db_path) == -1

    conn = sqlite3.connect(db_path)
    conn.execute("INSERT INTO steps (idx, step_type, step_payload) VALUES (0, 14, X''), (194, 15, X'')")
    conn.commit()
    conn.close()
    assert read_conversation_db_max_step_index(db_path) == 194


def test_get_session_messages_truncates_rewound_ghost_steps_and_dedups(tmp_path: Path) -> None:
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.providers.base import BaseEngineProvider
    from agy_hub.common.sandbox import RootRegistry

    class _DummyProvider(BaseEngineProvider):
        engine_type = "ide"

        @property
        def brain_dir(self) -> Path:
            return Path(self.config.brain_dir)

        @property
        def db_path(self) -> Path:
            return Path(self.config.db_path)

        @property
        def default_workspace(self) -> Path:
            return self.brain_dir

        def _is_engine_alive_sync(self) -> bool:
            return True

        def _is_session_running_sync(self, session_id: str) -> bool:
            return False

        async def is_engine_alive(self) -> bool:
            return True

        async def fetch_quota(self):
            raise NotImplementedError

        async def stop_session(self, session_id: str):
            raise NotImplementedError

        async def send_message(self, *args, **kwargs):
            raise NotImplementedError

        async def create_session(self, *args, **kwargs):
            raise NotImplementedError

    sid = "a03d552c-6573-4b42-aa9a-b3fb290f5a5f"
    antigravity_dir = tmp_path / ".gemini" / "antigravity"
    logs_dir = antigravity_dir / "brain" / sid / ".system_generated" / "logs"
    logs_dir.mkdir(parents=True)
    conv_dir = antigravity_dir / "conversations"
    conv_dir.mkdir(parents=True)

    # Simulate append-only transcript containing:
    # - step 1 (old), step 1 (rewritten after rewind), step 2 (valid), step 3 & 4 (rewound ghost steps)
    lines = [
        {"step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "hi"},
        {"step_index": 1, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "old answer"},
        {"step_index": 1, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "new answer"},
        {"step_index": 2, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "keep me"},
        {"step_index": 3, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "ghost user"},
        {"step_index": 4, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "ghost reply"},
    ]
    (logs_dir / "transcript.jsonl").write_text(
        "\n".join(json.dumps(x) for x in lines) + "\n",
        encoding="utf-8",
    )

    # Authoritative conversation DB only has steps 0..2
    conv_db = conv_dir / f"{sid}.db"
    conn = sqlite3.connect(conv_db)
    conn.execute("CREATE TABLE steps (idx INTEGER PRIMARY KEY, step_type INTEGER, step_payload BLOB)")
    conn.executemany(
        "INSERT INTO steps (idx, step_type, step_payload) VALUES (?, 14, X'')",
        [(0,), (1,), (2,)],
    )
    conn.commit()
    conn.close()

    cfg = AgentConfig(
        node_id="test",
        internal_secret="test-secret-0123456789abcdef0123456789",
        db_path=str(antigravity_dir / "state.vscdb"),
        brain_dir=str(antigravity_dir / "brain"),
    )
    provider = _DummyProvider(cfg, RootRegistry([]))
    resp = provider._get_session_messages_sync(sid, limit=60)
    assert [m.step_index for m in resp.messages] == [0, 1, 2]
    assert resp.messages[1].content == "new answer"


def test_extract_session_changes_respects_max_step_index(tmp_path: Path) -> None:
    from agy_hub.common.session_diff import extract_session_changes

    sid = "b03d552c-6573-4b42-aa9a-b3fb290f5a5f"
    brain_dir = tmp_path / "brain"
    logs_dir = brain_dir / sid / ".system_generated" / "logs"
    logs_dir.mkdir(parents=True)
    target_file = str(tmp_path / "demo.py")
    ghost_file = str(tmp_path / "ghost.py")
    lines = [
        {"step_index": 1, "source": "USER_EXPLICIT", "type": "USER_INPUT", "content": "edit 1"},
        {
            "step_index": 2,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "tool_calls": [{"name": "write_file", "args": {"Path": target_file, "Content": "print(1)\n"}}],
        },
        {"step_index": 3, "source": "USER_EXPLICIT", "type": "USER_INPUT", "content": "ghost edit"},
        {
            "step_index": 4,
            "source": "MODEL",
            "type": "PLANNER_RESPONSE",
            "tool_calls": [{"name": "write_file", "args": {"Path": ghost_file, "Content": "print(2)\n"}}],
        },
    ]
    (logs_dir / "transcript_full.jsonl").write_text(
        "\n".join(json.dumps(x) for x in lines) + "\n",
        encoding="utf-8",
    )

    res = extract_session_changes(brain_dir, sid, max_step_index=2)
    assert len(res.files) == 1
    assert res.files[0].file_name == "demo.py"
