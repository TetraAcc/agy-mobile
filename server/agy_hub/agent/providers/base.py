"""Base engine provider with strict read-only Antigravity SQLite access and non-blocking async I/O."""

from __future__ import annotations

import asyncio
import json
import logging
import os
import re
import shutil
import sqlite3
import time
from abc import ABC, abstractmethod
from pathlib import Path
from typing import Any

from agy_hub.agent.config import AgentConfig
from agy_hub.common.sandbox import RootRegistry, SandboxError, strip_file_uri
from agy_hub.common.schemas import (
    ActionAckResponse,
    ApprovalDecisionRequest,
    ApprovalDecisionResponse,
    ArchivedSessionItem,
    ArchivedSessionsResponse,
    BtwBranchListResponse,
    BtwBranchMessagesResponse,
    BtwHistoryItem,
    BtwQuestionResponse,
    ContextWindowUsage,
    CreateSessionResponse,
    DeleteSessionResponse,
    ForkSessionResponse,
    ModelOption,
    ModelsResponse,
    NodeExtensionsResponse,
    PinSessionResponse,
    QuotaResponse,
    RemoteOAuthStartResponse,
    RenameSessionResponse,
    RestoreSessionResponse,
    RevertPreviewResponse,
    RevertSessionResponse,
    SessionMessagesResponse,
    SessionSearchHit,
    SessionSearchResponse,
    SessionSummary,
    SessionTreeResponse,
    ToolApprovalItem,
    TranscriptStep,
)
from agy_hub.common.transcript import (
    clean_display_content,
    parse_all_workspace_paths,
    parse_project_name_and_path,
    parse_transcript_line,
    read_active_transcript_steps,
    read_conversation_db_error_steps,
    read_conversation_db_latest_user_models,
    read_conversation_db_max_step_index,
)

logger = logging.getLogger(__name__)


class BtwBranchNotFoundError(Exception):
    """Raised when a /btw side-question branch does not exist or belong to the parent session."""


_SESSION_ID_RE = re.compile(r"^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$")
_NON_PROJECT_DIRS = {
    "desktop",
    "home",
    "users",
    "root",
    "workspace",
    "antigravity",
    "outside-of-project",
    "default-cli-project",
    "cli project",
    "scratch",
}


class InvalidSessionIdError(ValueError):
    """Raised when a session ID contains illegal or traversal characters."""


def mask_account_email(raw: str) -> str:
    """Mask an account email (e.g. 'al***@example.com') so plaintext PII stays inside the node agent."""
    s = (raw or "").strip()
    if not s:
        return ""
    if "@" in s:
        local, domain = s.split("@", 1)
        if not local:
            return f"***@{domain}"
        prefix = local[:2] if len(local) >= 3 else local[:1]
        return f"{prefix}***@{domain}"
    return (s[:2] if len(s) >= 3 else s[:1]) + "***"


class BaseEngineProvider(ABC):
    """Abstract base for Windows and Steam Deck Antigravity engines."""

    platform_name: str = "base"
    engine_type: str = "base"
    supports_tool_approval: bool = False
    supports_rewind: bool = False

    def __init__(self, config: AgentConfig, registry: RootRegistry) -> None:
        self.config = config
        self.registry = registry
        self._reverted_step_ceiling: dict[str, tuple[int, int]] = {}
        self._register_initial_roots()

    @property
    @abstractmethod
    def brain_dir(self) -> Path:
        """Directory storing per-session brain folders."""

    @property
    @abstractmethod
    def db_path(self) -> Path:
        """Path to Antigravity conversation_summaries.db."""

    @property
    @abstractmethod
    def default_workspace(self) -> Path:
        """Default workspace root directory."""

    @property
    def archive_file_path(self) -> Path:
        if self.config.archive_file:
            return Path(os.path.expanduser(self.config.archive_file)).resolve()
        return self.brain_dir / ".agy_hub_archived.json"

    def _register_initial_roots(self) -> None:
        for root_id, raw_path in self.config.roots.items():
            try:
                self.registry.register_root(root_id, raw_path, name=root_id)
            except SandboxError as exc:
                logger.warning("Skipping configured root %s: %s", root_id, exc)
        if "brain" not in {r.id for r in self.registry.list_roots()}:
            try:
                self.registry.register_root("brain", self.brain_dir, name="brain")
            except SandboxError:
                pass
        if "scratch" not in {r.id for r in self.registry.list_roots()}:
            try:
                self.registry.register_root("scratch", self.default_workspace, name="scratch")
            except SandboxError:
                pass
        existing_ids = {r.id for r in self.registry.list_roots()}
        home_dir = Path.home()
        agy_custom_dirs = [
            ("agy_skills", home_dir / ".gemini" / "config" / "skills", "Skills (配置)"),
            ("agy_rules", home_dir / ".gemini" / "config" / "rules", "Rules (规则)"),
            (
                "agy_builtin_skills",
                home_dir / ".gemini" / "antigravity" / "builtin" / "skills",
                "Builtin Skills",
            ),
        ]
        for rid, dir_path, label in agy_custom_dirs:
            if rid in existing_ids:
                continue
            try:
                if dir_path.exists() and dir_path.is_dir():
                    self.registry.register_root(rid, dir_path, name=label, readonly=False)
                    existing_ids.add(rid)
            except SandboxError:
                pass
        self.sync_workspace_roots_sync()

    def sync_workspace_roots_sync(self) -> None:
        """Pre-register all trusted local workspaces referenced in Antigravity SQLite."""
        conn = self._connect_ro()
        if conn is None:
            return
        try:
            cur = conn.cursor()
            tables = {
                t[0] for t in cur.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()
            }
            if "conversation_summaries" not in tables:
                return
            cols = [c[1] for c in cur.execute("PRAGMA table_info(conversation_summaries)").fetchall()]
            if "workspace_uris" not in cols:
                return
            rows = cur.execute(
                "SELECT DISTINCT workspace_uris FROM conversation_summaries "
                "WHERE workspace_uris IS NOT NULL AND workspace_uris != '' AND workspace_uris != '[]'"
            ).fetchall()
            for (ws_uris,) in rows:
                for local_path in parse_all_workspace_paths(ws_uris):
                    self.registry.register_workspace(local_path)
        except Exception as exc:
            logger.debug("Workspace root pre-registration skipped: %s", exc)
        finally:
            conn.close()

    @staticmethod
    def validate_session_id(session_id: str) -> str:
        clean = (session_id or "").strip()
        if not clean or ".." in clean or not _SESSION_ID_RE.match(clean):
            raise InvalidSessionIdError("Invalid session_id format")
        return clean

    def get_transcript_path(self, session_id: str) -> Path:
        """Return full un-truncated transcript path when available, falling back to compact."""
        sid = self.validate_session_id(session_id)
        logs_dir = self.brain_dir / sid / ".system_generated" / "logs"
        full_path = logs_dir / "transcript_full.jsonl"
        if full_path.exists():
            return full_path
        return logs_dir / "transcript.jsonl"

    def get_compact_transcript_path(self, session_id: str) -> Path:
        """Return compact transcript path for lightweight head/tail metadata probes."""
        sid = self.validate_session_id(session_id)
        logs_dir = self.brain_dir / sid / ".system_generated" / "logs"
        compact_path = logs_dir / "transcript.jsonl"
        if compact_path.exists():
            return compact_path
        return logs_dir / "transcript_full.jsonl"

    def get_conversation_db_path(self, session_id: str) -> Path:
        """Return Antigravity per-conversation SQLite DB path for supplemental step extraction."""
        sid = self.validate_session_id(session_id)
        primary = self.db_path.parent / "conversations" / f"{sid}.db"
        if primary.exists():
            return primary
        if self.brain_dir.parent != self.db_path.parent:
            alt = self.brain_dir.parent / "conversations" / f"{sid}.db"
            if alt.exists():
                return alt
        return primary

    def record_revert_ceiling(self, session_id: str, step_index: int) -> None:
        """Record an upper step ceiling immediately after a rewind so stale DB/JSONL flushes never resurrect reverted steps."""
        sid = self.validate_session_id(session_id)
        tpath = self.get_transcript_path(sid)
        try:
            saved_size = tpath.stat().st_size if tpath.is_file() else 0
        except OSError:
            saved_size = 0
        self._reverted_step_ceiling[sid] = (int(step_index) - 1, saved_size)

    def clear_revert_ceiling(self, session_id: str) -> None:
        """Clear any recorded rewind ceiling when a new turn is sent."""
        try:
            sid = self.validate_session_id(session_id)
        except InvalidSessionIdError:
            return
        self._reverted_step_ceiling.pop(sid, None)

    def read_authoritative_max_step_index_sync(self, session_id: str) -> int | None:
        """Return authoritative MAX(step_index) from conversations/<sid>.db, bounded by any pending rewind ceiling."""
        sid = self.validate_session_id(session_id)
        db_max = read_conversation_db_max_step_index(self.get_conversation_db_path(sid))
        entry = self._reverted_step_ceiling.get(sid)
        if entry is None:
            return db_max
        ceiling, saved_size = entry
        tpath = self.get_transcript_path(sid)
        try:
            cur_size = tpath.stat().st_size if tpath.is_file() else 0
        except OSError:
            cur_size = saved_size
        if cur_size > saved_size:
            self._reverted_step_ceiling.pop(sid, None)
            return db_max
        if db_max is not None and db_max <= ceiling:
            return db_max
        return ceiling

    def get_synthetic_error_steps(
        self,
        session_id: str,
        *,
        max_existing_step: int = -1,
        existing_error_steps: set[int] | None = None,
    ) -> list[TranscriptStep]:
        """Override in subclasses that capture out-of-band CLI process errors."""
        return []

    def read_supplemental_error_steps_sync(
        self,
        session_id: str,
        *,
        min_step_index: int | None = None,
        existing_error_steps: set[int] | None = None,
        max_existing_step: int = -1,
    ) -> list[TranscriptStep]:
        """Collect error steps stored outside transcript JSONL (per-conversation DB & CLI stderr)."""
        sid = self.validate_session_id(session_id)
        seen = set(existing_error_steps or ())
        collected: list[TranscriptStep] = []
        max_step = max_existing_step

        db_steps = read_conversation_db_error_steps(
            self.get_conversation_db_path(sid),
            min_step_index=min_step_index,
        )
        for step in db_steps:
            if step.step_index not in seen:
                seen.add(step.step_index)
                collected.append(step)
            if step.step_index > max_step:
                max_step = step.step_index

        if not collected:
            syn_steps = self.get_synthetic_error_steps(
                sid,
                max_existing_step=max_step,
                existing_error_steps=seen,
            )
            for step in syn_steps:
                if min_step_index is not None and step.step_index <= min_step_index:
                    continue
                if step.step_index not in seen:
                    seen.add(step.step_index)
                    collected.append(step)

        collected.sort(key=lambda s: s.step_index)
        return collected

    def _connect_ro(self) -> sqlite3.Connection | None:
        if not self.db_path.exists():
            return None
        uri = f"{self.db_path.resolve().as_uri()}?mode=ro"
        conn = sqlite3.connect(uri, uri=True, timeout=2.0)
        conn.execute("PRAGMA busy_timeout=2000;")
        return conn

    def _load_archived_ids(self) -> set[str]:
        path = self.archive_file_path
        if not path.exists():
            return set()
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(data, list):
                return {str(x) for x in data if x}
        except Exception:
            pass
        return set()

    def _save_archived_ids(self, archived: set[str]) -> None:
        import tempfile

        path = self.archive_file_path
        path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(json.dumps(sorted(archived), ensure_ascii=False, indent=2))
                handle.flush()
            os.replace(tmp_name, path)
            tmp_name = ""
        finally:
            if tmp_name and os.path.exists(tmp_name):
                try:
                    os.unlink(tmp_name)
                except OSError:
                    pass

    @property
    def annotations_dir(self) -> Path:
        return self.brain_dir.parent / "annotations"

    @staticmethod
    def _escape_pbtxt_string(text: str) -> str:
        return (
            text.replace("\\", "\\\\")
            .replace('"', '\\"')
            .replace("\r", " ")
            .replace("\n", " ")
        )

    @staticmethod
    def _parse_pbtxt_title(raw: str) -> str | None:
        m = re.search(r'(?:^|[\s{])title\s*:\s*"((?:\\.|[^"\\])*)"', raw)
        if not m:
            return None
        val = m.group(1)
        val = re.sub(r'\\(["\\])', r"\1", val).strip()
        return val or None

    def _read_annotations_map_sync(self) -> dict[str, dict[str, Any]]:
        """Read authoritative per-conversation pinned/archived/title fields from annotations/*.pbtxt."""
        ann_dir = self.annotations_dir
        if not ann_dir.exists() or not ann_dir.is_dir():
            return {}
        result: dict[str, dict[str, Any]] = {}
        try:
            for p in ann_dir.iterdir():
                if not p.is_file() or p.suffix.lower() != ".pbtxt":
                    continue
                cid = p.stem
                try:
                    raw = p.read_text(encoding="utf-8", errors="ignore")
                except OSError:
                    continue
                flags: dict[str, Any] = {}
                m_pin = re.search(r"\bpinned\s*:\s*(true|false)\b", raw, flags=re.IGNORECASE)
                if m_pin:
                    flags["pinned"] = m_pin.group(1).lower() == "true"
                m_arch = re.search(r"\barchived\s*:\s*(true|false)\b", raw, flags=re.IGNORECASE)
                if m_arch:
                    flags["archived"] = m_arch.group(1).lower() == "true"
                parsed_title = self._parse_pbtxt_title(raw)
                if parsed_title:
                    flags["title"] = parsed_title
                if flags:
                    result[cid] = flags
        except OSError:
            pass
        return result

    def _update_annotation_title_sync(self, session_id: str, title: str) -> None:
        """Atomically update title:\"...\" inside annotations/<sid>.pbtxt."""
        sid = self.validate_session_id(session_id)
        ann_dir = self.annotations_dir
        ann_dir.mkdir(parents=True, exist_ok=True)
        target = ann_dir / f"{sid}.pbtxt"
        escaped = self._escape_pbtxt_string(title)
        replacement = f'title:"{escaped}"'
        existing = ""
        if target.exists():
            try:
                existing = target.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                existing = ""
        pattern = r'(^|[\s{])title\s*:\s*"(?:\\.|[^"\\])*"'
        if re.search(pattern, existing):
            updated = re.sub(
                pattern,
                lambda m: f"{m.group(1)}{replacement}",
                existing,
                count=1,
            )
        else:
            sep = "  " if existing and not existing.endswith((" ", "\n", "\t")) else ""
            updated = f"{replacement}{sep}{existing}" if existing else replacement
        tmp_path = target.with_suffix(".pbtxt.tmp")
        tmp_path.write_text(updated, encoding="utf-8")
        os.replace(tmp_path, target)

    def _update_annotation_pinned_sync(self, session_id: str, pinned: bool) -> None:
        """Atomically update pinned:true/false inside annotations/<sid>.pbtxt."""
        sid = self.validate_session_id(session_id)
        ann_dir = self.annotations_dir
        ann_dir.mkdir(parents=True, exist_ok=True)
        target = ann_dir / f"{sid}.pbtxt"
        val_str = "true" if pinned else "false"
        existing = ""
        if target.exists():
            try:
                existing = target.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                existing = ""
        if re.search(r"\bpinned\s*:\s*(true|false)\b", existing, flags=re.IGNORECASE):
            updated = re.sub(
                r"\bpinned\s*:\s*(true|false)\b",
                f"pinned:{val_str}",
                existing,
                count=1,
                flags=re.IGNORECASE,
            )
        else:
            sep = " " if existing and not existing.endswith((" ", "\n", "\t")) else ""
            updated = f"{existing}{sep}pinned:{val_str}"
        tmp_path = target.with_suffix(".pbtxt.tmp")
        tmp_path.write_text(updated, encoding="utf-8")
        os.replace(tmp_path, target)

    def _update_annotation_archived_sync(self, session_id: str, archived: bool) -> None:
        """Atomically update archived:true/false and archival_status_timestamp in annotations/<sid>.pbtxt."""
        sid = self.validate_session_id(session_id)
        ann_dir = self.annotations_dir
        ann_dir.mkdir(parents=True, exist_ok=True)
        target = ann_dir / f"{sid}.pbtxt"
        val_str = "true" if archived else "false"
        sec, nanos = divmod(time.time_ns(), 1_000_000_000)
        ts_block = f"archival_status_timestamp:{{seconds:{sec}  nanos:{nanos}}}"

        existing = ""
        if target.exists():
            try:
                existing = target.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                existing = ""

        if re.search(r"\barchived\s*:\s*(true|false)\b", existing, flags=re.IGNORECASE):
            updated = re.sub(
                r"\barchived\s*:\s*(true|false)\b",
                f"archived:{val_str}",
                existing,
                count=1,
                flags=re.IGNORECASE,
            )
        else:
            sep = " " if existing and not existing.endswith((" ", "\n", "\t")) else ""
            updated = f"{existing}{sep}archived:{val_str}"

        if re.search(r"\barchival_status_timestamp\s*:\s*\{[^}]*\}", updated, flags=re.IGNORECASE):
            updated = re.sub(
                r"\barchival_status_timestamp\s*:\s*\{[^}]*\}",
                ts_block,
                updated,
                count=1,
                flags=re.IGNORECASE,
            )
        else:
            sep = " " if updated and not updated.endswith((" ", "\n", "\t")) else ""
            updated = f"{updated}{sep}{ts_block}"

        tmp_path = target.with_suffix(".pbtxt.tmp")
        tmp_path.write_text(updated, encoding="utf-8")
        os.replace(tmp_path, target)

    def _compute_effective_archived_ids(self, ann_map: dict[str, dict[str, Any]]) -> set[str]:
        """Merge local archive fallback with desktop annotations, preferring explicit desktop unarchive."""
        desktop_archived = {cid for cid, flags in ann_map.items() if flags.get("archived") is True}
        desktop_unarchived = {cid for cid, flags in ann_map.items() if flags.get("archived") is False}
        local_archived = self._load_archived_ids()
        return (local_archived - desktop_unarchived) | desktop_archived

    def get_pinned_order(self) -> list[str]:
        """Optional ordering hint for pinned sessions (does not decide pinned status)."""
        return []

    def get_pinned_session_ids(self) -> set[str]:
        """Read authoritative pinned session IDs from ~/.gemini/antigravity/annotations/*.pbtxt."""
        ann_map = self._read_annotations_map_sync()
        return {
            cid
            for cid, flags in ann_map.items()
            if flags.get("pinned") is True and flags.get("archived") is not True
        }

    async def set_session_pinned(self, session_id: str, pinned: bool) -> PinSessionResponse:
        sid = self.validate_session_id(session_id)
        await asyncio.to_thread(self._update_annotation_pinned_sync, sid, pinned)
        return PinSessionResponse(
            ok=True,
            session_id=sid,
            is_pinned=pinned,
            message="已置顶会话" if pinned else "已取消置顶",
        )

    @staticmethod
    def _normalize_session_title(title: str) -> str:
        clean = re.sub(r"[\r\n\t]+", " ", (title or "")).strip()
        if not clean:
            raise ValueError("会话标题不能为空")
        return clean[:200]

    async def rename_session(self, session_id: str, title: str) -> RenameSessionResponse:
        sid = self.validate_session_id(session_id)
        clean_title = self._normalize_session_title(title)
        await asyncio.to_thread(self._update_annotation_title_sync, sid, clean_title)
        return RenameSessionResponse(
            ok=True,
            session_id=sid,
            title=clean_title,
            message="已重命名会话",
        )

    def is_managed_process_running(self, session_id: str) -> bool:
        """Override when provider tracks local child processes."""
        return False

    @staticmethod
    def _needs_title_sanitization(title: str) -> bool:
        t = (title or "").strip()
        if not t:
            return False
        if "http://" in t or "https://" in t or "\n" in t or "\r" in t:
            return True
        # Raw automation / CLI prompts often contain numbered steps, filesystem paths,
        # or long multi-clause instructions after a colon.
        if re.search(r"(?:^|\s|[：:])1[)）.\s、]", t):
            return True
        if re.search(r"(?:/home/|/Users/|/var/|/etc/|[A-Za-z]:\\)", t):
            return True
        if re.search(r"[：:]", t) and len(t) > 22:
            return True
        if len(t) > 34 and re.match(r"^(?:请帮我|麻烦帮我|帮我|请在这台|请在|请|执行)", t):
            return True
        return False

    @staticmethod
    def _sanitize_fallback_title(raw: str, max_len: int = 26) -> str:
        """Derive a clean concise session title from a raw user or automation prompt."""
        text = clean_display_content(raw or "")
        if not text:
            return ""
        # Strip parenthesized or bare URLs before taking the leading clause
        text = re.sub(r"[（(]\s*https?://[^）)\s]*[）)]?", "", text, flags=re.IGNORECASE)
        text = re.sub(r"https?://\S+", "", text, flags=re.IGNORECASE)
        # Prefer first non-empty line, then collapse whitespace
        first_line = next((ln.strip() for ln in text.splitlines() if ln.strip()), "")
        text = re.sub(r"\s+", " ", first_line).strip()
        # Strip common leading filler politeness/command boilerplate for cleaner titles
        text = re.sub(r"^(?:请帮我|麻烦帮我|帮我|请在这台\s*|请在|请)", "", text).strip()
        if not text:
            text = re.sub(r"\s+", " ", first_line).strip()
        # When an instruction prompt uses "任务概述：1) 步骤..." or "标题: /path/...",
        # keep the concise summary prefix before the colon.
        colon_match = re.search(r"[：:]", text)
        if colon_match:
            prefix = text[: colon_match.start()].strip()
            suffix = text[colon_match.end() :].strip()
            if len(prefix) >= 5 and (
                not suffix
                or re.match(r"^(?:1[)）.\s、]|（1）|\(1\)|/|~|[A-Za-z]:\\)", suffix)
                or len(suffix) >= 10
            ):
                text = prefix
        # Stop at sentence break if already descriptive enough (>= 8 chars)
        clause = re.split(r"[。！？!?；;]", text, maxsplit=1)[0].strip()
        if len(clause) >= 8:
            text = clause
        # Trim dangling open brackets or trailing punctuation
        text = text.rstrip("（(【[「『《<：:,，、- ")
        if len(text) > max_len:
            text = text[:max_len].rstrip("（(【[「『《<：:,，、- ") + "…"
        return text

    def _extract_fallback_title_sync(self, cid: str) -> str | None:
        tpath = self.get_compact_transcript_path(cid)
        if not tpath.exists():
            return None
        thinking_question: str | None = None
        try:
            with open(tpath, "r", encoding="utf-8", errors="ignore") as f:
                for idx, line in enumerate(f):
                    if idx >= 80:
                        break
                    if not line.strip():
                        continue
                    try:
                        obj = json.loads(line)
                    except Exception:
                        continue
                    if obj.get("source") == "USER_EXPLICIT" or obj.get("type") == "USER_INPUT":
                        clean = self._sanitize_fallback_title(str(obj.get("content", "")))
                        if clean:
                            return clean
                    if not thinking_question and obj.get("type") == "PLANNER_RESPONSE":
                        thinking = str(obj.get("thinking", ""))
                        m = re.search(r'The user\'s question,\s*["“]([^"”]+)["”]', thinking)
                        if m:
                            thinking_question = m.group(1).strip()
            if thinking_question:
                return self._sanitize_fallback_title(thinking_question)
        except OSError:
            pass
        return None

    def _read_transcript_tail_status_sync(self, session_id: str) -> bool:
        tpath = self.get_compact_transcript_path(session_id)
        if not tpath.exists():
            return False
        try:
            size = tpath.stat().st_size
            read_from = max(0, size - 16384)
            with open(tpath, "rb") as f:
                f.seek(read_from)
                raw = f.read()
            text = raw.decode("utf-8", errors="replace")
            lines = text.splitlines()
            if read_from > 0 and lines:
                lines = lines[1:]
            for line_str in reversed(lines[-15:]):
                stripped = line_str.strip()
                if not stripped:
                    continue
                try:
                    obj = json.loads(stripped)
                except Exception:
                    continue
                msg_type = obj.get("type")
                if msg_type in ("USER_INPUT", "USER_EXPLICIT"):
                    return True
                status_val = obj.get("status")
                if status_val == "IN_PROGRESS":
                    return True
                if status_val in ("DONE", "ERROR"):
                    return False
        except OSError:
            pass
        return False

    def _is_session_running_sync(self, session_id: str) -> bool:
        sid = self.validate_session_id(session_id)
        if self.is_managed_process_running(sid):
            return True

        conn = self._connect_ro()
        if conn is not None:
            try:
                cur = conn.cursor()
                cols = [c[1] for c in cur.execute("PRAGMA table_info(conversation_summaries)").fetchall()]
                if cols:
                    id_col = "conversation_id" if "conversation_id" in cols else "id"
                    fields: list[str] = []
                    if "status" in cols:
                        fields.append("status")
                    if "not_fully_idle" in cols:
                        fields.append("not_fully_idle")
                    if fields:
                        row = cur.execute(
                            f"SELECT {', '.join(fields)} FROM conversation_summaries WHERE {id_col} = ?",
                            (sid,),
                        ).fetchone()
                        if row:
                            status_val = row[fields.index("status")] if "status" in fields else ""
                            idle_val = row[fields.index("not_fully_idle")] if "not_fully_idle" in fields else 0
                            if status_val == "CASCADE_RUN_STATUS_RUNNING" or idle_val == 1:
                                return True
                            if status_val == "CASCADE_RUN_STATUS_IDLE" and idle_val == 0:
                                return False
            except Exception as exc:
                logger.debug("Read-only running state lookup failed for %s: %s", sid, exc)
            finally:
                conn.close()

        return self._read_transcript_tail_status_sync(sid)

    def _query_raw_conversation_rows_sync(
        self,
    ) -> tuple[list[tuple[Any, ...]], dict[str, str], dict[str, str]] | None:
        conn = self._connect_ro()
        if conn is None:
            return None

        try:
            cur = conn.cursor()
            tables = {
                t[0] for t in cur.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()
            }
            if "conversation_summaries" not in tables:
                return [], {}, {}

            convo_to_project: dict[str, str] = {}
            if "conversations_fts" in tables:
                try:
                    fts_rows = cur.execute(
                        "SELECT DISTINCT conversation_id, project FROM conversations_fts "
                        "WHERE project IS NOT NULL AND project != ''"
                    ).fetchall()
                    for f_cid, f_proj in fts_rows:
                        if f_cid and f_proj:
                            convo_to_project[str(f_cid)] = str(f_proj).strip()
                except Exception as exc:
                    logger.debug("Reading conversations_fts failed: %s", exc)

            cols = [c[1] for c in cur.execute("PRAGMA table_info(conversation_summaries)").fetchall()]
            id_col = "conversation_id" if "conversation_id" in cols else "id"
            time_col = "last_modified_time" if "last_modified_time" in cols else ("updated_at" if "updated_at" in cols else "rowid")

            pid_to_project: dict[str, str] = {}
            if "project_id" in cols:
                try:
                    p_rows = cur.execute(
                        f"SELECT {id_col}, project_id FROM conversation_summaries "
                        "WHERE project_id IS NOT NULL AND project_id != '' "
                        "AND project_id != 'outside-of-project' "
                        "AND project_id != 'default-cli-project'"
                    ).fetchall()
                    for p_cid, p_pid in p_rows:
                        if p_cid in convo_to_project and p_pid not in pid_to_project:
                            pid_to_project[str(p_pid)] = convo_to_project[str(p_cid)]
                except Exception:
                    pass

            where_clauses: list[str] = []
            if "parent_conversation_id" in cols:
                where_clauses.append("(parent_conversation_id IS NULL OR parent_conversation_id = '')")
            if "nesting_depth" in cols:
                where_clauses.append("(nesting_depth IS NULL OR nesting_depth = 0)")
            if "agent_name" in cols:
                where_clauses.append("(agent_name IS NULL OR agent_name = '')")
            where_sql = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""

            select_cols = [
                id_col,
                "title" if "title" in cols else "''",
                "preview" if "preview" in cols else "''",
                "workspace_uris" if "workspace_uris" in cols else "''",
                time_col,
                "project_id" if "project_id" in cols else "''",
                "status" if "status" in cols else "''",
                "not_fully_idle" if "not_fully_idle" in cols else "0",
            ]
            query = (
                f"SELECT {', '.join(select_cols)} FROM conversation_summaries "
                f"{where_sql} ORDER BY {time_col} DESC"
            )
            rows = cur.execute(query).fetchall()
            return rows, convo_to_project, pid_to_project
        finally:
            conn.close()

    def _is_hidden_side_branch(self, session_id: str) -> bool:
        return False

    def _build_session_metadata(
        self,
        row: tuple[Any, ...],
        convo_to_project: dict[str, str],
        pid_to_project: dict[str, str],
    ) -> dict[str, Any] | None:
        cid, title, preview, ws_uris, mod_time, pid, status_val, idle_val = row
        if not cid:
            return None
        cid_str = str(cid)
        brain_subdir = self.brain_dir / cid_str
        if not brain_subdir.exists():
            return None

        display_title = str(title).strip() if title else ""
        if display_title and self._needs_title_sanitization(display_title):
            cleaned_title = self._sanitize_fallback_title(display_title)
            if cleaned_title:
                display_title = cleaned_title
        if not display_title:
            fallback = self._extract_fallback_title_sync(cid_str)
            if fallback:
                display_title = fallback
            elif preview and str(preview).strip():
                display_title = self._sanitize_fallback_title(str(preview).strip()) or "新任务"
            else:
                display_title = "新任务"

        raw_preview = str(preview or "").strip()
        if (
            self._is_hidden_side_branch(cid_str)
            or "汇报给主代理" in display_title
            or "[SIDE QUESTION (/btw)" in display_title
            or "[SIDE QUESTION (/btw)" in raw_preview
        ):
            return None

        fallback_name, proj_path = parse_project_name_and_path(ws_uris)
        is_default_home_ws = False
        if proj_path:
            try:
                is_default_home_ws = (
                    Path(os.path.expanduser(proj_path)).resolve() == self.default_workspace.resolve()
                )
            except Exception:
                is_default_home_ws = False
        if is_default_home_ws:
            fallback_name = None

        pid_str = str(pid or "").strip()
        final_project: str | None = None
        if cid_str in convo_to_project:
            final_project = convo_to_project[cid_str]
        elif pid_str and pid_str not in ("outside-of-project", "default-cli-project") and pid_str in pid_to_project:
            final_project = pid_to_project[pid_str]
        elif fallback_name:
            final_project = fallback_name

        if final_project and final_project.strip().lower() in _NON_PROJECT_DIRS:
            final_project = (
                fallback_name
                if fallback_name and fallback_name.strip().lower() not in _NON_PROJECT_DIRS
                else None
            )

        ws_root_id = ""
        if proj_path:
            ws_root_id = self.registry.register_workspace(proj_path) or ""
        for extra_path in parse_all_workspace_paths(ws_uris):
            rid = self.registry.register_workspace(extra_path)
            if not ws_root_id and rid:
                ws_root_id = rid

        raw_mod_str = str(mod_time or "")
        time_str = raw_mod_str.split("T")[0].split(" ")[0] if raw_mod_str else ""
        return {
            "cid": cid_str,
            "display_title": display_title,
            "preview": str(preview or ""),
            "final_project": final_project,
            "proj_path": proj_path,
            "ws_root_id": ws_root_id or "scratch",
            "raw_mod_str": raw_mod_str,
            "time_str": time_str,
            "status_val": status_val,
            "idle_val": idle_val,
        }

    def _get_session_tree_sync(self, engine_alive: bool) -> SessionTreeResponse:
        queried = self._query_raw_conversation_rows_sync()
        if queried is None:
            return SessionTreeResponse(engine_alive=engine_alive)
        rows, convo_to_project, pid_to_project = queried

        ann_map = self._read_annotations_map_sync()
        archived_ids = self._compute_effective_archived_ids(ann_map)

        pinned_cids = self.get_pinned_session_ids()
        pinned_order = self.get_pinned_order()
        pinned_rank = {cid: idx for idx, cid in enumerate(pinned_order)}
        projects_dict: dict[str, list[SessionSummary]] = {}
        project_latest_time: dict[str, str] = {}
        general_sessions: list[SessionSummary] = []
        running_session_ids: list[str] = []
        archived_count = 0

        for r in rows:
            meta = self._build_session_metadata(r, convo_to_project, pid_to_project)
            if meta is None:
                continue
            cid_str = str(meta["cid"])
            if cid_str in archived_ids:
                archived_count += 1
                continue

            is_running = bool(
                self.is_managed_process_running(cid_str)
                or meta["status_val"] == "CASCADE_RUN_STATUS_RUNNING"
                or meta["idle_val"] == 1
            )
            if is_running:
                running_session_ids.append(cid_str)

            is_pinned = cid_str in pinned_cids
            ann_title = ann_map.get(cid_str, {}).get("title")
            effective_title = str(ann_title).strip() if isinstance(ann_title, str) and ann_title.strip() else str(meta["display_title"])
            summary = SessionSummary(
                id=cid_str,
                title=effective_title,
                preview=str(meta["preview"]),
                updated_at=str(meta["time_str"]),
                last_modified=str(meta["raw_mod_str"]),
                is_pinned=is_pinned,
                is_running=is_running,
                workspace_path=str(meta["proj_path"] or self.default_workspace),
                root_id=str(meta["ws_root_id"]),
            )

            final_project = meta["final_project"]
            if final_project:
                projects_dict.setdefault(str(final_project), []).append(summary)
                if not is_pinned and final_project not in project_latest_time:
                    project_latest_time[str(final_project)] = str(meta["raw_mod_str"])
            else:
                general_sessions.append(summary)

        def _pin_sort_key(s: SessionSummary) -> tuple[int, int]:
            if s.is_pinned:
                return (0, pinned_rank.get(s.id, 10**6))
            return (1, 0)

        for proj_name, items in projects_dict.items():
            items.sort(key=_pin_sort_key)
            if proj_name not in project_latest_time and items:
                project_latest_time[proj_name] = items[0].updated_at

        general_sessions.sort(key=_pin_sort_key)

        sorted_names = sorted(
            projects_dict.keys(),
            key=lambda p: project_latest_time.get(p, ""),
            reverse=True,
        )
        ordered_projects = {p: projects_dict[p] for p in sorted_names}

        return SessionTreeResponse(
            projects=ordered_projects,
            general_sessions=general_sessions,
            engine_alive=engine_alive,
            running_session_ids=running_session_ids,
            archived_count=archived_count,
        )

    def _get_session_messages_sync(
        self,
        session_id: str,
        before_step: int | None = None,
        limit: int = 60,
        include_step: int | None = None,
    ) -> SessionMessagesResponse:
        sid = self.validate_session_id(session_id)
        tpath = self.get_transcript_path(sid)
        is_running = self._is_session_running_sync(sid)

        auth_max_step = self.read_authoritative_max_step_index_sync(sid)
        _, all_steps = read_active_transcript_steps(tpath, max_step_index=auth_max_step)

        existing_error_steps = {
            s.step_index
            for s in all_steps
            if s.msg_type == "ERROR_MESSAGE" or s.status.upper() == "ERROR"
        }
        max_existing_step = max((s.step_index for s in all_steps), default=-1)
        supp_steps = self.read_supplemental_error_steps_sync(
            sid,
            existing_error_steps=existing_error_steps,
            max_existing_step=max_existing_step,
        )
        if auth_max_step is not None:
            supp_steps = [s for s in supp_steps if s.step_index <= auth_max_step]

        merged = all_steps + supp_steps
        merged.sort(key=lambda s: s.step_index)
        active_model = ""
        for step in reversed(merged):
            if step.model:
                active_model = step.model
                break
        active_model = self.resolve_active_model_sync(sid, fallback_model=active_model)

        if before_step is not None:
            merged = [s for s in merged if s.step_index < before_step]

        has_more = False
        if limit > 0 and len(merged) > limit:
            if before_step is None and include_step is not None:
                target_pos = next((idx for idx, s in enumerate(merged) if s.step_index >= include_step), None)
                if target_pos is not None and target_pos < len(merged) - limit:
                    start_pos = max(0, target_pos - 10)
                    max_window = 500
                    if len(merged) - start_pos > max_window:
                        start_pos = max(0, min(target_pos - 10, len(merged) - max_window))
                        sliced = merged[start_pos : start_pos + max_window]
                    else:
                        sliced = merged[start_pos:]
                    has_more = start_pos > 0
                else:
                    has_more = True
                    sliced = merged[-limit:]
            else:
                has_more = True
                sliced = merged[-limit:]
        else:
            sliced = merged
        next_before = sliced[0].step_index if (has_more and sliced) else None

        return SessionMessagesResponse(
            session_id=sid,
            messages=sliced,
            has_more=has_more,
            next_before_step=next_before,
            is_running=is_running,
            active_model=active_model,
        )

    @staticmethod
    def _extract_search_snippet(text: str, q_lower: str, radius: int = 56) -> str:
        collapsed = " ".join(text.split())
        if not collapsed:
            return ""
        idx = collapsed.lower().find(q_lower)
        if idx < 0:
            return collapsed[: radius * 2] + ("…" if len(collapsed) > radius * 2 else "")
        start = max(0, idx - radius)
        end = min(len(collapsed), idx + len(q_lower) + radius)
        prefix = "…" if start > 0 else ""
        suffix = "…" if end < len(collapsed) else ""
        return f"{prefix}{collapsed[start:end]}{suffix}"

    def _scan_transcript_for_query(
        self,
        tpath: Path,
        q_lower: str,
        *,
        max_hits: int,
        max_step_index: int | None = None,
    ) -> list[tuple[TranscriptStep, str, str]]:
        """Scan active-branch transcript steps for query matches, returning newest hits first."""
        if not tpath.exists() or not tpath.is_file():
            return []
        try:
            raw_bytes = tpath.read_bytes()
        except OSError:
            return []

        if q_lower.isascii():
            if q_lower.encode("ascii") not in raw_bytes.lower():
                return []
        else:
            raw_lower = raw_bytes.decode("utf-8", errors="replace").lower()
            escaped_q = json.dumps(q_lower, ensure_ascii=True)[1:-1].lower()
            if q_lower not in raw_lower and escaped_q not in raw_lower:
                return []

        _, active_steps = read_active_transcript_steps(
            tpath,
            max_step_index=max_step_index,
            raw_bytes=raw_bytes,
        )
        matches: list[tuple[TranscriptStep, str, str]] = []
        for step in active_steps:
            cleaned_content = clean_display_content(step.content)
            if cleaned_content and q_lower in cleaned_content.lower():
                matches.append((step, "content", self._extract_search_snippet(cleaned_content, q_lower)))
                continue
            if step.thinking and q_lower in step.thinking.lower():
                matches.append((step, "thinking", self._extract_search_snippet(step.thinking, q_lower)))
                continue
            tool_blob = " ".join(
                f"{tc.name} {json.dumps(tc.args, ensure_ascii=False)}"
                for tc in step.tool_calls
            )
            if tool_blob and q_lower in tool_blob.lower():
                matches.append((step, "tool", self._extract_search_snippet(tool_blob, q_lower)))
        matches.reverse()
        return matches[:max_hits]

    def _search_sessions_sync(
        self,
        query: str,
        limit: int = 30,
        include_archived: bool = False,
        session_id: str | None = None,
    ) -> SessionSearchResponse:
        q_clean = query.strip()
        if not q_clean:
            return SessionSearchResponse(query=q_clean)
        q_lower = q_clean.lower()

        ann_map = self._read_annotations_map_sync()
        archived_ids = self._compute_effective_archived_ids(ann_map)

        meta_by_sid: dict[str, dict[str, Any]] = {}
        ordered_sids: list[str] = []
        queried = self._query_raw_conversation_rows_sync()
        if queried is not None:
            rows, convo_to_project, pid_to_project = queried
            for r in rows:
                meta = self._build_session_metadata(r, convo_to_project, pid_to_project)
                if meta is None:
                    continue
                cid_str = str(meta["cid"])
                ann_title = ann_map.get(cid_str, {}).get("title")
                if isinstance(ann_title, str) and ann_title.strip():
                    meta["display_title"] = ann_title.strip()
                meta_by_sid[cid_str] = meta
                ordered_sids.append(cid_str)

        if session_id is not None:
            sid = self.validate_session_id(session_id)
            meta = meta_by_sid.get(sid)
            title = str(meta["display_title"]) if meta else f"会话 {sid[:8]}"
            proj = str(meta["final_project"] or "") if meta else ""
            updated_at = str(meta["raw_mod_str"] or meta["time_str"] or "") if meta else ""
            ws_path = str(meta["proj_path"] or self.default_workspace) if meta else str(self.default_workspace)
            ws_root = str(meta["ws_root_id"] or "scratch") if meta else "scratch"
            tpath = self.get_transcript_path(sid)
            auth_max = self.read_authoritative_max_step_index_sync(sid)
            hits = [
                SessionSearchHit(
                    session_id=sid,
                    session_title=title,
                    project_name=proj,
                    is_archived=sid in archived_ids,
                    step_index=step.step_index,
                    source=step.source,
                    match_field=field,
                    snippet=snippet,
                    timestamp=step.timestamp,
                    updated_at=updated_at,
                    workspace_path=ws_path,
                    root_id=ws_root,
                )
                for step, field, snippet in self._scan_transcript_for_query(
                    tpath,
                    q_lower,
                    max_hits=limit,
                    max_step_index=auth_max,
                )
            ]
            return SessionSearchResponse(
                query=q_clean,
                hits=hits,
                searched_sessions=1 if tpath.exists() else 0,
                truncated=len(hits) >= limit,
            )

        if not ordered_sids and self.brain_dir.exists():
            for child in sorted(self.brain_dir.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True):
                if child.is_dir() and _SESSION_ID_RE.match(child.name):
                    ordered_sids.append(child.name)

        hits: list[SessionSearchHit] = []
        searched = 0
        truncated = False
        deadline = time.monotonic() + 4.0

        for sid in ordered_sids:
            is_arch = sid in archived_ids
            if is_arch and not include_archived:
                continue
            if time.monotonic() > deadline or len(hits) >= limit:
                truncated = True
                break
            searched += 1
            meta = meta_by_sid.get(sid)
            title = str(meta["display_title"]) if meta else f"会话 {sid[:8]}"
            proj = str(meta["final_project"] or "") if meta else ""
            preview = str(meta["preview"] or "") if meta else ""
            updated_at = str(meta["raw_mod_str"] or meta["time_str"] or "") if meta else ""
            ws_path = str(meta["proj_path"] or self.default_workspace) if meta else str(self.default_workspace)
            ws_root = str(meta["ws_root_id"] or "scratch") if meta else "scratch"

            tpath = self.get_transcript_path(sid)
            remaining = max(1, limit - len(hits))
            step_matches = self._scan_transcript_for_query(tpath, q_lower, max_hits=min(2, remaining))
            if step_matches:
                for step, field, snippet in step_matches:
                    hits.append(
                        SessionSearchHit(
                            session_id=sid,
                            session_title=title,
                            project_name=proj,
                            is_archived=is_arch,
                            step_index=step.step_index,
                            source=step.source,
                            match_field=field,
                            snippet=snippet,
                            timestamp=step.timestamp,
                            updated_at=updated_at,
                            workspace_path=ws_path,
                            root_id=ws_root,
                        )
                    )
            elif q_lower in title.lower() or (proj and q_lower in proj.lower()) or (preview and q_lower in preview.lower()):
                snippet_src = preview if preview and q_lower in preview.lower() else title
                hits.append(
                    SessionSearchHit(
                        session_id=sid,
                        session_title=title,
                        project_name=proj,
                        is_archived=is_arch,
                        step_index=None,
                        source="SESSION",
                        match_field="title",
                        snippet=self._extract_search_snippet(snippet_src, q_lower),
                        timestamp=updated_at,
                        updated_at=updated_at,
                        workspace_path=ws_path,
                        root_id=ws_root,
                    )
                )

        return SessionSearchResponse(
            query=q_clean,
            hits=hits[:limit],
            searched_sessions=searched,
            truncated=truncated,
        )

    def _purge_session_files_sync(self, session_id: str) -> None:
        sid = self.validate_session_id(session_id)
        target_dir = (self.brain_dir / sid).resolve()
        if target_dir.exists() and target_dir.is_relative_to(self.brain_dir.resolve()):
            shutil.rmtree(target_dir, ignore_errors=True)
        ann_file = (self.annotations_dir / f"{sid}.pbtxt").resolve()
        if ann_file.exists() and ann_file.is_relative_to(self.annotations_dir.resolve()):
            try:
                ann_file.unlink()
            except OSError:
                pass
        convo_db = self.get_conversation_db_path(sid)
        if convo_db.exists():
            try:
                convo_db.unlink()
            except OSError:
                pass
        archived = self._load_archived_ids()
        if sid in archived:
            archived.discard(sid)
            self._save_archived_ids(archived)

    def _archive_session_sync(self, session_id: str, purge_disk: bool = False) -> DeleteSessionResponse:
        sid = self.validate_session_id(session_id)
        if purge_disk:
            self._purge_session_files_sync(sid)
            return DeleteSessionResponse(
                ok=True,
                session_id=sid,
                archived=False,
                message="已永久删除会话",
            )

        self._update_annotation_archived_sync(sid, True)
        archived = self._load_archived_ids()
        archived.add(sid)
        self._save_archived_ids(archived)

        return DeleteSessionResponse(
            ok=True,
            session_id=sid,
            archived=True,
            message="已归档会话",
        )

    def _restore_session_sync(self, session_id: str) -> RestoreSessionResponse:
        sid = self.validate_session_id(session_id)
        self._update_annotation_archived_sync(sid, False)
        archived = self._load_archived_ids()
        if sid in archived:
            archived.discard(sid)
            self._save_archived_ids(archived)
        return RestoreSessionResponse(
            ok=True,
            session_id=sid,
            archived=False,
            message="已召回会话",
        )

    def _list_archived_sessions_sync(self) -> ArchivedSessionsResponse:
        queried = self._query_raw_conversation_rows_sync()
        if queried is None:
            return ArchivedSessionsResponse(items=[])
        rows, convo_to_project, pid_to_project = queried

        ann_map = self._read_annotations_map_sync()
        archived_ids = self._compute_effective_archived_ids(ann_map)
        if not archived_ids:
            return ArchivedSessionsResponse(items=[])

        items: list[ArchivedSessionItem] = []
        for r in rows:
            meta = self._build_session_metadata(r, convo_to_project, pid_to_project)
            if meta is None:
                continue
            cid_str = str(meta["cid"])
            if cid_str not in archived_ids:
                continue
            ann_title = ann_map.get(cid_str, {}).get("title")
            effective_title = str(ann_title).strip() if isinstance(ann_title, str) and ann_title.strip() else str(meta["display_title"])
            items.append(
                ArchivedSessionItem(
                    id=cid_str,
                    title=effective_title,
                    preview=str(meta["preview"]),
                    project_name=str(meta["final_project"] or ""),
                    updated_at=str(meta["time_str"]),
                    last_modified=str(meta["raw_mod_str"]),
                    workspace_path=str(meta["proj_path"] or self.default_workspace),
                    root_id=str(meta["ws_root_id"]),
                )
            )
        return ArchivedSessionsResponse(items=items)

    async def get_session_tree(self) -> SessionTreeResponse:
        engine_alive = await self.is_engine_alive()
        return await asyncio.to_thread(self._get_session_tree_sync, engine_alive)

    async def list_archived_sessions(self) -> ArchivedSessionsResponse:
        return await asyncio.to_thread(self._list_archived_sessions_sync)

    async def restore_session(self, session_id: str) -> RestoreSessionResponse:
        return await asyncio.to_thread(self._restore_session_sync, session_id)

    async def is_session_running(self, session_id: str) -> bool:
        return await asyncio.to_thread(self._is_session_running_sync, session_id)

    async def get_session_messages(
        self,
        session_id: str,
        before_step: int | None = None,
        limit: int = 60,
        include_step: int | None = None,
    ) -> SessionMessagesResponse:
        resp = await asyncio.to_thread(
            self._get_session_messages_sync,
            session_id,
            before_step,
            limit,
            include_step,
        )
        resp.supports_tool_approval = self.supports_tool_approval
        resp.supports_rewind = self.supports_rewind
        if before_step is None and self.supports_tool_approval:
            try:
                resp.pending_approvals = await self.get_pending_approvals(session_id)
            except Exception:
                resp.pending_approvals = []
        if before_step is None:
            try:
                resp.context_window = await self.get_context_window(session_id)
            except Exception:
                resp.context_window = None
        return resp

    async def search_sessions(
        self,
        query: str,
        limit: int = 30,
        include_archived: bool = False,
        session_id: str | None = None,
    ) -> SessionSearchResponse:
        return await asyncio.to_thread(
            self._search_sessions_sync,
            query,
            limit,
            include_archived,
            session_id,
        )

    async def get_context_window(self, session_id: str) -> ContextWindowUsage | None:
        """Return latest context window usage and breakdown for a session, if available."""
        return None

    async def get_revert_preview(self, session_id: str, step_index: int) -> RevertPreviewResponse:
        """Preview files that would be reverted when rewinding a session to step_index."""
        return RevertPreviewResponse(
            ok=False,
            supported=False,
            session_id=session_id,
            step_index=step_index,
            message="当前节点运行模式暂不支持对话回退",
        )

    async def fork_session(self, session_id: str) -> ForkSessionResponse:
        sid = self.validate_session_id(session_id)
        return ForkSessionResponse(
            ok=False,
            session_id=sid,
            message="当前节点引擎不支持原生分叉 (Fork)",
        )

    async def revert_to_step(
        self,
        session_id: str,
        step_index: int,
        conversation_only: bool = True,
    ) -> RevertSessionResponse:
        """Rewind a session back to step_index."""
        return RevertSessionResponse(
            ok=False,
            session_id=session_id,
            step_index=step_index,
            conversation_only=conversation_only,
            message="当前节点运行模式暂不支持对话回退",
        )

    async def get_extensions(self) -> NodeExtensionsResponse:
        """Return installed MCP servers, plugins, and skills on this node."""
        return NodeExtensionsResponse(engine=self.engine_type)

    async def toggle_mcp_server(self, server_name: str, enabled: bool) -> ActionAckResponse:
        return ActionAckResponse(ok=False, message="当前节点运行模式不支持远程切换 MCP 开关")

    async def refresh_mcp_servers(self) -> ActionAckResponse:
        return ActionAckResponse(ok=False, message="当前节点运行模式不支持远程刷新 MCP")

    async def start_remote_oauth(
        self,
        name: str,
        target_type: str = "auto",
        provider: str = "google",
    ) -> RemoteOAuthStartResponse:
        return RemoteOAuthStartResponse(ok=False, message="当前节点运行模式不支持远程 OAuth 授权")

    async def complete_remote_oauth(
        self,
        name: str,
        target_type: str,
        code_or_url: str,
        state: str = "",
    ) -> ActionAckResponse:
        return ActionAckResponse(ok=False, message="当前节点运行模式不支持远程 OAuth 授权")

    async def relay_local_oauth_callback(self, callback_url: str) -> ActionAckResponse:
        """Relay a browser-captured localhost OAuth callback URL to the local CLI listener."""
        from urllib.parse import parse_qs, urlparse, urlunparse
        import httpx

        raw = (callback_url or "").strip()
        if not raw:
            return ActionAckResponse(ok=False, message="请先粘贴浏览器地址栏的回调链接")

        parsed = urlparse(raw)
        qs = parse_qs(parsed.query)
        if (
            parsed.scheme != "http"
            or parsed.hostname not in ("127.0.0.1", "localhost")
            or parsed.port is None
            or not (1024 <= parsed.port <= 65535)
            or not (qs.get("code") or qs.get("error"))
        ):
            return ActionAckResponse(
                ok=False,
                message="回调链接格式无效，请粘贴完整的 http://localhost:<端口>/...?code=... 链接",
            )

        local_url = urlunparse(
            (
                "http",
                f"127.0.0.1:{parsed.port}",
                parsed.path or "/",
                parsed.params,
                parsed.query,
                "",
            )
        )
        try:
            async with httpx.AsyncClient(timeout=12.0, follow_redirects=False) as client:
                resp = await client.get(local_url)
            if 200 <= resp.status_code < 400:
                return ActionAckResponse(ok=True, message="已将官方 OAuth 回调安全转发给本机 CLI，登录完成")
            return ActionAckResponse(
                ok=False,
                message=f"本机回调监听返回状态 {resp.status_code}，请确认终端中的 agy 登录仍在等待回调",
            )
        except Exception as exc:
            return ActionAckResponse(ok=False, message=f"转发回调失败（请确认 agy 正在等待登录回调）: {exc}")

    async def restart_engine_app(self) -> ActionAckResponse:
        """Restart the local desktop IDE engine if applicable."""
        return ActionAckResponse(ok=True, message="当前为 CLI 引擎，无需重启桌面端，刷新配额即可生效")

    def _get_account_oauth_manager(self):
        mgr = getattr(self, "_account_oauth_mgr", None)
        if mgr is None:
            from agy_hub.agent.account_oauth import AccountOAuthManager

            mgr = AccountOAuthManager(
                cwd=self.default_workspace,
                platform_name=self.platform_name,
            )
            self._account_oauth_mgr = mgr
        return mgr

    async def start_account_oauth_switch(self) -> RemoteOAuthStartResponse:
        return await self._get_account_oauth_manager().start_switch()

    async def complete_account_oauth_switch(
        self,
        code_or_url: str,
        *,
        auto_restart_engine: bool = True,
    ) -> ActionAckResponse:
        restart_cb = (
            self.restart_engine_app
            if (auto_restart_engine and self.engine_type == "ide")
            else None
        )
        return await self._get_account_oauth_manager().complete_switch(
            code_or_url,
            on_restart_engine=restart_cb,
        )

    async def get_pending_approvals(self, session_id: str) -> list[ToolApprovalItem]:
        """List currently pending interactive tool approvals for a session."""
        return []

    async def resolve_approval(
        self,
        session_id: str,
        decision: ApprovalDecisionRequest,
    ) -> ApprovalDecisionResponse:
        """Submit an allow/deny decision for a pending tool approval step."""
        return ApprovalDecisionResponse(
            ok=False,
            session_id=session_id,
            step_index=decision.step_index,
            decision=decision.decision,
            message="当前节点运行模式不支持交互式工具审批",
        )

    async def archive_session(self, session_id: str, purge_disk: bool = False) -> DeleteSessionResponse:
        return await asyncio.to_thread(self._archive_session_sync, session_id, purge_disk)

    async def aclose(self) -> None:
        """Optional async cleanup hook for subclasses."""
        mgr = getattr(self, "_account_oauth_mgr", None)
        if mgr is not None and hasattr(mgr, "aclose"):
            try:
                await mgr.aclose()
            except Exception:
                pass
        return None

    @abstractmethod
    async def is_engine_alive(self) -> bool:
        """Check whether the underlying Antigravity engine is available."""

    async def get_engine_health_detail(self) -> tuple[bool, str, str]:
        """Return (engine_alive, engine_status, engine_message)."""
        alive = await self.is_engine_alive()
        return alive, ("ok" if alive else "offline"), ""

    async def ensure_engine_started(self, *, wait_ready: bool = False, reason: str = "startup") -> bool:
        """Best-effort hook to ensure the backing engine is started when supported."""
        return await self.is_engine_alive()

    @abstractmethod
    async def send_message(
        self,
        session_id: str,
        content: str,
        model: str | None = None,
        workspace_path: str | None = None,
        mode: str | None = None,
        effort: str | None = None,
        execution_model: str | None = None,
    ) -> ActionAckResponse:
        """Dispatch a user message to an existing session."""

    @abstractmethod
    async def create_session(
        self,
        content: str,
        model: str | None = None,
        mode: str = "auto",
        workspace_path: str | None = None,
        effort: str | None = None,
        execution_model: str | None = None,
    ) -> CreateSessionResponse:
        """Create and start a new session."""

    @abstractmethod
    async def stop_session(self, session_id: str) -> ActionAckResponse:
        """Interrupt a running session."""

    @abstractmethod
    async def fetch_quota(self, force: bool = False) -> QuotaResponse:
        """Retrieve current model quota summary."""

    def resolve_model_id_by_enum(self, model_enum: int | None) -> str:
        """Override in subclasses that map numeric MODEL_PLACEHOLDER enums to model IDs."""
        return ""

    def resolve_orchestrator_model_id(self, plan_enum: int | None, fallback_model: str = "") -> str:
        """Map dual-model Orchestrator (plan_enum + exec_enum) back to its Orchestrator modelId."""
        primary_hint = self.resolve_model_id_by_enum(plan_enum) or fallback_model
        low = primary_hint.lower()
        if "neon" in low:
            return "gemini-pro-orchestrator-neon"
        if "carbon" in low:
            return "gemini-pro-orchestrator"
        if "argon" in low:
            return "gemini-pro-orchestrator-argon"
        return "gemini-pro-orchestrator-neon" if plan_enum == 1532 else (fallback_model or "gemini-pro-orchestrator")

    def resolve_active_model_sync(self, session_id: str, *, fallback_model: str = "") -> str:
        """Detect Orchestrator dual-model sessions from conversation DB, falling back to transcript model."""
        plan_enum, exec_enum = read_conversation_db_latest_user_models(
            self.get_conversation_db_path(session_id)
        )
        if exec_enum is not None:
            return self.resolve_orchestrator_model_id(plan_enum, fallback_model=fallback_model)
        if plan_enum is not None:
            mapped = self.resolve_model_id_by_enum(plan_enum)
            if mapped and "orchestrator" in mapped.lower():
                return mapped
            if not fallback_model and mapped:
                return mapped
        return fallback_model

    @staticmethod
    def infer_model_group(model_id: str, label: str = "") -> str:
        text = f"{model_id} {label}".lower()
        if "orchestrator" in text:
            return "Orchestrator"
        if "claude" in text or "sonnet" in text or "opus" in text:
            return "Claude"
        if "gpt" in text or "openai" in text:
            return "GPT"
        if "gemini" in text:
            return "Gemini"
        return "Other"

    @staticmethod
    def prettify_model_id(model_id: str) -> str:
        raw = model_id.strip()
        if not raw:
            return ""
        parts = raw.split("-")
        tier_map = {
            "xhigh": "XHigh",
            "high": "High",
            "medium": "Medium",
            "low": "Low",
            "thinking": "Thinking",
            "tiered": "Tiered",
        }
        badge_parts: list[str] = []
        name_parts: list[str] = []
        for idx, part in enumerate(parts):
            low = part.lower()
            if idx == len(parts) - 1 and low in tier_map:
                badge_parts.append(tier_map[low])
            elif low == "gpt":
                name_parts.append("GPT")
            elif low == "oss":
                name_parts.append("OSS")
            elif low.endswith("b") and low[:-1].isdigit():
                name_parts.append(low.upper())
            else:
                name_parts.append(part.capitalize())
        # Collapse numeric minor version like Claude Sonnet 5 5 -> 5.5
        collapsed: list[str] = []
        i = 0
        while i < len(name_parts):
            if (
                i + 1 < len(name_parts)
                and name_parts[i].isdigit()
                and name_parts[i + 1].isdigit()
                and len(name_parts[i + 1]) == 1
            ):
                collapsed.append(f"{name_parts[i]}.{name_parts[i + 1]}")
                i += 2
            else:
                collapsed.append(name_parts[i])
                i += 1
        title = " ".join(collapsed)
        if badge_parts:
            return f"{title} ({' '.join(badge_parts)})"
        return title

    def _scan_recent_transcript_models_sync(self, max_sessions: int = 20) -> list[str]:
        if not self.brain_dir.exists():
            return []
        candidates: list[tuple[float, Path]] = []
        try:
            for child in self.brain_dir.iterdir():
                if not child.is_dir():
                    continue
                tpath = child / ".system_generated" / "logs" / "transcript.jsonl"
                if not tpath.exists():
                    tpath = child / ".system_generated" / "logs" / "transcript_full.jsonl"
                if tpath.exists():
                    try:
                        candidates.append((tpath.stat().st_mtime, tpath))
                    except OSError:
                        continue
        except OSError:
            return []

        candidates.sort(key=lambda item: item[0], reverse=True)
        seen: list[str] = []
        seen_set: set[str] = set()
        for _, tpath in candidates[:max_sessions]:
            try:
                size = tpath.stat().st_size
                read_from = max(0, size - 32768)
                with open(tpath, "rb") as f:
                    f.seek(read_from)
                    raw = f.read()
                lines = raw.decode("utf-8", errors="replace").splitlines()
                if read_from > 0 and lines:
                    lines = lines[1:]
                for line in reversed(lines):
                    if '"model"' not in line:
                        continue
                    try:
                        obj = json.loads(line)
                    except Exception:
                        continue
                    m = str(obj.get("model", "") or "").strip()
                    if m and not m.upper().startswith("MODEL_PLACEHOLDER_") and m not in seen_set:
                        seen_set.add(m)
                        seen.append(m)
            except OSError:
                continue
        return seen

    async def fetch_models(self) -> ModelsResponse:
        """Fallback dynamic model catalog built from recent transcripts and default presets."""
        recent_ids = await asyncio.to_thread(self._scan_recent_transcript_models_sync)
        fallback_defaults = [
            ("gemini-4-neon-high", "Gemini 4 Neon (High)"),
            ("gemini-4-hydrogen-medium", "Gemini 4 Hydrogen (Medium)"),
            ("gemini-4-hydrogen-low", "Gemini 4 Hydrogen (Low)"),
            ("claude-sonnet-5-5-medium", "Claude Sonnet 5.5 (Medium)"),
            ("claude-opus-5-5-medium", "Claude Opus 5.5 (Medium)"),
            ("gemini-3.8-flash-high", "Gemini 3.8 Flash (High)"),
            ("gpt-oss-120b-medium", "GPT-OSS 120B (Medium)"),
        ]
        fallback_labels = dict(fallback_defaults)
        ordered_ids: list[str] = []
        for mid in recent_ids + [x[0] for x in fallback_defaults]:
            if mid and mid not in ordered_ids:
                ordered_ids.append(mid)

        options = [
            ModelOption(
                id=mid,
                label=fallback_labels.get(mid) or self.prettify_model_id(mid),
                group=self.infer_model_group(mid, fallback_labels.get(mid, "")),
                is_default=(idx == 0),
            )
            for idx, mid in enumerate(ordered_ids)
        ]
        return ModelsResponse(
            models=options,
            default_model=options[0].id if options else "",
            supports_mid_session_switch=True,
        )

    async def _build_btw_prompt_and_workspace(
        self,
        session_id: str,
        question: str,
        history: list[BtwHistoryItem] | None = None,
    ) -> tuple[str, str | None]:
        """Build a compact read-only side-question prompt from recent session context."""
        context_lines: list[str] = []
        ws_path: str | None = None
        clean_sid = (session_id or "").strip()
        if clean_sid and clean_sid != "_none":
            try:
                valid_sid = self.validate_session_id(clean_sid)
                msg_resp = await self.get_session_messages(valid_sid, limit=14)
                ws_path = msg_resp.workspace_path or None
                for step in msg_resp.messages[-8:]:
                    text = (step.content or "").strip()
                    if not text:
                        continue
                    speaker = "User" if (step.source == "USER_EXPLICIT" or step.msg_type == "USER_INPUT") else "Assistant"
                    snippet = text[:700] + ("..." if len(text) > 700 else "")
                    context_lines.append(f"[{speaker}] {snippet}")
            except Exception:
                pass

        parts = [
            "[SIDE QUESTION (/btw) — READ-ONLY CONTEXT]",
            "请仅基于当前会话背景与工作区信息，直接、简明地回答用户的顺便提问。",
            "严格要求：不要修改任何文件，不要执行破坏性命令，不需要冗长铺垫。",
        ]
        if ws_path:
            parts.append(f"当前工作区: {ws_path}")
        if context_lines:
            parts.append("\n[当前会话最近上下文]\n" + "\n".join(context_lines))
        if history:
            btw_lines: list[str] = []
            for item in history[-6:]:
                role = "User" if item.role.strip().lower() == "user" else "Assistant"
                c = (item.content or "").strip()
                if c:
                    btw_lines.append(f"[{role}] {c[:600]}")
            if btw_lines:
                parts.append("\n[本次 /btw 历史追问]\n" + "\n".join(btw_lines))

        parts.append(f"\n[用户顺便提问]\n{question.strip()}")
        return "\n".join(parts), ws_path

    async def ask_btw(
        self,
        session_id: str,
        question: str,
        *,
        model: str | None = None,
        history: list[BtwHistoryItem] | None = None,
        branch_id: str | None = None,
        async_mode: bool = False,
        timeout_seconds: float = 90.0,
    ) -> BtwQuestionResponse:
        """Run an isolated side question via a temporary fast session and purge it afterwards."""
        prompt, ws_path = await self._build_btw_prompt_and_workspace(session_id, question, history)
        chosen_model = (model or "").strip() or "gemini-3.8-flash-high"
        created = await self.create_session(
            content=prompt,
            model=chosen_model,
            mode="fast",
            workspace_path=ws_path,
        )
        if not created.ok or not created.session_id:
            return BtwQuestionResponse(
                ok=False,
                model=chosen_model,
                message=created.message or "创建旁路提问失败",
            )

        temp_sid = created.session_id
        try:
            deadline = time.monotonic() + timeout_seconds
            last_answer = ""
            saw_running = False
            while time.monotonic() < deadline:
                await asyncio.sleep(0.5)
                try:
                    msg_resp = await self.get_session_messages(temp_sid, limit=20)
                except Exception:
                    continue
                if msg_resp.is_running:
                    saw_running = True
                for step in reversed(msg_resp.messages):
                    is_user = step.source == "USER_EXPLICIT" or step.msg_type == "USER_INPUT"
                    if not is_user and (step.content or "").strip():
                        last_answer = step.content.strip()
                        break
                if last_answer and (not msg_resp.is_running or (saw_running and not msg_resp.is_running)):
                    return BtwQuestionResponse(ok=True, answer=last_answer, model=chosen_model)
            if last_answer:
                return BtwQuestionResponse(ok=True, answer=last_answer, model=chosen_model)
            return BtwQuestionResponse(
                ok=False,
                model=chosen_model,
                message="旁路提问超时，未获取到完整回答",
            )
        finally:
            try:
                await self.archive_session(temp_sid, purge_disk=True)
            except Exception as exc:
                logger.debug("Failed to purge temporary /btw session %s: %s", temp_sid, exc)

    async def list_btw_branches(self, session_id: str) -> BtwBranchListResponse:
        return BtwBranchListResponse(supports_native_branches=False, branches=[])

    async def get_btw_branch_messages(
        self,
        session_id: str,
        branch_id: str,
    ) -> BtwBranchMessagesResponse:
        return BtwBranchMessagesResponse(
            ok=False,
            branch_id=branch_id,
            message="当前节点不支持原生分支对话",
        )

    async def stop_btw_branch(
        self,
        session_id: str,
        branch_id: str,
    ) -> ActionAckResponse:
        return ActionAckResponse(ok=False, message="当前节点不支持停止原生分支")

    async def delete_btw_branch(
        self,
        session_id: str,
        branch_id: str,
    ) -> ActionAckResponse:
        return ActionAckResponse(ok=False, message="当前节点不支持删除原生分支")

    _FILE_LINK_RE = re.compile(r"file:///[^\s\)\]>\"'`]+", re.IGNORECASE)
    _PATH_ARG_KEYS = (
        "Path",
        "path",
        "TargetFile",
        "target_file",
        "FilePath",
        "file_path",
        "AbsolutePath",
        "absolute_path",
        "ScriptPath",
        "script_path",
    )

    async def collect_session_referenced_paths(self, session_id: str) -> set[str]:
        """Collect normalized absolute file paths referenced in the given session."""
        sid = self.validate_session_id(session_id)
        msg_resp = await self.get_session_messages(sid, limit=400)
        candidates: list[str] = []
        for step in msg_resp.messages:
            if step.content:
                for m in self._FILE_LINK_RE.finditer(step.content):
                    candidates.append(m.group(0))
            for tc in step.tool_calls:
                args = tc.args if isinstance(tc.args, dict) else {}
                for k in self._PATH_ARG_KEYS:
                    val = args.get(k)
                    if isinstance(val, str) and val.strip():
                        candidates.append(val.strip())

        resolved_norms: set[str] = set()
        for raw in candidates:
            try:
                cleaned = strip_file_uri(raw)
                if not cleaned:
                    continue
                p = Path(os.path.expanduser(cleaned))
                if not p.is_absolute():
                    continue
                resolved = p.resolve()
                resolved_norms.add(os.path.normcase(str(resolved)))
            except Exception:
                continue
        return resolved_norms
