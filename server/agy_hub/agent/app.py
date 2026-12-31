"""Stateless FastAPI Node Agent application assembly."""

from __future__ import annotations

import asyncio
import json
import mimetypes
import os
import shutil
import tempfile
import time
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any, Literal

from fastapi import Body, Depends, FastAPI, File, HTTPException, Query, Request, UploadFile, WebSocket, WebSocketDisconnect, status
from fastapi.responses import FileResponse

from agy_hub import __version__
from agy_hub.agent.auth import (
    GatewayCaller,
    require_delete_caller,
    require_gateway_signature,
    require_write_caller,
    verify_ws_gateway_signature,
)
from agy_hub.agent.assistant import AssistantService
from agy_hub.agent.automations import AutomationError, AutomationStore
from agy_hub.agent.config import (
    AgentConfig,
    default_transfer_inbox_dir,
    resolve_engine,
    resolve_host_os,
    resolve_transfer_inbox_dir,
)
from agy_hub.agent.message_queue import SessionMessageQueueManager
from agy_hub.agent.power import NodePowerManager
from agy_hub.agent.providers.base import (
    BaseEngineProvider,
    BtwBranchNotFoundError,
    InvalidSessionIdError,
)
from agy_hub.agent.providers.deck import CliEngineProvider
from agy_hub.agent.providers.windows import IdeEngineProvider
from agy_hub.agent.terminal import PtySession, TerminalManager, TerminalUnavailableError, is_windows_process_elevated
from agy_hub.agent.updater import NodeSelfUpdater
from agy_hub.agent.watcher import SessionEventHub
from agy_hub.common.office_preview import OfficePreviewError, extract_office_preview_markdown
from agy_hub.common.sandbox import (
    BinaryFileError,
    RootRegistry,
    SandboxError,
    is_sensitive_path,
    read_text_file_from_path,
    strip_file_uri,
)
from agy_hub.common.schemas import (
    AccountOAuthCompleteRequest,
    AccountOAuthRelayRequest,
    ActionAckResponse,
    ApprovalDecisionRequest,
    ApprovalDecisionResponse,
    AutomationItem,
    AutomationListResponse,
    AutomationLogsResponse,
    AutomationToggleRequest,
    AutomationUpsertRequest,
    BtwBranchListResponse,
    BtwBranchMessagesResponse,
    BtwQuestionRequest,
    BtwQuestionResponse,
    CreateSessionRequest,
    CreateSessionResponse,
    DeleteSessionResponse,
    FileContentResponse,
    FileRootItem,
    FileTransferReceiveResponse,
    FileTreeResponse,
    ForkSessionResponse,
    GitDiffResponse,
    GitRepoItem,
    GitReposResponse,
    McpToggleRequest,
    ModelsResponse,
    NodeExtensionsResponse,
    NodePowerExecuteRequest,
    NodePowerScheduleRequest,
    NodePowerStatusResponse,
    NodeUpdateApplyRequest,
    NodeUpdateApplyResponse,
    NodeUpdateStatusResponse,
    OpenWorkspaceRequest,
    OpenWorkspaceResponse,
    PendingApprovalsResponse,
    PinSessionRequest,
    PinSessionResponse,
    PortalConfigResponse,
    PortalConfigUpdateRequest,
    PortalInboxItem,
    PortalInboxReadRequest,
    PortalInboxResponse,
    PortalInboxSendTextRequest,
    PortalLogRecordRequest,
    QueuePauseRequest,
    QuotaResponse,
    RemoteOAuthCompleteRequest,
    RemoteOAuthStartRequest,
    RemoteOAuthStartResponse,
    RenameSessionRequest,
    RenameSessionResponse,
    RestoreSessionResponse,
    RevertPreviewResponse,
    RevertSessionRequest,
    RevertSessionResponse,
    ArchivedSessionsResponse,
    SendMessageRequest,
    SessionArtifactsResponse,
    SessionChangesResponse,
    WorkspaceBrowseResponse,
    WorkspaceDirItem,
    WorkspaceQuickPath,
    SessionMessagesResponse,
    SessionQueueResponse,
    SessionSearchResponse,
    SessionTreeResponse,
    ToolCallOutputResponse,
    UpdateQueuedMessageRequest,
    UploadResponse,
    WriteFileContentRequest,
    WriteFileContentResponse,
    WsEventError,
)
from agy_hub.common.session_diff import extract_session_changes
from agy_hub.common.session_inspect import get_step_tool_output, list_session_artifacts

_IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp"}


def _build_default_provider(config: AgentConfig, registry: RootRegistry) -> BaseEngineProvider:
    engine = resolve_engine(config)
    if engine == "cli":
        return CliEngineProvider(config, registry)
    return IdeEngineProvider(config, registry)


def create_agent_app(
    config: AgentConfig,
    provider: BaseEngineProvider | None = None,
    registry: RootRegistry | None = None,
    updater: NodeSelfUpdater | None = None,
    power_manager: NodePowerManager | None = None,
    automation_store: AutomationStore | None = None,
    config_path: Path | None = None,
) -> FastAPI:
    root_registry = registry or RootRegistry()
    engine_provider = provider or _build_default_provider(config, root_registry)
    event_hub = SessionEventHub(engine_provider, poll_interval=config.poll_interval_seconds)
    queue_manager = SessionMessageQueueManager(engine_provider)
    self_updater = updater or NodeSelfUpdater()
    node_power_manager = power_manager or NodePowerManager(
        engine_provider,
        queue_manager,
        enabled=config.enable_remote_power,
    )
    terminal_manager = TerminalManager(max_sessions=config.max_terminal_sessions)
    store_automations = automation_store or AutomationStore()

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        queue_manager.start()
        auto_ide_task = asyncio.create_task(
            engine_provider.ensure_engine_started(wait_ready=False, reason="agent_startup")
        )
        try:
            yield
        finally:
            if not auto_ide_task.done():
                auto_ide_task.cancel()
            await node_power_manager.shutdown()
            await terminal_manager.close_all()
            await queue_manager.shutdown()
            await event_hub.shutdown()
            await engine_provider.aclose()

    app = FastAPI(title="AGY Remote Node Agent", version=__version__, lifespan=lifespan)
    app.state.internal_secret = config.internal_secret
    app.state.provider = engine_provider
    app.state.registry = root_registry
    app.state.event_hub = event_hub
    app.state.queue_manager = queue_manager
    app.state.updater = self_updater
    app.state.power_manager = node_power_manager
    app.state.terminal_manager = terminal_manager
    app.state.automation_store = store_automations
    portal_inbox: list[PortalInboxItem] = []

    # Per-(session_id, client_msg_id) idempotency cache to prevent weak-network retries
    # from re-dispatching or double-enqueueing an already-accepted message.
    idempotency_ttl_seconds = 600.0
    idempotency_max_entries = 2000
    recent_msg_acks: dict[tuple[str, str], tuple[float, ActionAckResponse]] = {}
    in_flight_msg_locks: dict[tuple[str, str], asyncio.Lock] = {}

    def _prune_msg_idempotency(now_mono: float) -> None:
        expired = [k for k, (exp, _) in recent_msg_acks.items() if exp <= now_mono]
        for k in expired:
            recent_msg_acks.pop(k, None)
        if len(recent_msg_acks) > idempotency_max_entries:
            overflow = len(recent_msg_acks) - idempotency_max_entries
            for k in list(recent_msg_acks.keys())[:overflow]:
                recent_msg_acks.pop(k, None)
        if len(in_flight_msg_locks) > 256:
            stale_locks = [k for k, lk in in_flight_msg_locks.items() if not lk.locked()]
            for k in stale_locks:
                in_flight_msg_locks.pop(k, None)

    current_inbox_dir = resolve_transfer_inbox_dir(config)
    try:
        root_registry.register_root("transfer_inbox", current_inbox_dir, name="跨节点接收目录", readonly=False)
    except SandboxError:
        current_inbox_dir = default_transfer_inbox_dir()
        root_registry.register_root("transfer_inbox", current_inbox_dir, name="跨节点接收目录", readonly=False)

    portal_state: dict[str, Any] = {
        "inbox_dir": current_inbox_dir,
        "is_custom": bool((config.transfer_inbox_dir or "").strip()),
    }

    history_file = (
        Path(os.path.expanduser(config.portal_history_file)).resolve()
        if (config.portal_history_file or "").strip()
        else (engine_provider.brain_dir / ".tetrasync_portal_history.json").resolve()
    )

    if history_file.is_file():
        try:
            raw_hist = json.loads(history_file.read_text(encoding="utf-8"))
            if isinstance(raw_hist, list):
                for entry in raw_hist[:200]:
                    try:
                        portal_inbox.append(PortalInboxItem.model_validate(entry))
                    except Exception:
                        continue
        except Exception:
            pass

    def _persist_portal_history() -> None:
        try:
            history_file.parent.mkdir(parents=True, exist_ok=True)
            tmp_hist = history_file.with_suffix(".tmp")
            payload = [it.model_dump() for it in portal_inbox[:200]]
            tmp_hist.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
            os.replace(tmp_hist, history_file)
        except Exception:
            pass

    def _append_portal_inbox(item: PortalInboxItem) -> None:
        portal_inbox.insert(0, item)
        if len(portal_inbox) > 200:
            del portal_inbox[200:]
        _persist_portal_history()

    def _portal_unread_summary() -> tuple[int, str]:
        unread = [it for it in portal_inbox if it.direction == "received" and not it.read]
        if not unread:
            return 0, "none"
        return len(unread), unread[0].kind

    @app.get("/internal/health")
    async def internal_health() -> dict[str, Any]:
        import socket
        from agy_hub.agent.pair_cli import detect_preferred_advertise_ip

        engine_alive, engine_status, engine_message = await engine_provider.get_engine_health_detail()
        unread_count, unread_kind = _portal_unread_summary()
        return {
            "status": "healthy",
            "version": __version__,
            "sig_version": 2,
            "platform": engine_provider.platform_name,
            "engine": engine_provider.engine_type,
            "os": resolve_host_os(),
            "hostname": socket.gethostname(),
            "advertise_ip": detect_preferred_advertise_ip(),
            "engine_alive": engine_alive,
            "engine_status": engine_status,
            "engine_message": engine_message,
            "terminal_elevated_available": is_windows_process_elevated(),
            "portal_unread_count": unread_count,
            "portal_unread_kind": unread_kind,
            "time": time.time(),
        }

    @app.get("/agent/update/status", response_model=NodeUpdateStatusResponse)
    async def get_update_status(
        fetch: bool = Query(default=True),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> NodeUpdateStatusResponse:
        try:
            tree = await engine_provider.get_session_tree()
            running_count = len(tree.running_session_ids)
        except Exception:
            running_count = 0
        return await self_updater.check_update(fetch=fetch, running_sessions=running_count)

    @app.post("/agent/update/apply", response_model=NodeUpdateApplyResponse)
    async def apply_self_update(
        payload: NodeUpdateApplyRequest | None = None,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> NodeUpdateApplyResponse:
        try:
            tree = await engine_provider.get_session_tree()
            running_count = len(tree.running_session_ids)
        except Exception:
            running_count = 0
        force = bool(payload.force) if payload is not None else False
        result = await self_updater.apply_update(running_sessions=running_count, force=force)
        if result.ok and result.restarting:
            self_updater.schedule_restart(delay_seconds=0.8)
        return result

    @app.get("/agent/sessions", response_model=SessionTreeResponse)
    async def list_sessions(_caller: GatewayCaller = Depends(require_gateway_signature)) -> SessionTreeResponse:
        return await engine_provider.get_session_tree()

    @app.get("/agent/sessions/archived", response_model=ArchivedSessionsResponse)
    async def list_archived_sessions(
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> ArchivedSessionsResponse:
        return await engine_provider.list_archived_sessions()

    @app.get("/agent/sessions/search", response_model=SessionSearchResponse)
    async def search_sessions(
        q: str = Query(..., min_length=1),
        limit: int = Query(default=30, ge=1, le=100),
        include_archived: bool = Query(default=False),
        session_id: str | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> SessionSearchResponse:
        return await engine_provider.search_sessions(
            query=q,
            limit=limit,
            include_archived=include_archived,
            session_id=session_id,
        )

    @app.post("/agent/sessions/{sid}/restore", response_model=RestoreSessionResponse)
    async def restore_session(
        sid: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> RestoreSessionResponse:
        try:
            return await engine_provider.restore_session(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

    @app.post("/agent/sessions", response_model=CreateSessionResponse)
    async def create_session(
        payload: CreateSessionRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> CreateSessionResponse:
        ws_path = payload.workspace_path
        if not ws_path and payload.root_id:
            try:
                _, resolved_root, _ = root_registry.get_root(payload.root_id)
                ws_path = str(resolved_root)
            except SandboxError as exc:
                raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        return await engine_provider.create_session(
            content=payload.content,
            model=payload.model,
            mode=payload.mode,
            workspace_path=ws_path,
            effort=payload.effort,
            execution_model=payload.execution_model,
        )

    @app.get("/agent/sessions/{sid}/messages", response_model=SessionMessagesResponse)
    async def get_session_messages(
        sid: str,
        before_step: int | None = Query(default=None),
        include_step: int | None = Query(default=None),
        limit: int = Query(default=60, ge=1, le=500),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> SessionMessagesResponse:
        try:
            return await engine_provider.get_session_messages(
                sid,
                before_step=before_step,
                limit=limit,
                include_step=include_step,
            )
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

    @app.get("/agent/sessions/{sid}/changes", response_model=SessionChangesResponse)
    async def get_session_changes(
        sid: str,
        include_hunks: bool = Query(default=False),
        file_path: str | None = Query(default=None),
        scope: Literal["all", "latest_turn"] = Query(default="all"),
        step_index: int | None = Query(default=None),
        turn_id: int | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> SessionChangesResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        def _load_changes() -> SessionChangesResponse:
            auth_max = engine_provider.read_authoritative_max_step_index_sync(clean_sid)
            return extract_session_changes(
                engine_provider.brain_dir,
                clean_sid,
                include_hunks=include_hunks,
                file_path_filter=file_path,
                scope=scope,
                step_index_filter=step_index,
                turn_id_filter=turn_id,
                max_step_index=auth_max,
            )

        return await asyncio.to_thread(_load_changes)

    @app.get("/agent/sessions/{sid}/steps/{step_index}/tool-output", response_model=ToolCallOutputResponse)
    async def get_session_step_tool_output(
        sid: str,
        step_index: int,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> ToolCallOutputResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await asyncio.to_thread(
            get_step_tool_output,
            engine_provider.brain_dir,
            clean_sid,
            step_index,
        )

    @app.get("/agent/sessions/{sid}/artifacts", response_model=SessionArtifactsResponse)
    async def get_session_artifacts(
        sid: str,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> SessionArtifactsResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await asyncio.to_thread(
            list_session_artifacts,
            engine_provider.brain_dir,
            clean_sid,
        )

    @app.post("/agent/sessions/{sid}/messages", response_model=ActionAckResponse)
    async def send_session_message(
        sid: str,
        payload: SendMessageRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        async def _dispatch_once() -> ActionAckResponse:
            if payload.delivery_mode == "queue" and not payload.interrupt:
                is_running = await engine_provider.is_session_running(clean_sid)
                existing_queue = queue_manager.get_queue(clean_sid)
                if is_running or existing_queue.items:
                    _, pos = await queue_manager.enqueue(
                        clean_sid,
                        content=payload.content,
                        model=payload.model,
                        mode=payload.mode,
                        effort=payload.effort,
                        execution_model=payload.execution_model,
                    )
                    return ActionAckResponse(
                        ok=True,
                        session_id=clean_sid,
                        message=f"已加入待发队列 (第 {pos} 条)",
                        queued=True,
                        queue_position=pos,
                    )

            if payload.interrupt:
                if await engine_provider.is_session_running(clean_sid):
                    await engine_provider.stop_session(clean_sid)
                    await asyncio.sleep(0.35)
            elif payload.delivery_mode == "immediate":
                if (
                    engine_provider.engine_type == "cli" or engine_provider.platform_name == "deck"
                ) and engine_provider.is_managed_process_running(clean_sid):
                    await engine_provider.stop_session(clean_sid)

            return await engine_provider.send_message(
                clean_sid,
                content=payload.content,
                model=payload.model,
                mode=payload.mode,
                effort=payload.effort,
                execution_model=payload.execution_model,
            )

        raw_cid = (payload.client_msg_id or "").strip()
        if not raw_cid:
            return await _dispatch_once()

        idem_key = (clean_sid, raw_cid)
        key_lock = in_flight_msg_locks.setdefault(idem_key, asyncio.Lock())
        async with key_lock:
            now_mono = time.monotonic()
            _prune_msg_idempotency(now_mono)
            cached = recent_msg_acks.get(idem_key)
            if cached is not None and cached[0] > now_mono:
                return cached[1]
            ack = await _dispatch_once()
            if ack.ok:
                recent_msg_acks[idem_key] = (time.monotonic() + idempotency_ttl_seconds, ack)
            return ack

    @app.post("/agent/sessions/{sid}/fork", response_model=ForkSessionResponse)
    async def fork_session(
        sid: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ForkSessionResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await engine_provider.fork_session(clean_sid)

    @app.get("/agent/sessions/{sid}/revert-preview", response_model=RevertPreviewResponse)
    async def get_session_revert_preview(
        sid: str,
        step_index: int = Query(..., ge=0),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> RevertPreviewResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await engine_provider.get_revert_preview(clean_sid, step_index=step_index)

    @app.post("/agent/sessions/{sid}/revert", response_model=RevertSessionResponse)
    async def revert_session_to_step(
        sid: str,
        payload: RevertSessionRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> RevertSessionResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        if await engine_provider.is_session_running(clean_sid):
            await engine_provider.stop_session(clean_sid)
            await asyncio.sleep(0.25)
        await queue_manager.pause_if_non_empty(clean_sid)
        return await engine_provider.revert_to_step(
            clean_sid,
            step_index=payload.step_index,
            conversation_only=payload.conversation_only,
        )

    @app.post("/agent/sessions/{sid}/pin", response_model=PinSessionResponse)
    async def pin_session(
        sid: str,
        payload: PinSessionRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> PinSessionResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await engine_provider.set_session_pinned(clean_sid, payload.pinned)

    @app.post("/agent/sessions/{sid}/rename", response_model=RenameSessionResponse)
    async def rename_session(
        sid: str,
        payload: RenameSessionRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> RenameSessionResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
            return await engine_provider.rename_session(clean_sid, payload.title)
        except (InvalidSessionIdError, ValueError) as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

    @app.post("/agent/sessions/{sid}/stop", response_model=ActionAckResponse)
    async def stop_session(
        sid: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        ack = await engine_provider.stop_session(clean_sid)
        await queue_manager.pause_if_non_empty(clean_sid)
        return ack

    @app.post("/agent/sessions/{sid}/btw", response_model=BtwQuestionResponse)
    async def ask_btw_side_question(
        sid: str,
        payload: BtwQuestionRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> BtwQuestionResponse:
        clean_sid = (sid or "").strip()
        if clean_sid and clean_sid != "_none":
            try:
                clean_sid = engine_provider.validate_session_id(clean_sid)
            except InvalidSessionIdError as exc:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        else:
            clean_sid = "_none"
        btw_kwargs: dict[str, Any] = {
            "model": payload.model,
            "history": payload.history,
        }
        if payload.branch_id:
            btw_kwargs["branch_id"] = payload.branch_id
        if payload.async_mode:
            btw_kwargs["async_mode"] = True
        try:
            return await engine_provider.ask_btw(
                clean_sid,
                payload.question,
                **btw_kwargs,
            )
        except BtwBranchNotFoundError as exc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc)) from exc

    @app.get("/agent/sessions/{sid}/btw/branches", response_model=BtwBranchListResponse)
    async def list_btw_branches(
        sid: str,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> BtwBranchListResponse:
        clean_sid = (sid or "").strip()
        if not clean_sid or clean_sid == "_none":
            return BtwBranchListResponse(supports_native_branches=False, branches=[])
        try:
            clean_sid = engine_provider.validate_session_id(clean_sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await engine_provider.list_btw_branches(clean_sid)

    @app.get(
        "/agent/sessions/{sid}/btw/branches/{branch_id}/messages",
        response_model=BtwBranchMessagesResponse,
    )
    async def get_btw_branch_messages(
        sid: str,
        branch_id: str,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> BtwBranchMessagesResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
            clean_bid = engine_provider.validate_session_id(branch_id)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        try:
            return await engine_provider.get_btw_branch_messages(clean_sid, clean_bid)
        except BtwBranchNotFoundError as exc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc)) from exc

    @app.post(
        "/agent/sessions/{sid}/btw/branches/{branch_id}/stop",
        response_model=ActionAckResponse,
    )
    async def stop_btw_branch(
        sid: str,
        branch_id: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
            clean_bid = engine_provider.validate_session_id(branch_id)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        try:
            return await engine_provider.stop_btw_branch(clean_sid, clean_bid)
        except BtwBranchNotFoundError as exc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc)) from exc

    @app.delete(
        "/agent/sessions/{sid}/btw/branches/{branch_id}",
        response_model=ActionAckResponse,
    )
    async def delete_btw_branch(
        sid: str,
        branch_id: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
            clean_bid = engine_provider.validate_session_id(branch_id)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        try:
            return await engine_provider.delete_btw_branch(clean_sid, clean_bid)
        except BtwBranchNotFoundError as exc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc)) from exc

    @app.get("/agent/sessions/{sid}/approvals", response_model=PendingApprovalsResponse)
    async def get_session_approvals(
        sid: str,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> PendingApprovalsResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        approvals = (
            await engine_provider.get_pending_approvals(clean_sid)
            if engine_provider.supports_tool_approval
            else []
        )
        return PendingApprovalsResponse(
            session_id=clean_sid,
            supported=engine_provider.supports_tool_approval,
            approvals=approvals,
        )

    @app.post("/agent/sessions/{sid}/approvals/resolve", response_model=ApprovalDecisionResponse)
    async def resolve_session_approval(
        sid: str,
        payload: ApprovalDecisionRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ApprovalDecisionResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        result = await engine_provider.resolve_approval(clean_sid, payload)
        if result.ok and engine_provider.supports_tool_approval:
            is_running = await engine_provider.is_session_running(clean_sid)
            await event_hub.notify_approvals_changed(
                clean_sid,
                result.remaining_approvals,
                is_running=is_running,
            )
        return result

    @app.get("/agent/sessions/{sid}/queue", response_model=SessionQueueResponse)
    async def get_session_queue(
        sid: str,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> SessionQueueResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return queue_manager.get_queue(clean_sid)

    @app.put("/agent/sessions/{sid}/queue/{item_id}", response_model=SessionQueueResponse)
    async def update_session_queue_item(
        sid: str,
        item_id: str,
        payload: UpdateQueuedMessageRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> SessionQueueResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        updated = await queue_manager.update_item(clean_sid, item_id, payload.content)
        if updated is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Queued message not found")
        return updated

    @app.delete("/agent/sessions/{sid}/queue/{item_id}", response_model=SessionQueueResponse)
    async def delete_session_queue_item(
        sid: str,
        item_id: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> SessionQueueResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        updated = await queue_manager.delete_item(clean_sid, item_id)
        if updated is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Queued message not found")
        return updated

    @app.delete("/agent/sessions/{sid}/queue", response_model=SessionQueueResponse)
    async def clear_session_queue(
        sid: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> SessionQueueResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await queue_manager.clear_queue(clean_sid)

    @app.post("/agent/sessions/{sid}/queue/pause", response_model=SessionQueueResponse)
    async def pause_session_queue(
        sid: str,
        payload: QueuePauseRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> SessionQueueResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await queue_manager.set_paused(clean_sid, payload.paused)

    @app.post("/agent/sessions/{sid}/queue/{item_id}/send-now", response_model=ActionAckResponse)
    async def send_session_queue_item_now(
        sid: str,
        item_id: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
        return await queue_manager.send_item_now(clean_sid, item_id)

    @app.delete("/agent/sessions/{sid}", response_model=DeleteSessionResponse)
    async def delete_session(
        sid: str,
        purge_disk: bool = Query(default=False),
        _caller: GatewayCaller = Depends(require_delete_caller),
    ) -> DeleteSessionResponse:
        try:
            return await engine_provider.archive_session(sid, purge_disk=purge_disk)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

    @app.post("/agent/sessions/{sid}/uploads", response_model=UploadResponse)
    async def upload_session_file(
        sid: str,
        file: UploadFile = File(...),
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> UploadResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        raw_name = Path(file.filename or "upload.bin").name
        safe_name = raw_name.replace(" ", "_").replace("..", "_") or "upload.bin"
        timestamp_ms = int(time.time() * 1000)
        saved_name = f"media_{timestamp_ms}_{safe_name}"

        upload_dir = (engine_provider.brain_dir / clean_sid / ".user_uploaded").resolve()
        brain_resolved = engine_provider.brain_dir.resolve()
        if not upload_dir.is_relative_to(brain_resolved):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid upload target")

        upload_dir.mkdir(parents=True, exist_ok=True)
        target_path = upload_dir / saved_name
        fd, tmp_name = tempfile.mkstemp(prefix=".tmp_upload_", dir=str(upload_dir))
        tmp_path = Path(tmp_name)
        total_bytes = 0
        try:
            with os.fdopen(fd, "wb") as out_f:
                while True:
                    chunk = await file.read(65536)
                    if not chunk:
                        break
                    total_bytes += len(chunk)
                    if total_bytes > config.max_upload_bytes:
                        raise HTTPException(
                            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                            detail=f"Upload exceeds limit ({config.max_upload_bytes} bytes)",
                        )
                    await asyncio.to_thread(out_f.write, chunk)
            await asyncio.to_thread(os.replace, tmp_path, target_path)
        except BaseException:
            tmp_path.unlink(missing_ok=True)
            raise
        rel_path = os.path.relpath(target_path, brain_resolved).replace("\\", "/")
        is_image = target_path.suffix.lower() in _IMAGE_EXTS
        return UploadResponse(
            filename=safe_name,
            root_id="brain",
            path=rel_path,
            abs_path=str(target_path),
            is_image=is_image,
            size=total_bytes,
        )

    @app.post("/agent/sessions/{sid}/uploads/remove", response_model=ActionAckResponse)
    async def remove_session_upload(
        sid: str,
        payload: dict[str, Any] = Body(...),
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        try:
            clean_sid = engine_provider.validate_session_id(sid)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        raw_path = str(payload.get("path") or payload.get("filename") or "").strip()
        if not raw_path:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Missing upload path")

        brain_resolved = engine_provider.brain_dir.resolve()
        upload_dir = (engine_provider.brain_dir / clean_sid / ".user_uploaded").resolve()
        if not upload_dir.is_relative_to(brain_resolved):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid upload directory")

        candidate = (brain_resolved / raw_path).resolve()
        if not candidate.is_relative_to(upload_dir) or candidate.parent != upload_dir:
            # Also allow bare filename directly inside .user_uploaded
            bare_name = Path(raw_path).name
            if raw_path != bare_name or bare_name in ("", ".", ".."):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Upload path outside session upload dir")
            candidate = (upload_dir / bare_name).resolve()
            if not candidate.is_relative_to(upload_dir) or candidate.parent != upload_dir:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Upload path outside session upload dir")

        def _unlink() -> bool:
            if not candidate.exists():
                return False
            if not candidate.is_file():
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Target is not a file")
            candidate.unlink()
            return True

        removed = await asyncio.to_thread(_unlink)
        return ActionAckResponse(ok=True, message="removed" if removed else "not_found")

    @app.get("/agent/files/roots", response_model=list[FileRootItem])
    async def list_file_roots(_caller: GatewayCaller = Depends(require_gateway_signature)) -> list[FileRootItem]:
        await asyncio.to_thread(engine_provider.sync_workspace_roots_sync)
        return root_registry.list_roots()

    _WS_SKIP_DIR_NAMES = {
        "node_modules",
        "__pycache__",
        ".venv",
        "venv",
        ".dart_tool",
        "$recycle.bin",
        "system volume information",
        "recovery",
        "appdata",
    }

    def _collect_workspace_quick_paths() -> list[WorkspaceQuickPath]:
        seen: set[str] = set()
        items: list[WorkspaceQuickPath] = []

        def _add(label: str, p: Path) -> None:
            try:
                resolved = p.resolve()
                if not resolved.exists() or not resolved.is_dir():
                    return
                if is_sensitive_path(resolved):
                    return
                key = os.path.normcase(str(resolved))
                if key in seen:
                    return
                seen.add(key)
                items.append(WorkspaceQuickPath(label=label, path=str(resolved)))
            except OSError:
                return

        home_dir = Path.home()
        if config.default_workspace:
            default_ws = Path(os.path.expanduser(config.default_workspace))
            if default_ws.exists() and default_ws.is_dir():
                if default_ws.parent != default_ws:
                    _add(f"项目目录 ({default_ws.parent.name or str(default_ws.parent)})", default_ws.parent)
                _add(f"默认工作区 ({default_ws.name or str(default_ws)})", default_ws)
        else:
            scratch_ws = home_dir / ".gemini" / "antigravity" / "scratch"
            if scratch_ws.exists() and scratch_ws.is_dir():
                _add("默认工作区 (scratch)", scratch_ws)

        _add("主目录 (~)", home_dir)
        for sub_name in ("Projects", "projects", "Desktop", "Documents"):
            cand = home_dir / sub_name
            if cand.exists() and cand.is_dir():
                _add(sub_name, cand)

        if os.name == "nt":
            for letter in "CDEFGHIJKLMNOPQRSTUVWXYZ":
                drive = Path(f"{letter}:\\")
                if drive.exists() and drive.is_dir():
                    _add(f"{letter}: 盘", drive)
        else:
            _add("根目录 (/)", Path("/"))
        return items

    @app.get("/agent/workspaces/browse", response_model=WorkspaceBrowseResponse)
    async def browse_workspaces(
        path: str = Query(default=""),
        show_hidden: bool = Query(default=False),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> WorkspaceBrowseResponse:
        await asyncio.to_thread(engine_provider.sync_workspace_roots_sync)

        def _browse() -> WorkspaceBrowseResponse:
            quick_paths = _collect_workspace_quick_paths()
            raw = path.strip()
            if "\x00" in raw:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid path")
            if raw:
                target = Path(os.path.expanduser(raw))
            elif quick_paths:
                target = Path(quick_paths[0].path)
            else:
                target = Path.home()

            try:
                resolved = target.resolve()
            except OSError as exc:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Invalid path: {exc}") from exc

            if not resolved.exists() or not resolved.is_dir():
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Directory not found")
            if is_sensitive_path(resolved):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access to sensitive directory is forbidden")

            registered_norms = {
                os.path.normcase(str(Path(r.path).resolve()))
                for r in root_registry.list_roots()
                if r.path and Path(r.path).exists()
            }

            dirs: list[WorkspaceDirItem] = []
            try:
                for entry in os.scandir(resolved):
                    if not entry.is_dir(follow_symlinks=False):
                        continue
                    name = entry.name
                    if name.lower() in _WS_SKIP_DIR_NAMES:
                        continue
                    if name.startswith(".") and not show_hidden:
                        continue
                    entry_path = Path(entry.path)
                    if is_sensitive_path(entry_path):
                        continue
                    try:
                        entry_norm = os.path.normcase(str(entry_path.resolve()))
                    except OSError:
                        entry_norm = os.path.normcase(str(entry_path))
                    dirs.append(
                        WorkspaceDirItem(
                            name=name,
                            path=str(entry_path),
                            is_registered=entry_norm in registered_norms,
                        )
                    )
            except PermissionError as exc:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Permission denied") from exc
            except OSError as exc:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Failed to list directory: {exc}") from exc

            dirs.sort(key=lambda d: (not d.is_registered, d.name.lower()))
            parent = resolved.parent
            parent_str = "" if parent == resolved else str(parent)
            return WorkspaceBrowseResponse(
                current_path=str(resolved),
                parent_path=parent_str,
                quick_paths=quick_paths,
                directories=dirs[:300],
            )

        return await asyncio.to_thread(_browse)

    @app.post("/agent/workspaces/open", response_model=OpenWorkspaceResponse)
    async def open_or_create_workspace(
        payload: OpenWorkspaceRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> OpenWorkspaceResponse:
        def _open() -> OpenWorkspaceResponse:
            raw_path = payload.path.strip()
            create_name = payload.create_name.strip()
            if "\x00" in raw_path or "\x00" in create_name:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid path")

            try:
                base_dir = Path(os.path.expanduser(raw_path)).resolve()
            except OSError as exc:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Invalid path: {exc}") from exc

            if not base_dir.exists() or not base_dir.is_dir():
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Base directory not found")
            if is_sensitive_path(base_dir):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Sensitive directory is forbidden")

            created = False
            if create_name:
                if (
                    create_name in (".", "..")
                    or "/" in create_name
                    or "\\" in create_name
                    or ":" in create_name
                    or any(ch in create_name for ch in '<>"|?*')
                ):
                    raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid folder name")
                target_dir = (base_dir / create_name).resolve()
                if target_dir.parent != base_dir or is_sensitive_path(target_dir):
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid target directory")
                if not target_dir.exists():
                    try:
                        target_dir.mkdir(parents=False, exist_ok=False)
                        created = True
                    except OSError as exc:
                        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Create folder failed: {exc}") from exc
                elif not target_dir.is_dir():
                    raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="A file with the same name already exists")
            else:
                target_dir = base_dir

            rid = root_registry.register_workspace(target_dir, readonly=False)
            if not rid:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Failed to register workspace")
            return OpenWorkspaceResponse(
                ok=True,
                root_id=rid,
                name=target_dir.name or str(target_dir),
                path=str(target_dir),
                created=created,
            )

        return await asyncio.to_thread(_open)

    @app.get("/agent/files/tree", response_model=FileTreeResponse)
    async def list_files_tree(
        root_id: str = Query(..., min_length=1),
        path: str = Query(default=""),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> FileTreeResponse:
        try:
            return await asyncio.to_thread(root_registry.list_directory, root_id, path)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

    @app.get("/agent/files/content", response_model=FileContentResponse)
    async def read_file_content(
        root_id: str = Query(..., min_length=1),
        path: str = Query(..., min_length=1),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> FileContentResponse:
        try:
            return await asyncio.to_thread(root_registry.read_text_file, root_id, path)
        except BinaryFileError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

    @app.get("/agent/files/session-content", response_model=FileContentResponse)
    async def read_session_referenced_file_content(
        session_id: str = Query(..., min_length=1),
        path: str = Query(..., min_length=1),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> FileContentResponse:
        try:
            cleaned = strip_file_uri(path)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        if not cleaned:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid file path")

        try:
            target = Path(os.path.expanduser(cleaned)).resolve()
        except OSError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Invalid file path: {exc}") from exc

        if is_sensitive_path(target):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access to sensitive file is forbidden")

        # 1. If the file already falls inside any registered root, serve via normal root path
        for root_item in root_registry.list_roots():
            try:
                _, root_path, _ = root_registry.get_root(root_item.id)
                rel = target.relative_to(root_path).as_posix()
                return await asyncio.to_thread(root_registry.read_text_file, root_item.id, rel)
            except (ValueError, SandboxError):
                continue
            except BinaryFileError as exc:
                raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

        # 2. Otherwise verify the exact file was referenced in the active session transcript
        try:
            referenced = await engine_provider.collect_session_referenced_paths(session_id)
        except InvalidSessionIdError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        if os.path.normcase(str(target)) not in referenced:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="File is outside allowed roots and not referenced in current session",
            )

        try:
            return await asyncio.to_thread(
                read_text_file_from_path,
                target,
                root_id="__session__",
                display_path=str(target),
            )
        except BinaryFileError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

    @app.get("/agent/files/preview", response_model=FileContentResponse)
    async def preview_office_file(
        root_id: str = Query(..., min_length=1),
        path: str = Query(..., min_length=1),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> FileContentResponse:
        try:
            target = root_registry.resolve_in_root(root_id, path)
            _, root_path, _ = root_registry.get_root(root_id)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        if not target.exists() or not target.is_file():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="File not found")
        try:
            md_text, truncated = await asyncio.to_thread(extract_office_preview_markdown, target)
        except OfficePreviewError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        stat = target.stat()
        try:
            rel_path = target.relative_to(root_path).as_posix()
        except ValueError:
            rel_path = path.replace("\\", "/")
        return FileContentResponse(
            root_id=root_id,
            path=rel_path,
            name=target.name,
            content=md_text,
            total_lines=len(md_text.splitlines()),
            truncated=truncated,
            size=stat.st_size,
            mtime=stat.st_mtime,
        )

    @app.put("/agent/files/content", response_model=WriteFileContentResponse)
    async def write_file_content(
        payload: WriteFileContentRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> WriteFileContentResponse:
        try:
            return await asyncio.to_thread(
                root_registry.write_text_file,
                payload.root_id,
                payload.path,
                payload.content,
                payload.expected_mtime,
                1048576,
                payload.expected_sha256,
                payload.newline,
                payload.bom,
            )
        except BinaryFileError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

    @app.get("/agent/files/download")
    async def download_file(
        root_id: str = Query(..., min_length=1),
        path: str = Query(..., min_length=1),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> FileResponse:
        try:
            target = root_registry.resolve_in_root(root_id, path)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        if not target.exists() or not target.is_file():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="File not found")
        return FileResponse(target, filename=target.name, content_disposition_type="attachment")

    @app.post("/agent/files/receive-transfer", response_model=FileTransferReceiveResponse)
    async def receive_node_file_transfer(
        request: Request,
        root_id: str = Query(..., min_length=1),
        sub_path: str = Query(default=""),
        filename: str = Query(..., min_length=1),
        overwrite: bool = Query(default=False),
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> FileTransferReceiveResponse:
        safe_name = Path(filename.strip()).name
        if (
            not safe_name
            or safe_name in (".", "..")
            or "\x00" in safe_name
            or any(ch in safe_name for ch in '<>"|?*/\\:')
        ):
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid filename")

        if root_id == "transfer_inbox":
            Path(portal_state["inbox_dir"]).mkdir(parents=True, exist_ok=True)

        try:
            target_dir = root_registry.resolve_in_root(root_id, sub_path)
            _, root_path, is_readonly = root_registry.get_root(root_id)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

        if is_readonly:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Target root directory is read-only")

        if root_id == "brain" and ".system_generated" in sub_path.replace("\\", "/"):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot write into protected brain dir")

        target_dir.mkdir(parents=True, exist_ok=True)
        dest = (target_dir / safe_name).resolve()
        if not dest.is_relative_to(root_path) or is_sensitive_path(dest):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Target file path is forbidden")

        max_transfer_bytes = max(int(config.max_upload_bytes), 512 * 1024 * 1024)
        fd, tmp_name = tempfile.mkstemp(prefix=".tmp_transfer_", dir=str(target_dir))
        tmp_path = Path(tmp_name)
        total_bytes = 0
        try:
            with os.fdopen(fd, "wb") as f:
                async for chunk in request.stream():
                    if not chunk:
                        continue
                    total_bytes += len(chunk)
                    if total_bytes > max_transfer_bytes:
                        raise HTTPException(
                            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                            detail="Transferred file exceeds limit",
                        )
                    await asyncio.to_thread(f.write, chunk)

            if overwrite:
                await asyncio.to_thread(os.replace, tmp_path, dest)
            else:
                def _commit_unique() -> Path:
                    stem = dest.stem
                    suffix = dest.suffix
                    for idx in range(0, 1000):
                        candidate = dest if idx == 0 else (target_dir / f"{stem} ({idx}){suffix}").resolve()
                        if not candidate.is_relative_to(root_path) or is_sensitive_path(candidate):
                            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Target file path is forbidden")
                        try:
                            os.link(tmp_path, candidate)
                            return candidate
                        except FileExistsError:
                            continue
                        except OSError:
                            try:
                                out_fd = os.open(candidate, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
                            except FileExistsError:
                                continue
                            try:
                                with os.fdopen(out_fd, "wb") as out_f, open(tmp_path, "rb") as in_f:
                                    shutil.copyfileobj(in_f, out_f)
                            except BaseException:
                                candidate.unlink(missing_ok=True)
                                raise
                            return candidate
                    raise HTTPException(
                        status_code=status.HTTP_409_CONFLICT,
                        detail="Target file already exists and rename limit exceeded",
                    )

                dest = await asyncio.to_thread(_commit_unique)
        except HTTPException:
            raise
        except OSError as exc:
            raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=f"Write failed: {exc}") from exc
        finally:
            tmp_path.unlink(missing_ok=True)

        rel_path = os.path.relpath(dest, root_path).replace("\\", "/")
        import uuid

        from_node = str(request.query_params.get("from_node") or "").strip()
        _append_portal_inbox(
            PortalInboxItem(
                id=uuid.uuid4().hex[:12],
                direction="received",
                kind="file",
                from_node=from_node,
                title=dest.name,
                file_path=rel_path,
                abs_path=str(dest),
                root_id=root_id,
                size=total_bytes,
                status="ok",
                created_at=time.time(),
                read=False,
            )
        )
        return FileTransferReceiveResponse(
            ok=True,
            root_id=root_id,
            path=rel_path,
            name=dest.name,
            size=total_bytes,
        )

    @app.get("/agent/portal/inbox", response_model=PortalInboxResponse)
    async def get_portal_inbox(
        limit: int = Query(default=100, ge=1, le=200),
        direction: str = Query(default=""),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> PortalInboxResponse:
        unread_count, unread_kind = _portal_unread_summary()
        dir_filter = direction.strip().lower()
        filtered = (
            [it for it in portal_inbox if it.direction == dir_filter]
            if dir_filter in ("received", "sent")
            else list(portal_inbox)
        )
        return PortalInboxResponse(
            items=filtered[:limit],
            unread_count=unread_count,
            latest_unread_kind=unread_kind,  # type: ignore[arg-type]
            transfer_inbox_dir=str(portal_state["inbox_dir"]),
        )

    @app.post("/agent/portal/inbox/text", response_model=PortalInboxItem)
    async def receive_portal_text(
        payload: PortalInboxSendTextRequest,
        caller: GatewayCaller = Depends(require_write_caller),
    ) -> PortalInboxItem:
        import uuid

        clean_text = payload.text.strip()
        if not clean_text:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Text content cannot be empty")
        title = (payload.title or "").strip() or (clean_text.splitlines()[0][:40] if clean_text else "跨节点文字")
        item = PortalInboxItem(
            id=uuid.uuid4().hex[:12],
            direction="received",
            kind="text",
            from_node=(payload.from_node or caller.username or "").strip(),
            title=title,
            content=clean_text,
            size=len(clean_text.encode("utf-8")),
            status="ok",
            created_at=time.time(),
            read=False,
        )
        _append_portal_inbox(item)
        return item

    @app.post("/agent/portal/inbox/read", response_model=PortalInboxResponse)
    async def mark_portal_inbox_read(
        payload: PortalInboxReadRequest | None = None,
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> PortalInboxResponse:
        target_id = (payload.item_id if payload else "").strip()
        changed = False
        for it in portal_inbox:
            if (not target_id or it.id == target_id) and not it.read:
                it.read = True
                changed = True
        if changed:
            _persist_portal_history()
        unread_count, unread_kind = _portal_unread_summary()
        return PortalInboxResponse(
            items=list(portal_inbox),
            unread_count=unread_count,
            latest_unread_kind=unread_kind,  # type: ignore[arg-type]
            transfer_inbox_dir=str(portal_state["inbox_dir"]),
        )

    @app.post("/agent/portal/log", response_model=PortalInboxItem)
    async def append_portal_log(
        payload: PortalLogRecordRequest,
        caller: GatewayCaller = Depends(require_write_caller),
    ) -> PortalInboxItem:
        import uuid

        item = PortalInboxItem(
            id=uuid.uuid4().hex[:12],
            direction=payload.direction,
            kind=payload.kind,
            from_node=(payload.from_node or caller.username or "").strip(),
            to_node=payload.to_node.strip(),
            title=payload.title.strip(),
            content=payload.content,
            file_path=payload.file_path.strip(),
            abs_path=payload.abs_path.strip(),
            root_id=payload.root_id.strip(),
            size=max(0, int(payload.size)),
            status=payload.status,
            error=payload.error.strip(),
            created_at=time.time(),
            read=(payload.direction == "sent"),
        )
        _append_portal_inbox(item)
        return item

    @app.post("/agent/portal/history/clear", response_model=PortalInboxResponse)
    async def clear_portal_history(
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> PortalInboxResponse:
        portal_inbox.clear()
        _persist_portal_history()
        return PortalInboxResponse(
            items=[],
            unread_count=0,
            latest_unread_kind="none",
            transfer_inbox_dir=str(portal_state["inbox_dir"]),
        )

    @app.get("/agent/portal/config", response_model=PortalConfigResponse)
    async def get_portal_config(
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> PortalConfigResponse:
        return PortalConfigResponse(
            transfer_inbox_dir=str(portal_state["inbox_dir"]),
            default_transfer_inbox_dir=str(default_transfer_inbox_dir()),
            is_custom=bool(portal_state["is_custom"]),
            history_file=str(history_file),
            log_count=len(portal_inbox),
        )

    @app.post("/agent/portal/config", response_model=PortalConfigResponse)
    async def update_portal_config(
        payload: PortalConfigUpdateRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> PortalConfigResponse:
        raw = payload.transfer_inbox_dir.strip()
        default_dir = default_transfer_inbox_dir()
        if not raw:
            target_dir = default_dir
            is_custom = False
        else:
            target_dir = Path(os.path.expanduser(raw)).resolve()
            if (
                is_sensitive_path(target_dir)
                or target_dir == target_dir.parent
                or target_dir == Path.home().resolve()
            ):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Target directory is sensitive or too broad and is forbidden",
                )
            if target_dir.exists() and not target_dir.is_dir():
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Target path exists and is not a directory",
                )
            is_custom = target_dir != default_dir

        try:
            target_dir.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Cannot create directory: {exc}",
            ) from exc

        try:
            root_registry.register_root(
                "transfer_inbox",
                target_dir,
                name="跨节点接收目录",
                readonly=False,
            )
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc

        portal_state["inbox_dir"] = target_dir
        portal_state["is_custom"] = is_custom
        config.transfer_inbox_dir = str(target_dir) if is_custom else None

        if config_path is not None and config_path.is_file():
            try:
                raw_cfg = json.loads(config_path.read_text(encoding="utf-8"))
                if isinstance(raw_cfg, dict):
                    if is_custom:
                        raw_cfg["transfer_inbox_dir"] = str(target_dir)
                    else:
                        raw_cfg.pop("transfer_inbox_dir", None)
                    fd_c, tmp_c = tempfile.mkstemp(prefix=f".{config_path.name}.", dir=str(config_path.parent))
                    try:
                        with os.fdopen(fd_c, "w", encoding="utf-8") as cf:
                            cf.write(json.dumps(raw_cfg, ensure_ascii=False, indent=2))
                            cf.flush()
                        os.replace(tmp_c, config_path)
                        tmp_c = ""
                    finally:
                        if tmp_c and os.path.exists(tmp_c):
                            os.unlink(tmp_c)
            except Exception:
                pass

        return PortalConfigResponse(
            transfer_inbox_dir=str(target_dir),
            default_transfer_inbox_dir=str(default_dir),
            is_custom=is_custom,
            history_file=str(history_file),
            log_count=len(portal_inbox),
        )

    _INLINE_MEDIA_MIME = {
        ".html": "text/html; charset=utf-8",
        ".htm": "text/html; charset=utf-8",
        ".pdf": "application/pdf",
        ".svg": "image/svg+xml",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".webp": "image/webp",
        ".gif": "image/gif",
        ".bmp": "image/bmp",
        ".mp4": "video/mp4",
        ".m4v": "video/mp4",
        ".mkv": "video/x-matroska",
        ".webm": "video/webm",
        ".mov": "video/quicktime",
        ".avi": "video/x-msvideo",
        ".3gp": "video/3gpp",
        ".flv": "video/x-flv",
        ".mp3": "audio/mpeg",
        ".wav": "audio/wav",
        ".ogg": "audio/ogg",
        ".opus": "audio/ogg",
        ".m4a": "audio/mp4",
        ".aac": "audio/mp4",
        ".flac": "audio/flac",
    }

    @app.get("/agent/media")
    async def serve_media(
        path: str = Query(..., min_length=1),
        root_id: str | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> FileResponse:
        try:
            _, target = root_registry.resolve_media_path(path, root_id=root_id)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        if not target.exists() or not target.is_file():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Media file not found")
        suffix = target.suffix.lower()
        media_type = _INLINE_MEDIA_MIME.get(suffix) or mimetypes.guess_type(target.name)[0]
        extra_headers: dict[str, str] = {"X-Content-Type-Options": "nosniff"}
        if suffix in (".html", ".htm", ".svg"):
            extra_headers["Content-Security-Policy"] = "default-src 'none'; img-src data: blob:; style-src 'unsafe-inline'; sandbox"
        return FileResponse(
            target,
            media_type=media_type,
            filename=target.name,
            content_disposition_type="inline",
            headers=extra_headers,
        )

    async def _run_git_cmd(cwd: Path, args: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
        proc = await asyncio.create_subprocess_exec(
            "git",
            *args,
            cwd=str(cwd),
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        try:
            out_b, err_b = await asyncio.wait_for(proc.communicate(), timeout=timeout)
        except BaseException:
            if proc.returncode is None:
                try:
                    proc.kill()
                except ProcessLookupError:
                    pass
                try:
                    await asyncio.wait_for(proc.wait(), timeout=2.0)
                except Exception:
                    pass
            raise
        return (
            proc.returncode or 0,
            out_b.decode("utf-8", errors="replace").strip(),
            err_b.decode("utf-8", errors="replace").strip(),
        )

    @app.get("/agent/git/repos", response_model=GitReposResponse)
    async def list_git_repos(_caller: GatewayCaller = Depends(require_gateway_signature)) -> GitReposResponse:
        candidates: list[tuple[str, str, str, Path]] = []
        seen_paths: set[str] = set()

        roots = root_registry.list_roots()
        # Register direct non-brain roots first so explicit ws_* roots take precedence over parent scans.
        for item in roots:
            if item.id == "brain":
                continue
            p = Path(item.path).resolve()
            norm = os.path.normcase(str(p))
            if (p / ".git").exists() and not is_sensitive_path(p) and norm not in seen_paths:
                seen_paths.add(norm)
                candidates.append((item.id, "", item.name or p.name, p))

        # Scan direct children of scratch / home roots for unregistered local git repositories.
        for item in roots:
            if item.id not in ("scratch", "home"):
                continue
            base_dir = Path(item.path).resolve()
            if not base_dir.is_dir():
                continue
            try:
                entries = list(os.scandir(base_dir))
            except OSError:
                continue
            for entry in entries:
                if entry.name.startswith("."):
                    continue
                try:
                    if not entry.is_dir(follow_symlinks=False):
                        continue
                    child_p = Path(entry.path).resolve()
                    norm = os.path.normcase(str(child_p))
                    if norm in seen_paths or is_sensitive_path(child_p):
                        continue
                    if (child_p / ".git").exists():
                        seen_paths.add(norm)
                        candidates.append((item.id, entry.name, entry.name, child_p))
                except OSError:
                    continue

        async def _probe_repo(root_id: str, sub_path: str, name: str, repo_dir: Path) -> GitRepoItem | None:
            try:
                rc_b, branch_out, _ = await _run_git_cmd(repo_dir, ["rev-parse", "--abbrev-ref", "HEAD"], timeout=3.0)
                branch = branch_out if rc_b == 0 else ""
                _, status_out, _ = await _run_git_cmd(repo_dir, ["status", "--short"], timeout=3.0)
                changes = len([ln for ln in status_out.splitlines() if ln.strip()]) if status_out else 0
                repo_key = f"{root_id}/{sub_path}" if sub_path else root_id
                return GitRepoItem(
                    id=repo_key,
                    root_id=root_id,
                    sub_path=sub_path,
                    name=name,
                    branch=branch,
                    change_count=changes,
                )
            except Exception:
                return None

        probed = await asyncio.gather(*[_probe_repo(rid, sub, nm, dp) for rid, sub, nm, dp in candidates])
        repos = [r for r in probed if r is not None]
        repos.sort(key=lambda r: (0 if r.change_count > 0 else 1, -r.change_count, r.name.lower()))
        return GitReposResponse(repos=repos)

    @app.get("/agent/git/diff", response_model=GitDiffResponse)
    async def get_git_diff(
        root_id: str = Query(..., min_length=1),
        sub_path: str = Query(default=""),
        scope: Literal["uncommitted", "head"] = Query(default="uncommitted"),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> GitDiffResponse:
        try:
            ws_dir = root_registry.resolve_in_root(root_id, sub_path)
        except SandboxError as exc:
            raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
        if not ws_dir.exists() or not ws_dir.is_dir():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Workspace directory not found")

        try:
            git_rc, is_tree_out, _ = await _run_git_cmd(ws_dir, ["rev-parse", "--is-inside-work-tree"])
            if git_rc != 0 or is_tree_out.lower() != "true":
                return GitDiffResponse(
                    root_id=root_id,
                    workspace=str(ws_dir),
                    status="",
                    diff="Not a Git repository",
                )
            _, status_out, _ = await _run_git_cmd(ws_dir, ["status", "--short"])
            if scope == "head":
                rc, diff_out, diff_err = await _run_git_cmd(ws_dir, ["show", "--stat", "--patch", "HEAD"])
                if rc != 0:
                    diff_out = "No commits yet" if ("unknown revision" in diff_err or "bad default revision" in diff_err) else diff_err
            else:
                rc, diff_out, diff_err = await _run_git_cmd(ws_dir, ["diff", "HEAD"])
                if rc != 0:
                    _, diff_out, _ = await _run_git_cmd(ws_dir, ["diff"])
                    if not diff_out and diff_err and "ambiguous argument 'HEAD'" not in diff_err:
                        diff_out = diff_err
        except Exception as exc:
            status_out = ""
            diff_out = f"Git diff failed: {exc}"

        return GitDiffResponse(
            root_id=root_id,
            workspace=str(ws_dir),
            status=status_out,
            diff=diff_out,
        )

    @app.get("/agent/quota", response_model=QuotaResponse)
    async def get_quota(
        force: bool = Query(default=False),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> QuotaResponse:
        return await engine_provider.fetch_quota(force=force)

    @app.get("/agent/models", response_model=ModelsResponse)
    async def get_models(_caller: GatewayCaller = Depends(require_gateway_signature)) -> ModelsResponse:
        return await engine_provider.fetch_models()

    @app.get("/agent/extensions", response_model=NodeExtensionsResponse)
    async def get_node_extensions(
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> NodeExtensionsResponse:
        return await engine_provider.get_extensions()

    @app.post("/agent/extensions/mcp/toggle", response_model=ActionAckResponse)
    async def toggle_node_mcp(
        payload: McpToggleRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        return await engine_provider.toggle_mcp_server(payload.server_name, payload.enabled)

    @app.post("/agent/extensions/mcp/refresh", response_model=ActionAckResponse)
    async def refresh_node_mcp(
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        return await engine_provider.refresh_mcp_servers()

    @app.post("/agent/extensions/oauth/start", response_model=RemoteOAuthStartResponse)
    async def start_node_remote_oauth(
        payload: RemoteOAuthStartRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> RemoteOAuthStartResponse:
        return await engine_provider.start_remote_oauth(
            name=payload.name,
            target_type=payload.target_type,
            provider=payload.provider,
        )

    @app.post("/agent/extensions/oauth/complete", response_model=ActionAckResponse)
    async def complete_node_remote_oauth(
        payload: RemoteOAuthCompleteRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        return await engine_provider.complete_remote_oauth(
            name=payload.name,
            target_type=payload.target_type,
            code_or_url=payload.code_or_url,
            state=payload.state,
        )

    @app.post("/agent/account/oauth/start", response_model=RemoteOAuthStartResponse)
    async def start_account_oauth_switch(
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> RemoteOAuthStartResponse:
        return await engine_provider.start_account_oauth_switch()

    @app.post("/agent/account/oauth/complete", response_model=ActionAckResponse)
    async def complete_account_oauth_switch(
        payload: AccountOAuthCompleteRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        return await engine_provider.complete_account_oauth_switch(
            payload.code_or_url,
            auto_restart_engine=payload.auto_restart_engine,
        )

    @app.post("/agent/account/oauth/relay", response_model=ActionAckResponse)
    async def relay_account_oauth_callback(
        payload: AccountOAuthRelayRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        return await engine_provider.relay_local_oauth_callback(payload.callback_url)

    @app.post("/agent/engine/restart", response_model=ActionAckResponse)
    async def restart_engine_app(
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> ActionAckResponse:
        return await engine_provider.restart_engine_app()

    @app.websocket("/agent/ws/events")
    async def ws_events(websocket: WebSocket) -> None:
        caller = verify_ws_gateway_signature(websocket, config.internal_secret)
        if caller is None:
            await websocket.close(code=4401, reason="Invalid internal signature")
            return
        await websocket.accept()
        init_sid = (websocket.query_params.get("session_id") or "").strip()
        if init_sid:
            init_since: int | None = None
            raw_since = (websocket.query_params.get("since_step") or "").strip()
            if raw_since:
                try:
                    init_since = int(raw_since)
                except ValueError:
                    init_since = None
            await event_hub.subscribe(websocket, init_sid, since_step=init_since)
        try:
            while True:
                raw_text = await websocket.receive_text()
                try:
                    msg = json.loads(raw_text)
                except Exception:
                    await websocket.send_text(
                        WsEventError(code="bad_json", message="Invalid JSON frame").model_dump_json()
                    )
                    continue
                if not isinstance(msg, dict):
                    continue
                cmd_type = msg.get("type")
                if cmd_type == "ping":
                    await event_hub.send_pong(websocket)
                elif cmd_type == "subscribe":
                    sid = str(msg.get("session_id", ""))
                    since_step = msg.get("since_step")
                    since_int = int(since_step) if isinstance(since_step, int) else None
                    await event_hub.subscribe(websocket, sid, since_step=since_int)
                elif cmd_type == "unsubscribe":
                    sid = str(msg.get("session_id", ""))
                    await event_hub.unsubscribe(websocket, sid)
                else:
                    await websocket.send_text(
                        WsEventError(code="unknown_command", message=f"Unsupported command: {cmd_type}").model_dump_json()
                    )
        except WebSocketDisconnect:
            pass
        finally:
            await event_hub.remove_connection(websocket)

    @app.websocket("/agent/ws/terminal")
    async def ws_terminal(websocket: WebSocket) -> None:
        caller = verify_ws_gateway_signature(websocket, config.internal_secret)
        if caller is None:
            await websocket.close(code=4401, reason="Invalid internal signature")
            return
        if not caller.can_write:
            await websocket.close(code=4403, reason="Write permission required for terminal")
            return
        if not config.enable_terminal:
            await websocket.close(code=4403, reason="Terminal disabled on this node")
            return
        if not terminal_manager.can_open():
            await websocket.close(code=4429, reason="Too many active terminal sessions")
            return

        qp = websocket.query_params
        try:
            cols = int(qp.get("cols", "96"))
        except ValueError:
            cols = 96
        try:
            rows = int(qp.get("rows", "28"))
        except ValueError:
            rows = 28

        raw_cwd = (qp.get("cwd") or "").strip()
        raw_elevated = (qp.get("elevated") or "").strip().lower()
        want_elevated = raw_elevated in ("1", "true", "yes")
        if want_elevated and caller.role != "admin":
            await websocket.close(code=4403, reason="Admin privilege required for elevated terminal")
            return
        target_cwd = engine_provider.default_workspace
        if raw_cwd:
            cand = Path(os.path.expanduser(raw_cwd))
            if cand.exists() and cand.is_dir():
                target_cwd = cand

        host_os = resolve_host_os()
        terminal_platform = "windows" if host_os == "windows" else "deck"

        await websocket.accept()
        session = PtySession(
            cwd=target_cwd,
            cols=cols,
            rows=rows,
            platform_name=terminal_platform,
            elevated=want_elevated and caller.role == "admin",
        )
        out_queue: asyncio.Queue[dict[str, Any]] = asyncio.Queue(maxsize=256)
        loop = asyncio.get_running_loop()

        def _enqueue(evt: dict[str, Any]) -> None:
            try:
                out_queue.put_nowait(evt)
            except asyncio.QueueFull:
                try:
                    out_queue.get_nowait()
                except asyncio.QueueEmpty:
                    pass
                try:
                    out_queue.put_nowait(evt)
                except asyncio.QueueFull:
                    pass

        try:
            session.start(
                loop,
                on_output=lambda text: _enqueue({"type": "output", "data": text}),
                on_exit=lambda code: _enqueue({"type": "exit", "code": code}),
            )
        except TerminalUnavailableError as exc:
            await websocket.send_text(json.dumps({"type": "error", "message": str(exc)}, ensure_ascii=False))
            await websocket.close(code=4500, reason="Terminal unavailable")
            return
        except Exception as exc:
            await websocket.send_text(json.dumps({"type": "error", "message": f"启动终端失败: {exc}"}, ensure_ascii=False))
            await websocket.close(code=4500, reason="Terminal start error")
            return

        terminal_manager.register(session)
        await websocket.send_text(
            json.dumps(
                {
                    "type": "ready",
                    "shell": session.shell_name,
                    "cwd": str(session.cwd),
                    "platform": terminal_platform,
                    "os": host_os,
                    "engine": engine_provider.engine_type,
                    "cols": session.cols,
                    "rows": session.rows,
                },
                ensure_ascii=False,
            )
        )

        async def _pump_pty_to_ws() -> None:
            while True:
                evt = await out_queue.get()
                await websocket.send_text(json.dumps(evt, ensure_ascii=False))
                if evt.get("type") == "exit":
                    break

        async def _pump_ws_to_pty() -> None:
            while True:
                raw_text = await websocket.receive_text()
                try:
                    msg = json.loads(raw_text)
                except Exception:
                    continue
                if not isinstance(msg, dict):
                    continue
                cmd_type = str(msg.get("type") or "").strip().lower()
                if cmd_type == "input":
                    data = msg.get("data")
                    if isinstance(data, str) and data:
                        session.write(data)
                elif cmd_type == "resize":
                    try:
                        c = int(msg.get("cols", session.cols))
                        r = int(msg.get("rows", session.rows))
                        session.resize(c, r)
                    except (TypeError, ValueError):
                        pass
                elif cmd_type == "ping":
                    await websocket.send_text(json.dumps({"type": "pong"}))

        t_out = asyncio.create_task(_pump_pty_to_ws())
        t_in = asyncio.create_task(_pump_ws_to_pty())
        try:
            done, pending = await asyncio.wait({t_out, t_in}, return_when=asyncio.FIRST_COMPLETED)
            for task in pending:
                task.cancel()
            await asyncio.gather(*pending, return_exceptions=True)
            for task in done:
                if not task.cancelled():
                    _ = task.exception()
        except WebSocketDisconnect:
            pass
        finally:
            terminal_manager.unregister(session)
            session.close()
            try:
                await websocket.close()
            except Exception:
                pass

    @app.get("/agent/power/status", response_model=NodePowerStatusResponse)
    async def get_power_status(
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> NodePowerStatusResponse:
        return await node_power_manager.refresh_status()

    @app.post("/agent/power/schedule", response_model=NodePowerStatusResponse)
    async def schedule_power_action(
        payload: NodePowerScheduleRequest,
        caller: GatewayCaller = Depends(require_write_caller),
    ) -> NodePowerStatusResponse:
        try:
            return await node_power_manager.schedule(
                action=payload.action,
                armed_by=caller.username,
                settle_seconds=payload.settle_seconds,
                countdown_seconds=payload.countdown_seconds,
            )
        except PermissionError as exc:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc)) from exc

    @app.post("/agent/power/cancel", response_model=NodePowerStatusResponse)
    async def cancel_power_action(
        caller: GatewayCaller = Depends(require_write_caller),
    ) -> NodePowerStatusResponse:
        return await node_power_manager.cancel(reason=f"已由 {caller.username or '用户'} 取消自动电源预约")

    @app.post("/agent/power/execute", response_model=NodePowerStatusResponse)
    async def execute_power_action(
        payload: NodePowerExecuteRequest,
        caller: GatewayCaller = Depends(require_write_caller),
    ) -> NodePowerStatusResponse:
        try:
            return await node_power_manager.execute_now(
                action=payload.action,
                requested_by=caller.username,
            )
        except PermissionError as exc:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(exc)) from exc

    @app.get("/agent/automations", response_model=AutomationListResponse)
    async def list_automations(
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> AutomationListResponse:
        try:
            return await asyncio.to_thread(store_automations.list_automations)
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/agent/automations", response_model=AutomationItem)
    async def create_automation(
        payload: AutomationUpsertRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> AutomationItem:
        try:
            return await asyncio.to_thread(store_automations.create_automation, payload)
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.put("/agent/automations/{aid}", response_model=AutomationItem)
    async def update_automation(
        aid: str,
        payload: AutomationUpsertRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> AutomationItem:
        try:
            return await asyncio.to_thread(store_automations.update_automation, aid, payload)
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/agent/automations/{aid}/toggle", response_model=AutomationItem)
    async def toggle_automation(
        aid: str,
        payload: AutomationToggleRequest,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> AutomationItem:
        try:
            return await asyncio.to_thread(store_automations.toggle_automation, aid, payload.enabled)
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.delete("/agent/automations/{aid}", response_model=ActionAckResponse)
    async def delete_automation(
        aid: str,
        _caller: GatewayCaller = Depends(require_delete_caller),
    ) -> ActionAckResponse:
        try:
            await asyncio.to_thread(store_automations.delete_automation, aid)
            return ActionAckResponse(ok=True, message=f"已删除自动化 {aid}")
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.get("/agent/automations/{aid}/logs", response_model=AutomationLogsResponse)
    async def get_automation_logs(
        aid: str,
        tail: int = Query(default=80, ge=1, le=500),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> AutomationLogsResponse:
        try:
            return await asyncio.to_thread(store_automations.get_logs, aid, tail=tail)
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/agent/automations/{aid}/run", response_model=CreateSessionResponse)
    async def run_automation_now(
        aid: str,
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> CreateSessionResponse:
        try:
            item = await asyncio.to_thread(store_automations.get_automation, aid)
        except AutomationError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc
        if not item.prompt.strip():
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="该自动化未配置执行指令 Prompt")
        return await engine_provider.create_session(
            content=item.prompt,
            workspace_path=item.workspace_path,
        )

    def _get_assistant_service() -> AssistantService:
        svc = getattr(app.state, "assistant_service", None)
        if svc is None:
            svc = AssistantService.from_config(config.extensions.assistant)
            app.state.assistant_service = svc
        return svc

    def _parse_plugins_filter(raw: str | None) -> set[str] | None:
        if raw is None:
            return None
        return {p.strip().lower() for p in raw.split(",") if p.strip()}

    @app.get("/agent/assistant/overview")
    async def get_assistant_overview(
        refresh_quota: bool = Query(default=False),
        plugins: str | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> dict[str, Any]:
        svc = _get_assistant_service()
        return await svc.get_overview(
            refresh_quota=refresh_quota,
            allowed_plugins=_parse_plugins_filter(plugins),
        )

    @app.post("/agent/assistant/action")
    async def run_assistant_action(
        payload: dict[str, Any] = Body(default_factory=dict),
        plugins: str | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> dict[str, Any]:
        svc = _get_assistant_service()
        action = str(payload.get("action") or "").strip()
        return await svc.run_action(
            action,
            payload,
            allowed_plugins=_parse_plugins_filter(plugins),
        )

    @app.get("/agent/assistant/settings")
    async def get_assistant_settings(
        plugins: str | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_gateway_signature),
    ) -> dict[str, Any]:
        svc = _get_assistant_service()
        return await svc.get_settings(allowed_plugins=_parse_plugins_filter(plugins))

    @app.put("/agent/assistant/settings")
    async def update_assistant_settings(
        payload: dict[str, Any] = Body(default_factory=dict),
        plugins: str | None = Query(default=None),
        _caller: GatewayCaller = Depends(require_write_caller),
    ) -> dict[str, Any]:
        svc = _get_assistant_service()
        plugin = str(payload.get("plugin") or "").strip()
        data = payload.get("data") if isinstance(payload.get("data"), dict) else {}
        return await svc.update_settings(
            plugin,
            data,
            allowed_plugins=_parse_plugins_filter(plugins),
        )

    return app
