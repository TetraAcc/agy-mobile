"""Session inspection helpers for tool call outputs and session-scoped artifacts."""

from __future__ import annotations

import json
import os
import re
from pathlib import Path
from typing import Any

from agy_hub.common.sandbox import is_sensitive_path
from agy_hub.common.schemas import (
    SessionArtifactItem,
    SessionArtifactsResponse,
    ToolCallItem,
    ToolCallOutputResponse,
)
from agy_hub.common.session_diff import _unwrap_str
from agy_hub.common.transcript import _normalize_tool_args

_ARTIFACT_IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg"}
_ARTIFACT_MD_EXTS = {".md", ".markdown"}
_ARTIFACT_IGNORED_DIRS = {"scratch", "browser_sandbox"}
_ARTIFACT_TEMP_EXTS = {".tar.gz", ".tgz", ".tar", ".tmp", ".bak", ".pyc", ".log"}
_RESOLVED_SNAPSHOT_RE = re.compile(r"\.resolved(?:\.\d+)?$", re.IGNORECASE)


def _read_artifact_metadata(fpath: Path) -> tuple[bool | None, str, str]:
    """Read sibling `<name>.metadata.json` returning (user_facing, summary, artifact_type)."""
    meta_path = fpath.parent / f"{fpath.name}.metadata.json"
    if not meta_path.is_file() or meta_path.is_symlink():
        return None, "", ""
    try:
        raw = json.loads(meta_path.read_text(encoding="utf-8", errors="replace"))
    except (OSError, json.JSONDecodeError, ValueError):
        return None, "", ""
    if not isinstance(raw, dict):
        return None, "", ""

    uf_raw = raw.get("userFacing")
    if uf_raw is None:
        uf_raw = raw.get("UserFacing")
    user_facing = uf_raw if isinstance(uf_raw, bool) else None

    summary_raw = raw.get("summary") or raw.get("Summary") or ""
    summary = " ".join(str(summary_raw).split())
    if len(summary) > 260:
        summary = summary[:257].rstrip() + "..."

    art_type = str(raw.get("artifactType") or "").strip()
    return user_facing, summary, art_type
_PATH_ARG_KEYS = {"path", "targetfile", "target_file", "scriptpath", "cwd"}
_MAX_ARG_STR_CHARS = 8000


def _sanitize_tool_args(raw_args: Any) -> dict[str, Any]:
    normalized = _normalize_tool_args(raw_args)
    sanitized: dict[str, Any] = {}
    for key, val in normalized.items():
        if isinstance(val, str):
            unwrapped = _unwrap_str(val)
            if key.lower() in _PATH_ARG_KEYS and unwrapped:
                try:
                    if is_sensitive_path(Path(unwrapped)):
                        sanitized[key] = "[redacted]"
                        continue
                except Exception:
                    pass
            if len(unwrapped) > _MAX_ARG_STR_CHARS:
                sanitized[key] = unwrapped[:_MAX_ARG_STR_CHARS] + "\n... (truncated)"
            else:
                sanitized[key] = unwrapped
        else:
            sanitized[key] = val
    return sanitized


def _parse_tool_calls_list(raw_tool_calls: Any) -> list[ToolCallItem]:
    items: list[ToolCallItem] = []
    if not isinstance(raw_tool_calls, list):
        return items
    for tc in raw_tool_calls:
        if not isinstance(tc, dict):
            continue
        fn = tc.get("function")
        if isinstance(fn, dict):
            name = str(fn.get("name", "tool"))
            args = _sanitize_tool_args(fn.get("arguments"))
        else:
            name = str(tc.get("name") or tc.get("tool_name") or "tool")
            args = _sanitize_tool_args(tc.get("args", tc.get("arguments")))
        items.append(ToolCallItem(name=name, args=args))
    return items


_SAFE_SESSION_ID_RE = re.compile(r"^[A-Za-z0-9._-]{1,128}$")


def _resolve_session_dir(brain_dir: Path, session_id: str) -> Path | None:
    clean = (session_id or "").strip()
    if not clean or clean in (".", "..") or not _SAFE_SESSION_ID_RE.match(clean):
        return None
    try:
        base = brain_dir.resolve()
        candidate = (base / clean).resolve()
        if not candidate.is_relative_to(base) or candidate == base:
            return None
        return candidate
    except OSError:
        return None


def _read_transcript_dicts(brain_dir: Path, session_id: str) -> list[dict[str, Any]]:
    session_dir = _resolve_session_dir(brain_dir, session_id)
    if session_dir is None:
        return []
    logs_dir = session_dir / ".system_generated" / "logs"
    full_path = logs_dir / "transcript_full.jsonl"
    compact_path = logs_dir / "transcript.jsonl"
    target = full_path if full_path.exists() else compact_path
    if not target.exists():
        return []

    records: list[dict[str, Any]] = []
    try:
        with open(target, "r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                stripped = line.strip()
                if not stripped:
                    continue
                try:
                    parsed = json.loads(stripped)
                except Exception:
                    continue
                if isinstance(parsed, dict):
                    records.append(parsed)
    except OSError:
        return []
    return records


def get_step_tool_output(
    brain_dir: Path,
    session_id: str,
    step_index: int,
    max_chars: int = 65536,
) -> ToolCallOutputResponse:
    """Locate a transcript step and gather contiguous tool output messages following it."""
    records = _read_transcript_dicts(brain_dir, session_id)
    target_pos: int | None = None
    target_rec: dict[str, Any] | None = None
    for idx, rec in enumerate(records):
        try:
            rec_step = int(rec.get("step_index", -1))
        except (TypeError, ValueError):
            continue
        if rec_step == step_index:
            target_pos = idx
            target_rec = rec
            break

    if target_pos is None or target_rec is None:
        return ToolCallOutputResponse(
            session_id=session_id,
            step_index=step_index,
            status="NOT_FOUND",
        )

    tool_calls = _parse_tool_calls_list(target_rec.get("tool_calls"))
    output_parts: list[str] = []
    result_step_index: int | None = None
    result_status = str(target_rec.get("status", "") or "")

    for follower in records[target_pos + 1 :]:
        ftype = str(follower.get("type", "") or "")
        if ftype in ("PLANNER_RESPONSE", "USER_INPUT", "CHECKPOINT"):
            break
        if ftype not in ("GENERIC", "ERROR_MESSAGE"):
            continue

        if result_step_index is None:
            try:
                result_step_index = int(follower.get("step_index"))
            except (TypeError, ValueError):
                pass

        fstatus = str(follower.get("status", "") or "")
        if fstatus:
            result_status = fstatus

        text = str(follower.get("content", "") or "").strip()
        err_text = str(follower.get("error", "") or "").strip()
        if text:
            output_parts.append(text)
        elif err_text:
            output_parts.append(err_text)

    combined = "\n\n".join(output_parts)
    truncated = False
    if len(combined) > max_chars:
        combined = combined[:max_chars]
        truncated = True

    return ToolCallOutputResponse(
        session_id=session_id,
        step_index=step_index,
        tool_calls=tool_calls,
        result_step_index=result_step_index,
        status=result_status,
        output=combined,
        truncated=truncated,
    )


def list_session_artifacts(
    brain_dir: Path,
    session_id: str,
    limit: int = 100,
) -> SessionArtifactsResponse:
    """List user-facing deliverable artifact files inside a session brain folder."""
    session_dir = _resolve_session_dir(brain_dir, session_id)
    if session_dir is None or not session_dir.exists() or not session_dir.is_dir():
        return SessionArtifactsResponse(session_id=session_id, items=[])

    try:
        resolved_session_dir = session_dir.resolve()
        resolved_brain_dir = brain_dir.resolve()
    except OSError:
        return SessionArtifactsResponse(session_id=session_id, items=[])

    collected: list[tuple[bool, SessionArtifactItem]] = []
    for dirpath, dirnames, filenames in os.walk(session_dir, followlinks=False):
        current_path = Path(dirpath)
        try:
            rel_parts = current_path.relative_to(session_dir).parts
        except ValueError:
            dirnames[:] = []
            continue

        if len(rel_parts) >= 3:
            dirnames[:] = []
        else:
            filtered_dirs: list[str] = []
            for dname in dirnames:
                if dname.startswith(".") or dname in _ARTIFACT_IGNORED_DIRS:
                    continue
                candidate_dir = current_path / dname
                if candidate_dir.is_symlink() or is_sensitive_path(candidate_dir):
                    continue
                filtered_dirs.append(dname)
            dirnames[:] = filtered_dirs

        for fname in filenames:
            lower_name = fname.lower()
            if fname.startswith(".") or lower_name.endswith(".metadata.json"):
                continue
            if _RESOLVED_SNAPSHOT_RE.search(fname):
                continue

            fpath = current_path / fname
            if fpath.is_symlink():
                continue
            try:
                resolved_file = fpath.resolve()
                resolved_file.relative_to(resolved_session_dir)
                rel_brain = resolved_file.relative_to(resolved_brain_dir).as_posix()
            except (OSError, ValueError):
                continue

            if is_sensitive_path(resolved_file):
                continue

            user_facing_meta, summary, artifact_type = _read_artifact_metadata(resolved_file)
            if user_facing_meta is False:
                continue

            has_temp_ext = any(lower_name.endswith(ext) for ext in _ARTIFACT_TEMP_EXTS)
            if has_temp_ext and user_facing_meta is not True:
                continue

            try:
                stat = resolved_file.stat()
            except OSError:
                continue

            ext = resolved_file.suffix.lower()
            collected.append(
                (
                    user_facing_meta is True,
                    SessionArtifactItem(
                        name=fname,
                        rel_path=rel_brain,
                        root_id="brain",
                        size=stat.st_size,
                        updated_at=stat.st_mtime,
                        is_image=ext in _ARTIFACT_IMAGE_EXTS,
                        is_markdown=ext in _ARTIFACT_MD_EXTS,
                        summary=summary,
                        user_facing=True if user_facing_meta is None else user_facing_meta,
                        artifact_type=artifact_type,
                    ),
                )
            )

    collected.sort(key=lambda pair: (pair[0], pair[1].updated_at), reverse=True)
    return SessionArtifactsResponse(
        session_id=session_id,
        items=[item for _, item in collected[:limit]],
    )
