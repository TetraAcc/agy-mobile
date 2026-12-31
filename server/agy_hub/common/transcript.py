"""Transcript parsing, prompt sanitization, and Antigravity workspace URI resolution."""

from __future__ import annotations

import json
import mimetypes
import os
import re
import sqlite3
import urllib.parse
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from agy_hub.common.schemas import ToolCallItem, TranscriptMediaItem, TranscriptStep

IGNORED_MSG_TYPES: set[str] = {
    "GENERIC",
    "SYSTEM_MESSAGE",
    "CHECKPOINT",
    "STATUS_UPDATE",
    "TASK_NOTIFICATION",
    "USER_APPROVAL_RESPONSE",
}


def clean_display_content(raw_text: str) -> str:
    """Clean internal system tags and raw CLI noise from transcript content."""
    if not raw_text:
        return ""

    user_match = re.search(r"<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>", raw_text, re.DOTALL)
    if user_match:
        return user_match.group(1).strip()

    cleaned = re.sub(r"<ADDITIONAL_METADATA>.*?</ADDITIONAL_METADATA>", "", raw_text, flags=re.DOTALL)
    cleaned = re.sub(r"<SYSTEM_MESSAGE>.*?</SYSTEM_MESSAGE>", "", cleaned, flags=re.DOTALL)
    cleaned = re.sub(r"<INSTRUCTIONS>.*?</INSTRUCTIONS>", "", cleaned, flags=re.DOTALL)

    if (
        "The following is a" in cleaned
        or "<SYSTEM_MESSAGE>" in cleaned
        or "YOU MUST TAKE ONE OF THE FOLLOWING TWO ACTIONS" in cleaned
    ):
        return ""

    stripped = cleaned.strip()
    if stripped.startswith("Created At: 202") and (
        "Command output:" in stripped
        or "Command exited with code" in stripped
        or "Tool is running as a background task" in stripped
        or "cancelled" in stripped
        or "Task Description:" in stripped
        or "Log output:" in stripped
    ):
        return ""

    return stripped


def _parse_single_workspace_uri(raw_uri: str) -> tuple[str | None, str | None]:
    decoded = urllib.parse.unquote(raw_uri).split("#", 1)[0].split("?", 1)[0]
    if decoded.lower().startswith("file:///"):
        rest = decoded[8:]
        # Windows path embedded in URI, e.g. file:///C:/Users/dev/proj or file:///Z:/
        if len(rest) >= 2 and rest[1] == ":":
            win_path = rest.replace("/", "\\")
            clean_win = win_path.rstrip("\\/")
            if len(clean_win) == 2 and clean_win[1] == ":":
                return clean_win, clean_win + "\\"
            folder_name = clean_win.split("\\")[-1] or clean_win
            return folder_name, clean_win
        # POSIX path, e.g. file:///home/user/proj
        posix_path = "/" + rest.lstrip("/")
        clean_posix = posix_path.rstrip("/") or "/"
        folder_name = clean_posix.rsplit("/", 1)[-1] or clean_posix
        return folder_name, clean_posix

    if decoded.lower().startswith("file://"):
        local_path = decoded[7:]
        clean_path = local_path.rstrip("/\\") or "/"
        folder_name = os.path.basename(clean_path) or clean_path
        return folder_name, clean_path
    return None, None


def parse_all_workspace_paths(ws_uris: str | None) -> list[str]:
    """Extract all valid local workspace paths from a workspace_uris JSON list."""
    if not ws_uris or ws_uris.strip() in ("", "[]"):
        return []
    paths: list[str] = []
    try:
        uris = json.loads(ws_uris)
        if not isinstance(uris, list):
            return []
        for raw_uri in uris:
            if not isinstance(raw_uri, str):
                continue
            _, local_path = _parse_single_workspace_uri(raw_uri)
            if local_path and local_path not in paths:
                paths.append(local_path)
    except Exception:
        pass
    return paths


def parse_project_name_and_path(ws_uris: str | None) -> tuple[str | None, str | None]:
    """Parse Antigravity SQLite workspace_uris JSON field into (project_name, local_path).

    Handles Windows drive roots (e.g. file:///Z:/ -> ('Z:', 'Z:\\')) as well as
    Windows/POSIX project directories consistently across platforms.
    """
    if not ws_uris or ws_uris.strip() in ("", "[]"):
        return None, None
    try:
        uris = json.loads(ws_uris)
        if not isinstance(uris, list) or not uris:
            return None, None
        raw_uri = uris[0]
        if not isinstance(raw_uri, str):
            return None, None
        return _parse_single_workspace_uri(raw_uri)
    except Exception:
        pass
    return None, None


def _decode_nested_json_values(args: dict[str, Any]) -> dict[str, Any]:
    """Decode JSON-encoded list/dict string values (e.g. ask_question.questions) emitted by Antigravity."""
    decoded: dict[str, Any] = {}
    for k, v in args.items():
        if isinstance(v, str):
            s = v.strip()
            if (s.startswith("[") and s.endswith("]")) or (s.startswith("{") and s.endswith("}")):
                try:
                    parsed = json.loads(s)
                    if isinstance(parsed, (list, dict)):
                        decoded[k] = parsed
                        continue
                except Exception:
                    pass
        decoded[k] = v
    return decoded


def _normalize_tool_args(raw_args: Any) -> dict[str, Any]:
    if isinstance(raw_args, dict):
        return _decode_nested_json_values(raw_args)
    if isinstance(raw_args, str):
        try:
            parsed = json.loads(raw_args)
            if isinstance(parsed, dict):
                return _decode_nested_json_values(parsed)
        except Exception:
            return {"raw": raw_args}
    return {}


def _compact_chat_tool_args(args: dict[str, Any], max_str_chars: int = 4000) -> dict[str, Any]:
    """Bound huge inline file contents inside chat tool_calls while preserving structured fields."""
    compacted: dict[str, Any] = {}
    for k, v in args.items():
        if isinstance(v, str) and len(v) > max_str_chars:
            compacted[k] = v[:max_str_chars] + "\n... (truncated)"
        else:
            compacted[k] = v
    return compacted


def _extract_error_text(raw_error: Any) -> str:
    if isinstance(raw_error, str):
        return raw_error.strip()
    if isinstance(raw_error, dict):
        msg = raw_error.get("message") or raw_error.get("detail")
        if msg:
            return str(msg).strip()
        return json.dumps(raw_error, ensure_ascii=False).strip()
    return ""


_PERMISSION_DENIED_ERROR_MARKERS: tuple[str, ...] = (
    "permission check failed",
    "user denied permission",
    "denied permission to run command",
    "permission check failed for unsandboxed",
)


def is_permission_denied_tool_error(error_text: str) -> bool:
    """Return True when a tool-result error indicates CLI sandbox/permission auto-denial."""
    low = (error_text or "").lower()
    return any(marker in low for marker in _PERMISSION_DENIED_ERROR_MARKERS)


_UPLOADED_METADATA_PATH_RE = re.compile(
    r"^\s*-\s+((?:file://(?:localhost)?/?)?(?:[A-Za-z]:[\\/]|/)[^\r\n]+?)\s*$",
    re.MULTILINE | re.IGNORECASE,
)


def _normalize_media_uri(raw_uri: str) -> str:
    uri = raw_uri.strip()
    low = uri.lower()
    if low.startswith("file://localhost/"):
        rest = urllib.parse.unquote(uri[len("file://localhost/"):])
        if len(rest) >= 2 and rest[1] == ":":
            return rest
        return "/" + rest.lstrip("/")
    if low.startswith("file:///"):
        rest = urllib.parse.unquote(uri[8:])
        if len(rest) >= 2 and rest[1] == ":":
            return rest
        return "/" + rest.lstrip("/")
    if low.startswith("file://"):
        rest = urllib.parse.unquote(uri[7:])
        if len(rest) >= 2 and rest[1] == ":":
            return rest
        return "/" + rest.lstrip("/")
    return uri


def _extract_media_basename(uri: str) -> str:
    trimmed = uri.rstrip("/\\")
    if not trimmed:
        return uri
    parts = [p for p in re.split(r"[\\/]", trimmed) if p]
    return parts[-1] if parts else uri


def _extract_user_media(data: dict[str, Any], raw_content: str) -> list[TranscriptMediaItem]:
    """Extract attached media references (images/audio/files) from a USER_INPUT transcript entry."""
    items: list[TranscriptMediaItem] = []
    seen: set[str] = set()

    def _add(raw_uri: str, mime_type: str = "") -> None:
        uri = _normalize_media_uri(raw_uri)
        if not uri:
            return
        slash_uri = uri.replace("\\", "/")
        is_windows_drive = len(slash_uri) >= 2 and slash_uri[1] == ":" and slash_uri[0].isalpha()
        norm_key = slash_uri.lower() if is_windows_drive else slash_uri
        if norm_key in seen:
            return
        seen.add(norm_key)
        filename = _extract_media_basename(uri)
        mt = mime_type.strip() or (mimetypes.guess_type(filename)[0] or "")
        items.append(TranscriptMediaItem(mime_type=mt, uri=uri, filename=filename))

    raw_media = data.get("media")
    if isinstance(raw_media, list):
        for entry in raw_media:
            if not isinstance(entry, dict):
                continue
            uri = str(entry.get("uri") or entry.get("path") or "").strip()
            if uri:
                _add(uri, str(entry.get("mime_type") or entry.get("mimeType") or ""))

    if raw_content and "<ADDITIONAL_METADATA>" in raw_content:
        meta_match = re.search(
            r"<ADDITIONAL_METADATA>(.*?)</ADDITIONAL_METADATA>",
            raw_content,
            re.DOTALL,
        )
        if meta_match:
            meta_body = meta_match.group(1)
            for block in re.finditer(
                r"The user has uploaded\s+\d+\s+[^\r\n:]+:\s*\r?\n((?:\s*-\s+[^\r\n]+\r?\n?)+)",
                meta_body,
                re.IGNORECASE,
            ):
                for pm in _UPLOADED_METADATA_PATH_RE.finditer(block.group(1)):
                    _add(pm.group(1))

    return items


def parse_transcript_data(data: dict[str, Any]) -> TranscriptStep | None:
    """Parse and sanitize a decoded JSONL transcript object into TranscriptStep."""
    if not isinstance(data, dict):
        return None

    step_type = str(data.get("type", ""))
    error_text = _extract_error_text(data.get("error"))
    promoted_generic_error = False
    if step_type in IGNORED_MSG_TYPES:
        if step_type == "GENERIC" and error_text and is_permission_denied_tool_error(error_text):
            step_type = "ERROR_MESSAGE"
            promoted_generic_error = True
        else:
            return None

    source = str(data.get("source", ""))
    status = str(data.get("status", ""))
    thinking = str(data.get("thinking", "") or "")
    raw_content = str(data.get("content", "") or "")
    clean_content = error_text if promoted_generic_error else clean_display_content(raw_content)
    if error_text and not clean_content:
        clean_content = error_text
    if step_type == "ERROR_MESSAGE" or error_text:
        status = "ERROR"

    timestamp = str(data.get("created_at", "") or "")
    model = str(data.get("model", "") or "").strip()
    step_index = int(data.get("step_index", 0) or 0)
    raw_tool_calls = data.get("tool_calls", [])

    tool_calls: list[ToolCallItem] = []
    if isinstance(raw_tool_calls, list):
        for tc in raw_tool_calls:
            if not isinstance(tc, dict):
                continue
            fn = tc.get("function")
            if isinstance(fn, dict):
                name = str(fn.get("name", "tool"))
                args = _compact_chat_tool_args(_normalize_tool_args(fn.get("arguments")))
            else:
                name = str(tc.get("name", "tool"))
                args = _compact_chat_tool_args(_normalize_tool_args(tc.get("args", tc.get("arguments"))))
            tool_calls.append(ToolCallItem(name=name, args=args))

    media: list[TranscriptMediaItem] = []
    if step_type == "USER_INPUT" or source == "USER_EXPLICIT":
        media = _extract_user_media(data, raw_content)

    if not clean_content and not thinking and not tool_calls and not media and step_type != "USER_INPUT":
        return None

    return TranscriptStep(
        step_index=step_index,
        source=source,
        msg_type=step_type,
        status=status,
        content=clean_content,
        thinking=thinking,
        tool_calls=tool_calls,
        media=media,
        timestamp=timestamp,
        model=model,
    )


def parse_transcript_line(line_str: str) -> TranscriptStep | None:
    """Parse and sanitize a single JSONL transcript line into TranscriptStep."""
    if not line_str or not line_str.strip():
        return None
    try:
        data = json.loads(line_str)
    except Exception:
        return None
    return parse_transcript_data(data)


def read_active_transcript_steps(
    tpath: Path,
    *,
    max_step_index: int | None = None,
    raw_bytes: bytes | None = None,
) -> tuple[int, list[TranscriptStep]]:
    """Read active-branch TranscriptSteps from an append-only transcript.jsonl.

    Returns `(complete_byte_offset, sorted_active_steps)`.

    Antigravity's `transcript.jsonl` is append-only: when a conversation is rewound,
    old lines stay in the file while new steps reuse `step_index` from the rewind point.
    Whenever any non-GENERIC raw JSONL line's `step_index` regresses (`<= prev_raw_step`),
    every previously collected step with `step_index >= raw_step` belongs to the discarded
    branch and is purged immediately—preventing old retracted steps from resurrecting when
    the new branch places an ignored step (e.g. GENERIC/SYSTEM_MESSAGE) at the same index.
    Out-of-order parallel `GENERIC` tool-result records do not purge later steps.
    """
    if raw_bytes is None:
        if not tpath.exists() or not tpath.is_file():
            return 0, []
        try:
            raw_bytes = tpath.read_bytes()
        except OSError:
            return 0, []

    last_nl = raw_bytes.rfind(b"\n")
    if last_nl == -1:
        # Handle single-line file without trailing newline (e.g. unit test fixtures)
        complete_bytes = raw_bytes
        new_offset = len(raw_bytes)
    else:
        complete_bytes = raw_bytes[: last_nl + 1]
        new_offset = len(complete_bytes)

    step_map: dict[int, TranscriptStep] = {}
    prev_raw_step = -1
    trailing_generic_error: tuple[int, dict[str, Any]] | None = None
    text = complete_bytes.decode("utf-8", errors="replace")
    for line in text.splitlines():
        if not line.strip():
            continue
        try:
            data = json.loads(line)
        except Exception:
            continue
        if not isinstance(data, dict):
            continue

        raw_idx_val = data.get("step_index")
        raw_step: int | None = None
        if raw_idx_val is not None:
            try:
                raw_step = int(raw_idx_val)
            except (TypeError, ValueError):
                raw_step = None
            if raw_step is not None:
                is_generic_only = (
                    data.get("type") == "GENERIC"
                    and data.get("source") != "USER_EXPLICIT"
                )
                if raw_step <= prev_raw_step:
                    if not is_generic_only:
                        for stale in [k for k in step_map if k >= raw_step]:
                            del step_map[stale]
                        if trailing_generic_error is not None and trailing_generic_error[0] >= raw_step:
                            trailing_generic_error = None
                        prev_raw_step = raw_step
                else:
                    prev_raw_step = raw_step

        evt = parse_transcript_data(data)
        if evt is not None:
            step_map[evt.step_index] = evt
            trailing_generic_error = None
        elif (
            data.get("type") == "GENERIC"
            and str(data.get("status", "")).upper() == "ERROR"
            and _extract_error_text(data.get("error"))
            and raw_step is not None
        ):
            trailing_generic_error = (raw_step, data)

    if trailing_generic_error is not None:
        err_step_idx, err_data = trailing_generic_error
        err_text = _extract_error_text(err_data.get("error"))
        if err_text and err_step_idx not in step_map:
            step_map[err_step_idx] = TranscriptStep(
                step_index=err_step_idx,
                source=str(err_data.get("source", "MODEL") or "MODEL"),
                msg_type="ERROR_MESSAGE",
                status="ERROR",
                content=err_text,
                thinking="",
                tool_calls=[],
                media=[],
                timestamp=str(err_data.get("created_at", "") or ""),
                model=str(err_data.get("model", "") or "").strip(),
            )

    if max_step_index is not None:
        active_steps = [step_map[k] for k in sorted(step_map) if k <= max_step_index]
    else:
        active_steps = [step_map[k] for k in sorted(step_map)]
    return new_offset, active_steps


_PB_CONTAINER_PATHS: set[str] = {
    "r.5",
    "r.5.1",
    "r.5.26",
    "r.5.26.1",
    "r.19",
    "r.19.13",
    "r.19.13.1",
    "r.19.13.1.60",
    "r.24",
    "r.24.3",
}
_UUID_LIKE_RE = re.compile(r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F-]{12,}(?:-\d+)?$")


def _read_pb_varint(buf: bytes, idx: int) -> tuple[int, int] | None:
    val = 0
    shift = 0
    n = len(buf)
    while idx < n:
        b = buf[idx]
        idx += 1
        val |= (b & 0x7F) << shift
        if not (b & 0x80):
            return val, idx
        shift += 7
        if shift > 63:
            return None
    return None


def _decode_pb_entries(buf: bytes, prefix: str = "", depth: int = 0) -> list[tuple[str, Any]] | None:
    """Decode raw protobuf wire bytes into flattened (path, value) entries using stdlib only."""
    if depth > 8:
        return None
    out: list[tuple[str, Any]] = []
    i = 0
    n = len(buf)
    while i < n:
        tag_res = _read_pb_varint(buf, i)
        if tag_res is None:
            return None
        tag, i = tag_res
        field_num = tag >> 3
        wire_type = tag & 7
        if field_num == 0:
            return None

        if wire_type == 0:
            val_res = _read_pb_varint(buf, i)
            if val_res is None:
                return None
            val, i = val_res
            out.append((f"{prefix}.{field_num}(v)", val))
        elif wire_type == 1:
            if i + 8 > n:
                return None
            i += 8
        elif wire_type == 2:
            len_res = _read_pb_varint(buf, i)
            if len_res is None:
                return None
            ln, i = len_res
            if i + ln > n:
                return None
            chunk = buf[i : i + ln]
            i += ln

            field_path = f"{prefix}.{field_num}"
            if field_path in _PB_CONTAINER_PATHS:
                nested = _decode_pb_entries(chunk, field_path, depth + 1)
                if nested:
                    out.extend(nested)
                    continue

            is_text = False
            txt = ""
            try:
                txt = chunk.decode("utf-8")
                if txt and all(ch.isprintable() or ch in "\r\n\t" for ch in txt):
                    is_text = True
            except Exception:
                pass

            if is_text:
                out.append((f"{field_path}(s)", txt))
            else:
                nested = _decode_pb_entries(chunk, field_path, depth + 1)
                if nested:
                    out.extend(nested)
        elif wire_type == 5:
            if i + 4 > n:
                return None
            i += 4
        else:
            return None
    return out


def _is_usable_fallback_error_text(text: str) -> bool:
    stripped = text.strip()
    if len(stripped) < 8 or _UUID_LIKE_RE.match(stripped):
        return False
    if "\nHeaders:" in stripped or "Sherlog:" in stripped:
        return False
    if stripped.startswith("{") and stripped.endswith("}"):
        return False
    return True


def _parse_step_payload_error(payload: bytes) -> tuple[str, str]:
    """Extract user-visible error message and UTC ISO timestamp from step_type=17 protobuf payload."""
    if not payload:
        return "", ""
    entries = _decode_pb_entries(payload, "r") or []
    if not entries:
        return "", ""

    str_map: dict[str, list[str]] = {}
    var_map: dict[str, list[int]] = {}
    for key, val in entries:
        if key.endswith("(s)") and isinstance(val, str) and val.strip():
            str_map.setdefault(key, []).append(val.strip())
        elif key.endswith("(v)") and isinstance(val, int):
            var_map.setdefault(key, []).append(val)

    user_msg = (str_map.get("r.24.3.1(s)") or [""])[0]
    detail_msg = (str_map.get("r.24.3.2(s)") or str_map.get("r.24.3.9(s)") or [""])[0]

    model_name = ""
    for raw_info in str_map.get("r.24.3.10(s)", []):
        try:
            info_obj = json.loads(raw_info)
        except Exception:
            continue
        if isinstance(info_obj, dict):
            meta = info_obj.get("metadata")
            if isinstance(meta, dict) and isinstance(meta.get("model"), str) and meta["model"].strip():
                model_name = meta["model"].strip()
                break

    if detail_msg and (not user_msg or user_msg in detail_msg):
        content = detail_msg
    elif user_msg and detail_msg:
        content = f"{user_msg}\n{detail_msg}"
    else:
        content = user_msg or detail_msg

    if not content:
        for key, values in str_map.items():
            if not key.startswith("r.24."):
                continue
            for cand in values:
                if _is_usable_fallback_error_text(cand):
                    content = cand
                    break
            if content:
                break

    if content and model_name and model_name not in content:
        content = f"{content}\n模型: {model_name}"

    iso_ts = ""
    ts_candidates = var_map.get("r.5.1.1(v)", []) + var_map.get("r.5.26.1.2.1(v)", [])
    for ts_val in ts_candidates:
        if ts_val > 1_000_000_000:
            iso_ts = datetime.fromtimestamp(ts_val, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            break

    return content, iso_ts


def read_conversation_db_error_steps(
    conv_db_path: Path,
    *,
    min_step_index: int | None = None,
) -> list[TranscriptStep]:
    """Read step_type=17 error steps from Antigravity per-conversation SQLite DB (read-only)."""
    if not conv_db_path.exists() or not conv_db_path.is_file():
        return []

    steps: list[TranscriptStep] = []
    conn: sqlite3.Connection | None = None
    try:
        uri = f"{conv_db_path.resolve().as_uri()}?mode=ro"
        conn = sqlite3.connect(uri, uri=True, timeout=1.5)
        conn.execute("PRAGMA busy_timeout=1500;")
        if min_step_index is not None:
            rows = conn.execute(
                "SELECT idx, step_payload FROM steps WHERE step_type = 17 AND idx > ? ORDER BY idx ASC",
                (min_step_index,),
            ).fetchall()
        else:
            rows = conn.execute(
                "SELECT idx, step_payload FROM steps WHERE step_type = 17 ORDER BY idx ASC"
            ).fetchall()

        for idx, payload in rows:
            if not isinstance(payload, (bytes, bytearray)):
                continue
            content, iso_ts = _parse_step_payload_error(bytes(payload))
            if not content:
                continue
            steps.append(
                TranscriptStep(
                    step_index=int(idx),
                    source="SYSTEM",
                    msg_type="ERROR_MESSAGE",
                    status="ERROR",
                    content=content,
                    thinking="",
                    tool_calls=[],
                    timestamp=iso_ts,
                )
            )
    except (sqlite3.Error, OSError):
        return steps
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass
    return steps


def read_conversation_db_latest_user_models(
    conv_db_path: Path,
) -> tuple[int | None, int | None]:
    """Read (plan_model_enum, exec_model_enum) from the latest USER_INPUT (step_type=14) row.

    In Antigravity Orchestrator mode (Plan + Execute dual-model), the latest USER_INPUT carries
    both `r.19.13.1.1(v)` (primary planner model enum) and `r.19.13.1.60.1(v)` (offload executor
    model enum). Standard single-model turns only set `r.19.13.1.1(v)`.
    """
    if not conv_db_path.exists() or not conv_db_path.is_file():
        return None, None

    conn: sqlite3.Connection | None = None
    try:
        uri = f"{conv_db_path.resolve().as_uri()}?mode=ro"
        conn = sqlite3.connect(uri, uri=True, timeout=1.5)
        conn.execute("PRAGMA busy_timeout=1500;")
        row = conn.execute(
            "SELECT step_payload FROM steps WHERE step_type = 14 ORDER BY idx DESC LIMIT 1"
        ).fetchone()
        if not row or not isinstance(row[0], (bytes, bytearray)):
            return None, None
        entries = _decode_pb_entries(bytes(row[0]), "r") or []
        plan_enum: int | None = None
        exec_enum: int | None = None
        for key, val in entries:
            if key == "r.19.13.1.1(v)" and isinstance(val, int) and plan_enum is None:
                plan_enum = val
            elif key == "r.19.13.1.60.1(v)" and isinstance(val, int) and exec_enum is None:
                exec_enum = val
            if plan_enum is not None and exec_enum is not None:
                break
        return plan_enum, exec_enum
    except (sqlite3.Error, OSError):
        return None, None
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass


def read_conversation_db_max_step_index(conv_db_path: Path) -> int | None:
    """Return the authoritative MAX(idx) from Antigravity's per-conversation SQLite `steps` table.

    When a user rewinds a conversation in the desktop IDE, Antigravity truncates `conversations/<sid>.db`
    and its in-memory trajectory, while `transcript.jsonl` remains append-only and retains the old steps.
    Returns:
      - `int` (>= 0): highest valid step_index still present in the conversation DB
      - `-1`: conversation DB and `steps` table exist, but all steps were rewound/cleared
      - `None`: conversation DB does not exist or cannot be queried (caller falls back to transcript)
    """
    if not conv_db_path.exists() or not conv_db_path.is_file():
        return None

    conn: sqlite3.Connection | None = None
    try:
        uri = f"{conv_db_path.resolve().as_uri()}?mode=ro"
        conn = sqlite3.connect(uri, uri=True, timeout=1.5)
        conn.execute("PRAGMA busy_timeout=1500;")
        row = conn.execute("SELECT MAX(idx) FROM steps").fetchone()
        if row is None or row[0] is None:
            return -1
        return int(row[0])
    except (sqlite3.Error, OSError, ValueError, TypeError):
        return None
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass
