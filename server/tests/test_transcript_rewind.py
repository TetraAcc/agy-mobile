"""Regression tests for append-only transcript.jsonl rewind branch purging."""

from __future__ import annotations

import json
from pathlib import Path

from agy_hub.agent.watcher import _read_steps_since_with_offset
from agy_hub.common.session_diff import extract_session_changes
from agy_hub.common.transcript import read_active_transcript_steps


def _write_lines(path: Path, records: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in records),
        encoding="utf-8",
    )


def test_read_active_transcript_steps_purges_rewound_branch_even_when_replaced_by_ignored_step(
    tmp_path: Path,
) -> None:
    tpath = tmp_path / "transcript.jsonl"
    _write_lines(
        tpath,
        [
            {"step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "初始问题"},
            {"step_index": 1, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "初始回复"},
            # Old branch (will be rewound)
            {"step_index": 2, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "被撤回的提问A"},
            {"step_index": 3, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "被撤回的回复A"},
            {"step_index": 4, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "被撤回的提问B"},
            {"step_index": 5, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "被撤回的回复B"},
            # Rewind back to step 2 -> new branch places GENERIC at step 4!
            {"step_index": 2, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "新提问C"},
            {"step_index": 3, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "", "tool_calls": [{"name": "read_file", "args": {"Path": "a.py"}}]},
            {"step_index": 4, "source": "MODEL", "type": "GENERIC", "status": "DONE", "content": "tool output"},
            {"step_index": 5, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "新回复C"},
        ],
    )

    _, steps = read_active_transcript_steps(tpath)
    by_idx = {s.step_index: s for s in steps}

    assert set(by_idx.keys()) == {0, 1, 2, 3, 5}
    assert by_idx[2].content == "新提问C"
    assert by_idx[5].content == "新回复C"
    assert 4 not in by_idx  # Old retracted step 4 ("被撤回的提问B") must NOT resurrect!
    assert all("被撤回" not in s.content for s in steps)


def test_watcher_replay_since_step_excludes_rewound_branch(tmp_path: Path) -> None:
    tpath = tmp_path / "transcript.jsonl"
    _write_lines(
        tpath,
        [
            {"step_index": 1, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "第一轮"},
            {"step_index": 2, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "旧撤回消息"},
            {"step_index": 3, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "旧撤回回复"},
            {"step_index": 2, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "重发消息"},
            {"step_index": 3, "source": "MODEL", "type": "GENERIC", "status": "DONE", "content": "ignored"},
            {"step_index": 4, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "最终回复"},
        ],
    )

    _, replay = _read_steps_since_with_offset(tpath, since_step=1)
    assert [(s.step_index, s.content) for s in replay] == [
        (2, "重发消息"),
        (4, "最终回复"),
    ]


def test_session_diff_purges_edits_from_rewound_branch(tmp_path: Path) -> None:
    sid = "sess-rewind-diff"
    tpath = tmp_path / sid / ".system_generated" / "logs" / "transcript.jsonl"
    _write_lines(
        tpath,
        [
            {"step_index": 1, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "旧需求"},
            {
                "step_index": 2,
                "source": "MODEL",
                "type": "PLANNER_RESPONSE",
                "status": "DONE",
                "tool_calls": [
                    {"name": "write_file", "args": {"Path": str(tmp_path / "ghost.py"), "Content": "ghost = 1\n"}}
                ],
            },
            # Rewind to step 1 and write a different file without touching step 2 with a write
            {"step_index": 1, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "新需求"},
            {"step_index": 2, "source": "MODEL", "type": "GENERIC", "status": "DONE", "content": "ok"},
            {
                "step_index": 3,
                "source": "MODEL",
                "type": "PLANNER_RESPONSE",
                "status": "DONE",
                "tool_calls": [
                    {"name": "write_file", "args": {"Path": str(tmp_path / "real.py"), "Content": "real = 2\n"}}
                ],
            },
        ],
    )

    changes = extract_session_changes(tmp_path, sid)
    names = [f.file_name for f in changes.files]
    assert names == ["real.py"]


def test_out_of_order_parallel_generic_does_not_purge_later_steps(tmp_path: Path) -> None:
    sid = "sess-ooo-generic"
    tpath = tmp_path / sid / ".system_generated" / "logs" / "transcript.jsonl"
    _write_lines(
        tpath,
        [
            {"step_index": 4865, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "并行工具测试"},
            {
                "step_index": 4867,
                "source": "MODEL",
                "type": "PLANNER_RESPONSE",
                "status": "DONE",
                "content": "保留4867回复",
                "tool_calls": [
                    {"name": "write_file", "args": {"Path": str(tmp_path / "keep.py"), "Content": "keep = 1\n"}}
                ],
            },
            # Parallel tool result written slightly after 4867 with smaller step_index 4866
            {"step_index": 4866, "source": "MODEL", "type": "GENERIC", "status": "DONE", "content": "late tool output"},
            {"step_index": 4868, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "后续回复"},
        ],
    )

    _, steps = read_active_transcript_steps(tpath)
    by_idx = {s.step_index: s for s in steps}
    assert set(by_idx.keys()) == {4865, 4867, 4868}
    assert by_idx[4867].content == "保留4867回复"

    changes = extract_session_changes(tmp_path, sid)
    assert [f.file_name for f in changes.files] == ["keep.py"]


def test_scan_transcript_for_query_prefilter_and_rewind_safety(tmp_path: Path) -> None:
    from agy_hub.agent.providers.base import BaseEngineProvider

    tpath = tmp_path / "transcript.jsonl"
    records = [
        {"step_index": 1, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "oldbranchtoken"},
        {"step_index": 1, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "activeasciitoken"},
        {"step_index": 2, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "最终结果中文关键词"},
    ]
    # Write with ensure_ascii=True so non-ASCII query is stored as \uXXXX escapes
    tpath.write_text(
        "".join(json.dumps(r, ensure_ascii=True) + "\n" for r in records),
        encoding="utf-8",
    )

    from types import SimpleNamespace

    scanner = SimpleNamespace(
        _extract_search_snippet=BaseEngineProvider._extract_search_snippet,
    )
    scan = BaseEngineProvider._scan_transcript_for_query
    assert scan(scanner, tpath, "nonexistentxyz", max_hits=5) == []
    assert scan(scanner, tpath, "oldbranchtoken", max_hits=5) == []

    ascii_hits = scan(scanner, tpath, "activeasciitoken", max_hits=5)
    assert len(ascii_hits) == 1
    assert ascii_hits[0][0].step_index == 1

    cjk_hits = scan(scanner, tpath, "中文关键词", max_hits=5)
    assert len(cjk_hits) == 1
    assert cjk_hits[0][0].step_index == 2


def test_generic_permission_denied_tool_error_is_surfaced(tmp_path: Path) -> None:
    from agy_hub.common.transcript import parse_transcript_data

    denied_record = {
        "step_index": 21,
        "source": "MODEL",
        "type": "GENERIC",
        "status": "ERROR",
        "created_at": "2026-12-31T09:42:20Z",
        "content": (
            "Created At: 2026-12-31T18:42:24+09:00\nCompleted At: 2026-12-31T18:42:39+09:00\n"
            "Encountered error in step execution: permission check failed..."
        ),
        "error": (
            'permission check failed for unsandboxed "systemctl --user enable --now stash.service": '
            "user denied permission to run command:\nsystemctl --user enable --now stash.service\n"
            "Do not attempt to circumvent this denial."
        ),
    }

    parsed = parse_transcript_data(denied_record)
    assert parsed is not None
    assert parsed.step_index == 21
    assert parsed.msg_type == "ERROR_MESSAGE"
    assert parsed.status == "ERROR"
    assert parsed.content.startswith("permission check failed")
    assert "Created At:" not in parsed.content
    assert "stash.service" in parsed.content

    tpath = tmp_path / "transcript.jsonl"
    _write_lines(
        tpath,
        [
            {"step_index": 20, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "tool_calls": [{"name": "run_command", "args": {"CommandLine": "systemctl --user enable --now stash.service"}}]},
            denied_record,
        ],
    )
    _, steps = read_active_transcript_steps(tpath)
    assert [s.step_index for s in steps] == [20, 21]
    assert steps[-1].msg_type == "ERROR_MESSAGE"
    assert steps[-1].status == "ERROR"


def test_trailing_generic_tool_error_surfaced_only_when_unrecovered(tmp_path: Path) -> None:
    tpath_recovered = tmp_path / "recovered.jsonl"
    _write_lines(
        tpath_recovered,
        [
            {"step_index": 1, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "tool_calls": [{"name": "read_file", "args": {"Path": "missing.txt"}}]},
            {"step_index": 2, "source": "MODEL", "type": "GENERIC", "status": "ERROR", "error": "file not found"},
            {"step_index": 3, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "已改用备用文件"},
        ],
    )
    _, rec_steps = read_active_transcript_steps(tpath_recovered)
    assert [s.step_index for s in rec_steps] == [1, 3]

    tpath_stalled = tmp_path / "stalled.jsonl"
    _write_lines(
        tpath_stalled,
        [
            {"step_index": 1, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "tool_calls": [{"name": "run_command", "args": {"CommandLine": "foo"}}]},
            {"step_index": 2, "source": "MODEL", "type": "GENERIC", "status": "ERROR", "error": "sandbox runtime crashed"},
        ],
    )
    _, stalled_steps = read_active_transcript_steps(tpath_stalled)
    assert [s.step_index for s in stalled_steps] == [1, 2]
    assert stalled_steps[-1].msg_type == "ERROR_MESSAGE"
    assert stalled_steps[-1].content == "sandbox runtime crashed"

