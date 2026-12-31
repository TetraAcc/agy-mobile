"""Server-side persistent per-session message queue and auto-dispatcher."""

from __future__ import annotations

import asyncio
import json
import logging
import os
import secrets
import tempfile
import threading
import time
from dataclasses import dataclass, field
from typing import Any

from agy_hub.agent.providers.base import BaseEngineProvider
from agy_hub.common.schemas import (
    ActionAckResponse,
    QueuedMessageItem,
    SessionQueueResponse,
)

logger = logging.getLogger(__name__)


@dataclass
class _SessionQueueEntry:
    paused: bool = False
    last_error: str = ""
    items: list[QueuedMessageItem] = field(default_factory=list)
    last_dispatched_at: float = 0.0


class SessionMessageQueueManager:
    """Persists per-session queued prompts and dispatches FIFO when the engine becomes idle."""

    def __init__(
        self,
        provider: BaseEngineProvider,
        poll_interval: float = 0.5,
        cooldown_seconds: float = 1.5,
    ) -> None:
        self.provider = provider
        self.poll_interval = max(0.05, float(poll_interval))
        self.cooldown_seconds = max(0.0, float(cooldown_seconds))
        self._store_path = provider.brain_dir / ".agy_hub_message_queues.json"
        self._queues: dict[str, _SessionQueueEntry] = {}
        self._session_locks: dict[str, asyncio.Lock] = {}
        self._persist_lock = asyncio.Lock()
        self._write_thread_lock = threading.Lock()
        self._persist_seq = 0
        self._last_written_seq = 0
        self._wakeup = asyncio.Event()
        self._task: asyncio.Task[None] | None = None
        self._stopped = False
        self._load_sync()

    def _lock_for(self, session_id: str) -> asyncio.Lock:
        lock = self._session_locks.get(session_id)
        if lock is None:
            lock = asyncio.Lock()
            self._session_locks[session_id] = lock
        return lock

    def _load_sync(self) -> None:
        if not self._store_path.exists():
            return
        try:
            raw = json.loads(self._store_path.read_text(encoding="utf-8"))
        except Exception as exc:
            logger.warning("Failed to load persisted message queues: %s", exc)
            return
        if not isinstance(raw, dict):
            return
        for sid, entry_data in raw.items():
            if not isinstance(entry_data, dict):
                continue
            raw_items = entry_data.get("items") or []
            parsed_items: list[QueuedMessageItem] = []
            for raw_item in raw_items:
                if not isinstance(raw_item, dict):
                    continue
                try:
                    parsed_items.append(QueuedMessageItem.model_validate(raw_item))
                except Exception:
                    continue
            if parsed_items or entry_data.get("paused") or entry_data.get("last_error"):
                self._queues[str(sid)] = _SessionQueueEntry(
                    paused=bool(entry_data.get("paused", False)),
                    last_error=str(entry_data.get("last_error", "") or ""),
                    items=parsed_items,
                )

    def _snapshot_serializable(self) -> dict[str, Any]:
        serializable: dict[str, Any] = {}
        for sid, entry in list(self._queues.items()):
            items_copy = list(entry.items)
            if not items_copy and not entry.paused and not entry.last_error:
                continue
            serializable[sid] = {
                "paused": entry.paused,
                "last_error": entry.last_error,
                "items": [item.model_dump() for item in items_copy],
            }
        return serializable

    def _write_snapshot_sync(self, serializable: dict[str, Any], seq: int | None = None) -> None:
        with self._write_thread_lock:
            if seq is not None and seq <= self._last_written_seq:
                return
            self._store_path.parent.mkdir(parents=True, exist_ok=True)
            fd, tmp_name = tempfile.mkstemp(prefix=".agy_q_", dir=str(self._store_path.parent))
            try:
                with os.fdopen(fd, "w", encoding="utf-8") as handle:
                    json.dump(serializable, handle, ensure_ascii=False, indent=2)
                    handle.write("\n")
                    handle.flush()
                os.replace(tmp_name, self._store_path)
                tmp_name = ""
                if seq is not None:
                    self._last_written_seq = seq
            finally:
                if tmp_name and os.path.exists(tmp_name):
                    try:
                        os.unlink(tmp_name)
                    except OSError:
                        pass

    def _persist_sync(self) -> None:
        self._persist_seq += 1
        seq = self._persist_seq
        self._write_snapshot_sync(self._snapshot_serializable(), seq=seq)

    async def _persist(self) -> None:
        async with self._persist_lock:
            self._persist_seq += 1
            seq = self._persist_seq
            snapshot = self._snapshot_serializable()
            await asyncio.shield(asyncio.to_thread(self._write_snapshot_sync, snapshot, seq))

    def _has_active_work(self) -> bool:
        return any((not entry.paused and len(entry.items) > 0) for entry in self._queues.values())

    def total_pending_count(self) -> int:
        return sum(len(entry.items) for entry in self._queues.values() if not entry.paused)

    def _to_response(self, sid: str, entry: _SessionQueueEntry | None) -> SessionQueueResponse:
        if entry is None:
            return SessionQueueResponse(session_id=sid)
        return SessionQueueResponse(
            session_id=sid,
            paused=entry.paused,
            last_error=entry.last_error,
            items=list(entry.items),
        )

    def start(self) -> None:
        self._stopped = False
        if self._task is None or self._task.done():
            self._task = asyncio.create_task(self._dispatch_loop())
            if self._has_active_work():
                self._wakeup.set()

    async def shutdown(self) -> None:
        self._stopped = True
        self._wakeup.set()
        if self._task is not None and not self._task.done():
            self._task.cancel()
            await asyncio.gather(self._task, return_exceptions=True)
        self._task = None

    def get_queue(self, sid: str) -> SessionQueueResponse:
        return self._to_response(sid, self._queues.get(sid))

    async def enqueue(
        self,
        sid: str,
        content: str,
        model: str | None = None,
        mode: str | None = None,
        effort: str | None = None,
        execution_model: str | None = None,
    ) -> tuple[QueuedMessageItem, int]:
        async with self._lock_for(sid):
            existed = sid in self._queues
            entry = self._queues.setdefault(sid, _SessionQueueEntry())
            item = QueuedMessageItem(
                id=secrets.token_hex(6),
                content=content,
                model=model,
                execution_model=execution_model,
                mode=mode,  # type: ignore[arg-type]
                effort=effort,  # type: ignore[arg-type]
                created_at=time.time(),
            )
            entry.items.append(item)
            try:
                await self._persist()
            except Exception:
                # Roll back uncommitted mutation so failed enqueue never resurrects on later saves.
                entry.items = [it for it in entry.items if it.id != item.id]
                if not existed and not entry.items and not entry.paused and not entry.last_error:
                    self._queues.pop(sid, None)
                raise
            pos = len(entry.items)
        self._wakeup.set()
        return item, pos

    async def update_item(self, sid: str, item_id: str, content: str) -> SessionQueueResponse | None:
        async with self._lock_for(sid):
            entry = self._queues.get(sid)
            if not entry:
                return None
            for idx, item in enumerate(entry.items):
                if item.id == item_id:
                    prev_item = item
                    entry.items[idx] = QueuedMessageItem(
                        id=item.id,
                        content=content,
                        model=item.model,
                        execution_model=item.execution_model,
                        mode=item.mode,
                        effort=item.effort,
                        created_at=item.created_at,
                    )
                    try:
                        await self._persist()
                    except Exception:
                        entry.items[idx] = prev_item
                        raise
                    return self._to_response(sid, entry)
            return None

    async def delete_item(self, sid: str, item_id: str) -> SessionQueueResponse | None:
        async with self._lock_for(sid):
            entry = self._queues.get(sid)
            if not entry:
                return None
            prev_items = list(entry.items)
            prev_paused = entry.paused
            prev_err = entry.last_error
            entry.items = [item for item in entry.items if item.id != item_id]
            if len(entry.items) == len(prev_items):
                return None
            if not entry.items:
                entry.paused = False
                entry.last_error = ""
            try:
                await self._persist()
            except Exception:
                entry.items = prev_items
                entry.paused = prev_paused
                entry.last_error = prev_err
                raise
            return self._to_response(sid, entry)

    async def clear_queue(self, sid: str) -> SessionQueueResponse:
        async with self._lock_for(sid):
            entry = self._queues.get(sid)
            if entry:
                prev_items = list(entry.items)
                prev_paused = entry.paused
                prev_err = entry.last_error
                entry.items.clear()
                entry.paused = False
                entry.last_error = ""
                try:
                    await self._persist()
                except Exception:
                    entry.items = prev_items
                    entry.paused = prev_paused
                    entry.last_error = prev_err
                    raise
            return SessionQueueResponse(session_id=sid)

    async def set_paused(self, sid: str, paused: bool) -> SessionQueueResponse:
        async with self._lock_for(sid):
            entry = self._queues.setdefault(sid, _SessionQueueEntry())
            prev_paused = entry.paused
            prev_err = entry.last_error
            entry.paused = paused
            if not paused:
                entry.last_error = ""
            try:
                await self._persist()
            except Exception:
                entry.paused = prev_paused
                entry.last_error = prev_err
                raise
            resp = self._to_response(sid, entry)
        if not paused:
            self._wakeup.set()
        return resp

    async def pause_if_non_empty(self, sid: str) -> bool:
        async with self._lock_for(sid):
            entry = self._queues.get(sid)
            if not entry or not entry.items:
                return False
            entry.paused = True
            await self._persist()
            return True

    async def _send_single_item(self, sid: str, item: QueuedMessageItem) -> ActionAckResponse:
        if (
            self.provider.engine_type == "cli" or self.provider.platform_name == "deck"
        ) and self.provider.is_managed_process_running(sid):
            await self.provider.stop_session(sid)
        return await self.provider.send_message(
            sid,
            content=item.content,
            model=item.model,
            mode=item.mode,
            effort=item.effort,
            execution_model=item.execution_model,
        )

    async def send_item_now(self, sid: str, item_id: str) -> ActionAckResponse:
        async with self._lock_for(sid):
            entry = self._queues.get(sid)
            if not entry:
                return ActionAckResponse(ok=False, session_id=sid, message="队列中没有待发消息")
            target_idx: int | None = None
            for idx, item in enumerate(entry.items):
                if item.id == item_id:
                    target_idx = idx
                    break
            if target_idx is None:
                return ActionAckResponse(ok=False, session_id=sid, message="未找到该条队列消息")

            target = entry.items[target_idx]
            try:
                ack = await self._send_single_item(sid, target)
            except Exception as exc:
                ack = ActionAckResponse(ok=False, session_id=sid, message=str(exc))

            if ack.ok:
                if target_idx < len(entry.items) and entry.items[target_idx].id == target.id:
                    entry.items.pop(target_idx)
                else:
                    entry.items = [it for it in entry.items if it.id != target.id]
                entry.last_dispatched_at = time.monotonic()
                entry.last_error = ""
                if not entry.items:
                    entry.paused = False
            else:
                entry.last_error = ack.message or "发送失败"
            try:
                await self._persist()
            except Exception as exc:
                logger.error("Failed to persist queue after send_item_now for %s: %s", sid, exc)
                if ack.ok:
                    entry.paused = True
                    entry.last_error = f"消息已确认发送，但队列落盘失败（已暂停防重发）: {exc}"
            return ack

    async def _try_dispatch_session(self, sid: str) -> None:
        async with self._lock_for(sid):
            entry = self._queues.get(sid)
            if not entry or entry.paused or not entry.items:
                return
            if self.cooldown_seconds > 0 and entry.last_dispatched_at > 0:
                if (time.monotonic() - entry.last_dispatched_at) < self.cooldown_seconds:
                    return
            try:
                is_running = await self.provider.is_session_running(sid)
            except Exception as exc:
                logger.warning("is_session_running failed during queue dispatch for %s: %s", sid, exc)
                return
            if is_running:
                return

            head = entry.items[0]
            try:
                ack = await self.provider.send_message(
                    sid,
                    content=head.content,
                    model=head.model,
                    mode=head.mode,
                    effort=head.effort,
                    execution_model=head.execution_model,
                )
            except Exception as exc:
                ack = ActionAckResponse(ok=False, session_id=sid, message=str(exc))

            if ack.ok:
                if entry.items and entry.items[0].id == head.id:
                    entry.items.pop(0)
                else:
                    entry.items = [it for it in entry.items if it.id != head.id]
                entry.last_dispatched_at = time.monotonic()
                entry.last_error = ""
            else:
                entry.paused = True
                entry.last_error = ack.message or "自动派发失败"
                logger.warning("Queue auto-paused for %s: %s", sid, entry.last_error)
            try:
                await self._persist()
            except Exception as exc:
                logger.error("Failed to persist queue after auto-dispatch for %s: %s", sid, exc)
                entry.paused = True
                entry.last_error = (
                    f"消息已确认发送，但队列落盘失败（已暂停防重发）: {exc}"
                    if ack.ok
                    else f"{entry.last_error}; 队列落盘失败: {exc}"
                )

    async def _dispatch_loop(self) -> None:
        try:
            while not self._stopped:
                if not self._has_active_work():
                    self._wakeup.clear()
                    if not self._has_active_work() and not self._stopped:
                        await self._wakeup.wait()
                    continue

                active_sids = [
                    sid for sid, entry in list(self._queues.items()) if not entry.paused and entry.items
                ]
                for sid in active_sids:
                    if self._stopped:
                        break
                    try:
                        await self._try_dispatch_session(sid)
                    except Exception as exc:
                        logger.exception("Queue dispatch error for %s: %s", sid, exc)

                await asyncio.sleep(self.poll_interval)
        except asyncio.CancelledError:
            pass
