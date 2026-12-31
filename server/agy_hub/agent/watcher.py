"""Per-connection session event hub and non-blocking incremental transcript watcher."""

from __future__ import annotations

import asyncio
import json
import logging
import os
import time
from dataclasses import dataclass, field
from pathlib import Path

from fastapi import WebSocket

from agy_hub.agent.providers.base import BaseEngineProvider, InvalidSessionIdError
from agy_hub.common.schemas import (
    ToolApprovalItem,
    TranscriptStep,
    WsEventApprovalsChanged,
    WsEventError,
    WsEventPong,
    WsEventSessionRewound,
    WsEventSessionStatus,
    WsEventStepUpsert,
)
from agy_hub.common.transcript import parse_transcript_line, read_active_transcript_steps

logger = logging.getLogger(__name__)


@dataclass
class _SessionWatchState:
    session_id: str
    subscribers: set[WebSocket] = field(default_factory=set)
    watched_path: Path | None = None
    byte_offset: int = 0
    last_step_index: int = -1
    last_running: bool | None = None
    last_conv_db_mtime_ns: int = -1
    last_conv_db_size: int = -1
    emitted_error_steps: set[int] = field(default_factory=set)
    emitted_error_sigs: set[str] = field(default_factory=set)
    last_approvals_sig: str = ""
    last_approval_check_at: float = 0.0
    task: asyncio.Task[None] | None = None


def _approvals_signature(approvals: list[ToolApprovalItem]) -> str:
    if not approvals:
        return ""
    return json.dumps(
        [a.model_dump(mode="json") for a in approvals],
        sort_keys=True,
        ensure_ascii=False,
    )


def _stat_file_sig(path: Path) -> tuple[int, int]:
    try:
        st = path.stat()
        return st.st_mtime_ns, st.st_size
    except OSError:
        return -1, -1


def _compute_complete_tail_offset_and_step(path: Path) -> tuple[int, int]:
    """Return (byte offset immediately after last complete newline, last seen step_index)."""
    if not path.exists() or not path.is_file():
        return 0, -1
    size = path.stat().st_size
    if size == 0:
        return 0, -1
    chunk_size = 65536
    pos = size
    tail_offset = 0
    last_step = -1
    with open(path, "rb") as f:
        while pos > 0:
            read_len = min(chunk_size, pos)
            pos -= read_len
            f.seek(pos)
            data = f.read(read_len)
            last_nl = data.rfind(b"\n")
            if last_nl != -1:
                tail_offset = pos + last_nl + 1
                prefix = data[:last_nl].decode("utf-8", errors="replace")
                for raw_line in reversed(prefix.splitlines()):
                    stripped = raw_line.strip()
                    if not stripped:
                        continue
                    try:
                        obj = json.loads(stripped)
                        if isinstance(obj, dict) and "step_index" in obj:
                            last_step = int(obj.get("step_index", -1) or -1)
                            break
                    except Exception:
                        continue
                break
    return tail_offset, last_step


def _compute_complete_tail_offset(path: Path) -> int:
    """Return byte offset immediately after the last complete newline."""
    offset, _ = _compute_complete_tail_offset_and_step(path)
    return offset


def _read_new_complete_steps(path: Path, offset: int) -> tuple[int, list[TranscriptStep]]:
    """Read newly appended complete JSONL lines from offset without holding any persistent file handle."""
    if not path.exists() or not path.is_file():
        return offset, []
    size = path.stat().st_size
    if size < offset:
        offset = 0
    if size <= offset:
        return offset, []

    with open(path, "rb") as f:
        f.seek(offset)
        chunk = f.read(size - offset)

    last_nl = chunk.rfind(b"\n")
    if last_nl == -1:
        # Incomplete line still being flushed; wait until newline arrives
        return offset, []

    complete_bytes = chunk[: last_nl + 1]
    new_offset = offset + len(complete_bytes)
    text = complete_bytes.decode("utf-8", errors="replace")
    steps: list[TranscriptStep] = []
    for line in text.splitlines():
        parsed = parse_transcript_line(line)
        if parsed is not None:
            steps.append(parsed)
    return new_offset, steps


def _read_steps_since_with_offset(path: Path, since_step: int) -> tuple[int, list[TranscriptStep]]:
    """Read active-branch JSONL steps from start of path and return (tail_offset, steps > since_step)."""
    new_offset, active_steps = read_active_transcript_steps(path)
    return new_offset, [s for s in active_steps if s.step_index > since_step]


def _read_steps_since(path: Path, since_step: int) -> list[TranscriptStep]:
    _, steps = _read_steps_since_with_offset(path, since_step)
    return steps


class SessionEventHub:
    """Manages per-session file watchers and routes events exclusively to subscribers."""

    def __init__(self, provider: BaseEngineProvider, poll_interval: float = 0.25) -> None:
        self.provider = provider
        self.poll_interval = poll_interval
        self._sessions: dict[str, _SessionWatchState] = {}
        self._session_locks: dict[str, asyncio.Lock] = {}
        self._ws_subscriptions: dict[WebSocket, set[str]] = {}

    def _lock_for_session(self, sid: str) -> asyncio.Lock:
        lock = self._session_locks.get(sid)
        if lock is None:
            lock = asyncio.Lock()
            self._session_locks[sid] = lock
        return lock

    async def subscribe(self, ws: WebSocket, session_id: str, since_step: int | None = None) -> None:
        try:
            sid = self.provider.validate_session_id(session_id)
        except InvalidSessionIdError as exc:
            await self._send_safe(ws, WsEventError(code="invalid_session_id", message=str(exc)).model_dump_json())
            return

        tpath = self.provider.get_transcript_path(sid)
        async with self._lock_for_session(sid):
            state = self._sessions.get(sid)
            if state is not None and (state.task is None or state.task.done()):
                # Recover from any dead/zombie watcher task
                self._sessions.pop(sid, None)
                state = None
            if state is None:
                if tpath.exists():
                    initial_offset, initial_step = await asyncio.to_thread(
                        _compute_complete_tail_offset_and_step, tpath
                    )
                    watched_path: Path | None = tpath
                else:
                    initial_offset, initial_step = 0, -1
                    watched_path = None
                conv_path = self.provider.get_conversation_db_path(sid)
                conv_mtime_ns, conv_size = await asyncio.to_thread(_stat_file_sig, conv_path)
                auth_max_init = await asyncio.to_thread(self.provider.read_authoritative_max_step_index_sync, sid)
                if auth_max_init is not None:
                    initial_step = min(initial_step, auth_max_init)
                init_errs = await asyncio.to_thread(self.provider.read_supplemental_error_steps_sync, sid)
                if auth_max_init is not None:
                    init_errs = [s for s in init_errs if s.step_index <= auth_max_init]
                emitted_error_steps = {s.step_index for s in init_errs}
                emitted_error_sigs = {f"{s.timestamp}|{s.content[:256]}" for s in init_errs}
                if emitted_error_steps:
                    initial_step = max(initial_step, max(emitted_error_steps))
                initial_running = await self.provider.is_session_running(sid)
                initial_approvals: list[ToolApprovalItem] = []
                initial_approvals_sig = ""
                initial_approval_check_at = 0.0
                if self.provider.supports_tool_approval:
                    try:
                        initial_approvals = await self.provider.get_pending_approvals(sid)
                    except Exception as exc:
                        logger.debug("Initial approval fetch failed for %s: %s", sid, exc)
                    initial_approvals_sig = _approvals_signature(initial_approvals)
                    initial_approval_check_at = time.monotonic()
                state = _SessionWatchState(
                    session_id=sid,
                    watched_path=watched_path,
                    byte_offset=initial_offset,
                    last_step_index=initial_step,
                    last_running=initial_running,
                    last_conv_db_mtime_ns=conv_mtime_ns,
                    last_conv_db_size=conv_size,
                    emitted_error_steps=emitted_error_steps,
                    emitted_error_sigs=emitted_error_sigs,
                    last_approvals_sig=initial_approvals_sig,
                    last_approval_check_at=initial_approval_check_at,
                )
                self._sessions[sid] = state
                state.task = asyncio.create_task(self._watch_session(sid))
                created_new = True
            else:
                created_new = False

            state.subscribers.add(ws)
            self._ws_subscriptions.setdefault(ws, set()).add(sid)

        if since_step is not None:
            auth_max_replay = await asyncio.to_thread(self.provider.read_authoritative_max_step_index_sync, sid)
            if auth_max_replay is not None and since_step > auth_max_replay:
                await self._send_safe(
                    ws,
                    WsEventSessionRewound(
                        session_id=sid,
                        max_step_index=auth_max_replay,
                    ).model_dump_json(),
                )
            else:
                raw_replay = await asyncio.to_thread(_read_steps_since, tpath, since_step)
                replay_map: dict[int, TranscriptStep] = {}
                for step in raw_replay:
                    if auth_max_replay is not None and step.step_index > auth_max_replay:
                        continue
                    replay_map[step.step_index] = step
                replay_steps = list(replay_map.values())
                replay_err_ids = {
                    s.step_index
                    for s in replay_steps
                    if s.msg_type == "ERROR_MESSAGE" or s.status.upper() == "ERROR"
                }
                max_replay_step = max((s.step_index for s in replay_steps), default=since_step)
                supp_replay = await asyncio.to_thread(
                    self.provider.read_supplemental_error_steps_sync,
                    sid,
                    min_step_index=since_step,
                    existing_error_steps=replay_err_ids,
                    max_existing_step=max_replay_step,
                )
                if auth_max_replay is not None:
                    supp_replay = [s for s in supp_replay if s.step_index <= auth_max_replay]
                for s in supp_replay:
                    state.emitted_error_steps.add(s.step_index)
                    state.emitted_error_sigs.add(f"{s.timestamp}|{s.content}")
                combined_replay = sorted(replay_steps + supp_replay, key=lambda s: s.step_index)
                is_running_now = await self.provider.is_session_running(sid)
                for step in combined_replay:
                    await self._send_safe(
                        ws,
                        WsEventStepUpsert(
                            session_id=sid,
                            step=step,
                            is_running=is_running_now,
                        ).model_dump_json(),
                    )

        current_running = await self.provider.is_session_running(sid)
        state.last_running = current_running
        await self._send_safe(
            ws,
            WsEventSessionStatus(session_id=sid, is_running=current_running).model_dump_json(),
        )
        if self.provider.supports_tool_approval:
            if created_new:
                approvals = initial_approvals
            else:
                try:
                    approvals = await self.provider.get_pending_approvals(sid)
                except Exception as exc:
                    logger.debug("Initial approval fetch failed for %s: %s", sid, exc)
                    approvals = []
                state.last_approvals_sig = _approvals_signature(approvals)
                state.last_approval_check_at = time.monotonic()
            if approvals:
                await self._send_safe(
                    ws,
                    WsEventApprovalsChanged(
                        session_id=sid,
                        approvals=approvals,
                        is_running=current_running,
                    ).model_dump_json(),
                )

    async def notify_approvals_changed(
        self,
        session_id: str,
        approvals: list[ToolApprovalItem],
        *,
        is_running: bool = True,
    ) -> None:
        """Immediately broadcast updated pending tool approvals to session subscribers."""
        state = self._sessions.get(session_id)
        if state is None:
            return
        state.last_approvals_sig = _approvals_signature(approvals)
        state.last_approval_check_at = time.monotonic()
        evt = WsEventApprovalsChanged(
            session_id=session_id,
            approvals=approvals,
            is_running=is_running,
        )
        await self._broadcast_to_session(state, evt.model_dump_json())

    async def unsubscribe(self, ws: WebSocket, session_id: str) -> None:
        sid = session_id.strip()
        subs = self._ws_subscriptions.get(ws)
        if subs:
            subs.discard(sid)
        state = self._sessions.get(sid)
        if state:
            state.subscribers.discard(ws)
            if not state.subscribers:
                await self._stop_session_watcher(sid)

    async def remove_connection(self, ws: WebSocket) -> None:
        sids = list(self._ws_subscriptions.pop(ws, set()))
        for sid in sids:
            state = self._sessions.get(sid)
            if state:
                state.subscribers.discard(ws)
                if not state.subscribers:
                    await self._stop_session_watcher(sid)

    async def send_pong(self, ws: WebSocket) -> None:
        await self._send_safe(ws, WsEventPong().model_dump_json())

    async def _stop_session_watcher(self, session_id: str) -> None:
        state = self._sessions.pop(session_id, None)
        if state and state.task and not state.task.done():
            state.task.cancel()
            try:
                await state.task
            except asyncio.CancelledError:
                pass

    async def shutdown(self) -> None:
        for sid in list(self._sessions.keys()):
            await self._stop_session_watcher(sid)
        self._ws_subscriptions.clear()

    async def _send_safe(self, ws: WebSocket, payload: str) -> bool:
        try:
            await ws.send_text(payload)
            return True
        except Exception:
            return False

    async def _broadcast_to_session(self, state: _SessionWatchState, payload: str) -> None:
        dead: list[WebSocket] = []
        for ws in list(state.subscribers):
            ok = await self._send_safe(ws, payload)
            if not ok:
                dead.append(ws)
        for ws in dead:
            state.subscribers.discard(ws)
            subs = self._ws_subscriptions.get(ws)
            if subs:
                subs.discard(state.session_id)

    async def _watch_session(self, session_id: str) -> None:
        try:
            while True:
                state = self._sessions.get(session_id)
                if state is None or not state.subscribers:
                    break

                tpath = self.provider.get_transcript_path(session_id)
                if state.watched_path != tpath:
                    if not tpath.exists():
                        new_offset, steps = 0, []
                    elif state.watched_path is None:
                        new_offset, steps = await asyncio.to_thread(_read_new_complete_steps, tpath, 0)
                        state.watched_path = tpath
                    else:
                        new_offset, steps = await asyncio.to_thread(
                            _read_steps_since_with_offset, tpath, state.last_step_index
                        )
                        state.watched_path = tpath
                else:
                    new_offset, steps = await asyncio.to_thread(
                        _read_new_complete_steps, tpath, state.byte_offset
                    )
                state.byte_offset = new_offset

                for s in steps:
                    if s.msg_type == "ERROR_MESSAGE" or s.status.upper() == "ERROR":
                        state.emitted_error_steps.add(s.step_index)
                        state.emitted_error_sigs.add(f"{s.timestamp}|{s.content}")

                is_running = await self.provider.is_session_running(session_id)

                conv_path = self.provider.get_conversation_db_path(session_id)
                conv_mtime_ns, conv_size = await asyncio.to_thread(_stat_file_sig, conv_path)
                conv_changed = (conv_mtime_ns, conv_size) != (state.last_conv_db_mtime_ns, state.last_conv_db_size)
                just_finished = state.last_running is True and not is_running
                max_seen_step = max(state.last_step_index, max((s.step_index for s in steps), default=-1))
                syn_candidates = self.provider.get_synthetic_error_steps(
                    session_id,
                    max_existing_step=max_seen_step,
                    existing_error_steps=state.emitted_error_steps,
                )
                has_new_synthetic = any(
                    f"{s.timestamp}|{s.content}" not in state.emitted_error_sigs for s in syn_candidates
                )
                if conv_changed or just_finished or has_new_synthetic:
                    state.last_conv_db_mtime_ns = conv_mtime_ns
                    state.last_conv_db_size = conv_size
                    auth_max_now = (
                        await asyncio.to_thread(self.provider.read_authoritative_max_step_index_sync, session_id)
                        if conv_changed
                        else None
                    )
                    if auth_max_now is not None and state.last_step_index > auth_max_now:
                        logger.info(
                            "Detected desktop rewind for %s: last_step=%s -> auth_max=%s",
                            session_id,
                            state.last_step_index,
                            auth_max_now,
                        )
                        state.last_step_index = auth_max_now
                        state.emitted_error_steps = {
                            idx for idx in state.emitted_error_steps if idx <= auth_max_now
                        }
                        steps = [s for s in steps if s.step_index <= auth_max_now]
                        max_seen_step = max(state.last_step_index, max((s.step_index for s in steps), default=-1))
                        rewound_evt = WsEventSessionRewound(
                            session_id=session_id,
                            max_step_index=auth_max_now,
                        )
                        await self._broadcast_to_session(state, rewound_evt.model_dump_json())
                    supp_steps = await asyncio.to_thread(
                        self.provider.read_supplemental_error_steps_sync,
                        session_id,
                        existing_error_steps=state.emitted_error_steps,
                        max_existing_step=max_seen_step,
                    )
                    if auth_max_now is not None:
                        supp_steps = [s for s in supp_steps if s.step_index <= auth_max_now]
                    added_supp = False
                    for supp in supp_steps:
                        sig = f"{supp.timestamp}|{supp.content}"
                        if supp.step_index in state.emitted_error_steps or sig in state.emitted_error_sigs:
                            continue
                        state.emitted_error_steps.add(supp.step_index)
                        state.emitted_error_sigs.add(sig)
                        steps.append(supp)
                        added_supp = True
                    if added_supp:
                        steps.sort(key=lambda item: item.step_index)

                if steps:
                    state.last_step_index = max(state.last_step_index, steps[-1].step_index)
                    for step in steps:
                        if session_id not in self._sessions:
                            return
                        evt = WsEventStepUpsert(
                            session_id=session_id,
                            step=step,
                            is_running=is_running,
                        )
                        await self._broadcast_to_session(state, evt.model_dump_json())
                    state.last_running = is_running
                elif state.last_running != is_running:
                    state.last_running = is_running
                    status_evt = WsEventSessionStatus(session_id=session_id, is_running=is_running)
                    await self._broadcast_to_session(state, status_evt.model_dump_json())

                if self.provider.supports_tool_approval:
                    now = time.monotonic()
                    approval_interval = (
                        self.poll_interval
                        if self.poll_interval < 0.25
                        else (0.8 if (is_running or bool(state.last_approvals_sig)) else 1.5)
                    )
                    should_check_approvals = (
                        bool(steps)
                        or conv_changed
                        or just_finished
                        or (now - state.last_approval_check_at) >= approval_interval
                    )
                    if should_check_approvals:
                        try:
                            approvals = await self.provider.get_pending_approvals(session_id)
                        except Exception as exc:
                            logger.debug("Approval watcher poll failed for %s: %s", session_id, exc)
                            approvals = None
                        state.last_approval_check_at = now
                        if approvals is not None:
                            sig = _approvals_signature(approvals)
                            if sig != state.last_approvals_sig:
                                state.last_approvals_sig = sig
                                await self._broadcast_to_session(
                                    state,
                                    WsEventApprovalsChanged(
                                        session_id=session_id,
                                        approvals=approvals,
                                        is_running=is_running,
                                    ).model_dump_json(),
                                )

                if is_running or bool(steps):
                    sleep_sec = min(self.poll_interval, 0.35)
                elif self.poll_interval >= 0.25:
                    sleep_sec = 0.5
                else:
                    sleep_sec = self.poll_interval
                await asyncio.sleep(sleep_sec)
        except asyncio.CancelledError:
            raise
        except Exception as exc:
            logger.exception("Watcher error for session %s: %s", session_id, exc)
        finally:
            cur = self._sessions.get(session_id)
            if cur is not None and cur.task is asyncio.current_task():
                self._sessions.pop(session_id, None)
                self._session_locks.pop(session_id, None)
