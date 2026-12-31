"""Windows Antigravity EngineProvider using async Connect-RPC and agentapi CLI."""

from __future__ import annotations

import asyncio
import glob
import json
import logging
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal

import httpx

from agy_hub.agent.approvals import build_user_interaction_payload, extract_pending_approvals
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.base import (
    BaseEngineProvider,
    BtwBranchNotFoundError,
    mask_account_email,
)
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.transcript import parse_all_workspace_paths, read_conversation_db_max_step_index
from agy_hub.common.schemas import (
    ActionAckResponse,
    ApprovalDecisionRequest,
    ApprovalDecisionResponse,
    BtwBranchListResponse,
    BtwBranchMessage,
    BtwBranchMessagesResponse,
    BtwBranchSummary,
    BtwHistoryItem,
    BtwQuestionResponse,
    ContextLastTurnUsage,
    ContextTokenGroup,
    ContextWindowUsage,
    CreateSessionResponse,
    DeleteSessionResponse,
    ForkSessionResponse,
    McpServerItem,
    ModelOption,
    ModelsResponse,
    NodeExtensionsResponse,
    NodePluginItem,
    NodeSkillItem,
    PinSessionResponse,
    QuotaBucket,
    QuotaGroup,
    QuotaResponse,
    RemoteOAuthStartResponse,
    RenameSessionResponse,
    RestoreSessionResponse,
    RevertPreviewFile,
    RevertPreviewResponse,
    RevertSessionResponse,
    TokenUsageBucket,
    TokenUsageSummary,
    ToolApprovalItem,
)

logger = logging.getLogger(__name__)

_MODEL_ALIAS_MAP = {
    "sonnet": "claude-sonnet-4-6",
    "pro": "gemini-2.5-pro",
    "flash": "gemini-3.8-flash-high",
    "flash_lite": "gemini-3.5-flash-lite",
}


class WindowsEngineProvider(BaseEngineProvider):
    platform_name = "windows"
    engine_type = "ide"
    supports_tool_approval = True
    supports_rewind = True

    @staticmethod
    def _discover_app_storage_path(explicit: str | None = None) -> Path:
        if explicit:
            return Path(os.path.expanduser(explicit))
        if sys.platform == "win32":
            return Path.home() / "AppData" / "Roaming" / "Antigravity" / "app_storage.json"
        xdg_cfg = os.environ.get("XDG_CONFIG_HOME", "").strip()
        base_cfg = Path(os.path.expanduser(xdg_cfg)) if xdg_cfg else (Path.home() / ".config")
        return base_cfg / "Antigravity" / "app_storage.json"

    @staticmethod
    def _discover_language_server_exe(
        explicit: str | None = None,
        hub: dict[str, Any] | None = None,
    ) -> Path:
        if explicit:
            return Path(os.path.expanduser(explicit))
        if sys.platform == "win32":
            candidates: list[Path] = []
            local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
            if local_app_data:
                candidates.append(Path(local_app_data) / "Programs" / "antigravity" / "resources" / "bin" / "language_server.exe")
            candidates.append(Path.home() / "AppData" / "Local" / "Programs" / "antigravity" / "resources" / "bin" / "language_server.exe")
            for cand in candidates:
                if cand.is_file():
                    return cand
            for name in ("language_server.exe", "language_server"):
                found = shutil.which(name)
                if found:
                    return Path(found)
            return Path.home() / "AppData" / "Local" / "Programs" / "antigravity" / "resources" / "bin" / "language_server.exe"

        # Linux: inspect active hub pid first if available, then PATH and common install locations
        pid = hub.get("pid") if isinstance(hub, dict) else None
        if isinstance(pid, int) and pid > 0:
            proc_exe = Path(f"/proc/{pid}/exe")
            try:
                resolved = proc_exe.resolve(strict=True)
                if resolved.is_file():
                    return resolved
            except OSError:
                pass
        for name in ("language_server", "language_server_linux_x64"):
            found = shutil.which(name)
            if found:
                return Path(found)
        for cand in (
            Path("/usr/share/antigravity/resources/app/extensions/antigravity/bin/language_server_linux_x64"),
            Path("/usr/share/antigravity/resources/bin/language_server"),
            Path("/opt/antigravity/resources/bin/language_server"),
            Path.home() / ".local" / "share" / "antigravity" / "resources" / "bin" / "language_server",
        ):
            if cand.is_file():
                return cand
        return Path("/usr/share/antigravity/resources/bin/language_server")

    def __init__(
        self,
        config: AgentConfig,
        registry: RootRegistry,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._brain_dir = (
            Path(os.path.expanduser(config.brain_dir)).resolve()
            if config.brain_dir
            else (Path.home() / ".gemini" / "antigravity" / "brain").resolve()
        )
        self._db_path = (
            Path(os.path.expanduser(config.db_path)).resolve()
            if config.db_path
            else (Path.home() / ".gemini" / "antigravity" / "conversation_summaries.db").resolve()
        )
        self._default_workspace = (
            Path(os.path.expanduser(config.default_workspace)).resolve()
            if config.default_workspace
            else (Path.home() / ".gemini" / "antigravity" / "scratch").resolve()
        )
        self._daemon_dir = (
            Path(os.path.expanduser(config.daemon_dir)).resolve()
            if config.daemon_dir
            else (Path.home() / ".gemini" / "antigravity" / "daemon").resolve()
        )
        self._ls_exe = self._discover_language_server_exe(config.language_server_exe)
        self._app_storage_path = self._discover_app_storage_path(config.app_storage_path)
        self._owned_client = http_client is None
        self._http_client = http_client or httpx.AsyncClient(timeout=6.0)
        self._hub_cache: dict[str, Any] | None = None
        self._hub_cache_ts: float = 0.0
        self._model_catalog_cache: ModelsResponse | None = None
        self._model_id_to_alias: dict[str, dict[str, Any]] = {}
        self._enum_num_to_model_id: dict[int, str] = {}
        self._btw_index_path = self._brain_dir.parent / "btw_branches.json"
        self._btw_hidden_ids_cache: set[str] | None = None
        self._btw_index_lock = threading.RLock()
        self._orchestrator_by_core: dict[str, str] = {}
        self._last_models_sync: float = 0.0
        self._context_gm_offsets: dict[str, int] = {}
        self._context_cache: dict[str, tuple[float, ContextWindowUsage | None]] = {}
        self._session_token_cache: dict[str, dict[str, Any]] = {}
        self._auto_launch_lock = asyncio.Lock()
        self._last_auto_launch_ts: float = 0.0
        super().__init__(config, registry)

    @property
    def brain_dir(self) -> Path:
        return self._brain_dir

    @property
    def db_path(self) -> Path:
        return self._db_path

    @property
    def default_workspace(self) -> Path:
        return self._default_workspace

    async def aclose(self) -> None:
        if self._owned_client:
            await self._http_client.aclose()
        await super().aclose()

    @staticmethod
    def _is_port_reachable(port: int, timeout: float = 0.08) -> bool:
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=timeout):
                return True
        except OSError:
            return False

    def _discover_hub_sync(self) -> dict[str, Any] | None:
        now = time.time()
        if self._hub_cache and (now - self._hub_cache_ts) < 3.0:
            return self._hub_cache
        files = glob.glob(str(self._daemon_dir / "hub_*.json"))
        if not files:
            self._hub_cache = None
            return None
        files.sort(key=os.path.getmtime, reverse=True)
        first_valid: dict[str, Any] | None = None
        for fpath in files:
            try:
                data = json.loads(Path(fpath).read_text(encoding="utf-8"))
                port = data.get("httpPort") or data.get("port")
                csrf = data.get("csrfToken") or data.get("csrf_token")
                if port and csrf:
                    candidate = {"port": int(port), "csrf_token": str(csrf), "pid": data.get("pid")}
                    if first_valid is None:
                        first_valid = candidate
                    if self._is_port_reachable(candidate["port"]):
                        self._hub_cache = candidate
                        self._hub_cache_ts = now
                        return candidate
            except Exception:
                continue
        if first_valid is not None:
            self._hub_cache = first_valid
            self._hub_cache_ts = now
            return first_valid
        self._hub_cache = None
        return None

    def _build_agentapi_env(self, hub: dict[str, Any] | None) -> dict[str, str]:
        env = os.environ.copy()
        if hub and hub.get("port"):
            env["ANTIGRAVITY_LS_ADDRESS"] = f"localhost:{hub['port']}"
        if hub and hub.get("csrf_token"):
            env["ANTIGRAVITY_CSRF_TOKEN"] = str(hub["csrf_token"])
        return env

    async def _rpc_post(self, method_name: str, payload: dict[str, Any], timeout: float = 5.0) -> dict[str, Any] | None:
        hub = await asyncio.to_thread(self._discover_hub_sync)
        if not hub:
            return None
        url = f"http://127.0.0.1:{hub['port']}/exa.language_server_pb.LanguageServerService/{method_name}"
        headers = {
            "Content-Type": "application/json",
            "x-codeium-csrf-token": hub["csrf_token"],
        }
        resp = await self._http_client.post(url, json=payload, headers=headers, timeout=timeout)
        resp.raise_for_status()
        return resp.json() if resp.content else {}

    async def _conversation_rpc_post(
        self,
        method_name: str,
        payload: dict[str, Any],
        timeout: float = 5.0,
    ) -> dict[str, Any] | None:
        hub = await asyncio.to_thread(self._discover_hub_sync)
        if not hub:
            return None
        url = f"http://127.0.0.1:{hub['port']}/product.v1.ConversationService/{method_name}"
        headers = {
            "Content-Type": "application/json",
            "Connect-Protocol-Version": "1",
            "x-antigravity-csrf-token": hub["csrf_token"],
        }
        resp = await self._http_client.post(url, json=payload, headers=headers, timeout=timeout)
        resp.raise_for_status()
        return resp.json() if resp.content else {}

    async def is_engine_alive(self) -> bool:
        hub = await asyncio.to_thread(self._discover_hub_sync)
        if not hub:
            return False
        try:
            reader, writer = await asyncio.wait_for(
                asyncio.open_connection("127.0.0.1", hub["port"]),
                timeout=0.5,
            )
            writer.close()
            await writer.wait_closed()
            return True
        except Exception:
            return False

    async def get_engine_health_detail(self) -> tuple[bool, str, str]:
        if await self.is_engine_alive():
            return True, "ok", ""
        return False, "ide_not_running", "Antigravity IDE LanguageServer is not running"

    def get_pinned_order(self) -> list[str]:
        if not self._app_storage_path.exists():
            return []
        try:
            data = json.loads(self._app_storage_path.read_text(encoding="utf-8"))
            raw_pinned = data.get("pinned_conversations_order", "[]")
            if isinstance(raw_pinned, str):
                parsed = json.loads(raw_pinned)
                return [str(x) for x in parsed if x] if isinstance(parsed, list) else []
            if isinstance(raw_pinned, list):
                return [str(x) for x in raw_pinned if x]
        except Exception:
            pass
        return []

    def get_pinned_session_ids(self) -> set[str]:
        """Use ~/.gemini/antigravity/annotations/*.pbtxt as authoritative source.

        app_storage.json's pinned_conversations_order is only a desktop ordering cache
        that retains unpinned IDs; only fall back to it when annotations dir is absent.
        """
        if self.annotations_dir.exists() and self.annotations_dir.is_dir():
            return super().get_pinned_session_ids()
        return set(self.get_pinned_order())

    def _sync_app_storage_pinned_order_sync(self, session_id: str, pinned: bool) -> None:
        if not self._app_storage_path.exists():
            return
        try:
            data = json.loads(self._app_storage_path.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                return
            raw_pinned = data.get("pinned_conversations_order", "[]")
            was_str = isinstance(raw_pinned, str)
            order: list[str] = []
            if was_str:
                parsed = json.loads(raw_pinned)
                if isinstance(parsed, list):
                    order = [str(x) for x in parsed if x]
            elif isinstance(raw_pinned, list):
                order = [str(x) for x in raw_pinned if x]

            if pinned:
                if session_id not in order:
                    order.insert(0, session_id)
            else:
                order = [x for x in order if x != session_id]

            data["pinned_conversations_order"] = json.dumps(order, ensure_ascii=False) if was_str else order
            tmp_path = self._app_storage_path.with_suffix(".json.tmp")
            tmp_path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
            os.replace(tmp_path, self._app_storage_path)
        except Exception as exc:
            logger.debug("Sync pinned_conversations_order skipped: %s", exc)

    async def set_session_pinned(self, session_id: str, pinned: bool) -> PinSessionResponse:
        sid = self.validate_session_id(session_id)
        rpc_ok = False
        try:
            resp = await self._conversation_rpc_post(
                "UpdateConversation",
                {
                    "conversationId": sid,
                    "annotations": {"pinned": pinned},
                },
                timeout=5.0,
            )
            if isinstance(resp, dict):
                rpc_ok = True
        except Exception as exc:
            logger.warning("ConversationService UpdateConversation(pinned=%s) failed for %s: %s", pinned, sid, exc)

        if not rpc_ok:
            await asyncio.to_thread(self._update_annotation_pinned_sync, sid, pinned)
        await asyncio.to_thread(self._sync_app_storage_pinned_order_sync, sid, pinned)
        return PinSessionResponse(
            ok=True,
            session_id=sid,
            is_pinned=pinned,
            message=("已置顶并同步至桌面端" if rpc_ok else "已置顶会话")
            if pinned
            else ("已取消置顶并同步至桌面端" if rpc_ok else "已取消置顶"),
        )

    async def rename_session(self, session_id: str, title: str) -> RenameSessionResponse:
        sid = self.validate_session_id(session_id)
        clean_title = self._normalize_session_title(title)
        rpc_ok = False
        try:
            resp = await self._conversation_rpc_post(
                "UpdateConversation",
                {
                    "conversationId": sid,
                    "annotations": {"title": clean_title},
                },
                timeout=5.0,
            )
            if isinstance(resp, dict):
                rpc_ok = True
        except Exception as exc:
            logger.warning("ConversationService UpdateConversation(title) failed for %s: %s", sid, exc)

        if not rpc_ok:
            await asyncio.to_thread(self._update_annotation_title_sync, sid, clean_title)
        return RenameSessionResponse(
            ok=True,
            session_id=sid,
            title=clean_title,
            message="已重命名会话" if not rpc_ok else "已重命名并同步至桌面端",
        )

    async def archive_session(self, session_id: str, purge_disk: bool = False) -> DeleteSessionResponse:
        sid = self.validate_session_id(session_id)
        if purge_disk:
            rpc_ok = False
            try:
                resp = await self._conversation_rpc_post(
                    "DeleteConversation",
                    {"conversationId": sid},
                    timeout=8.0,
                )
                if isinstance(resp, dict):
                    rpc_ok = True
            except Exception as exc:
                logger.warning("ConversationService DeleteConversation failed for %s: %s", sid, exc)
            await asyncio.to_thread(self._purge_session_files_sync, sid)
            await asyncio.to_thread(self._sync_app_storage_pinned_order_sync, sid, False)
            orphan_branches = await asyncio.to_thread(self._pop_parent_btw_branches_sync, sid)
            if orphan_branches:
                await self._cleanup_btw_branch_trajectories(orphan_branches)
            return DeleteSessionResponse(
                ok=True,
                session_id=sid,
                archived=False,
                message="已永久删除会话" if not rpc_ok else "已永久删除并同步至桌面端",
            )

        rpc_ok = False
        try:
            resp = await self._conversation_rpc_post(
                "UpdateConversation",
                {
                    "conversationId": sid,
                    "annotations": {"archived": True},
                },
                timeout=5.0,
            )
            if isinstance(resp, dict):
                rpc_ok = True
        except Exception as exc:
            logger.warning("ConversationService UpdateConversation(archived=True) failed for %s: %s", sid, exc)

        if not rpc_ok:
            await asyncio.to_thread(self._update_annotation_archived_sync, sid, True)
        archived = await asyncio.to_thread(self._load_archived_ids)
        archived.add(sid)
        await asyncio.to_thread(self._save_archived_ids, archived)
        return DeleteSessionResponse(
            ok=True,
            session_id=sid,
            archived=True,
            message="已归档会话",
        )

    async def restore_session(self, session_id: str) -> RestoreSessionResponse:
        sid = self.validate_session_id(session_id)
        rpc_ok = False
        try:
            resp = await self._conversation_rpc_post(
                "UpdateConversation",
                {
                    "conversationId": sid,
                    "annotations": {"archived": False},
                },
                timeout=5.0,
            )
            if isinstance(resp, dict):
                rpc_ok = True
        except Exception as exc:
            logger.warning("ConversationService UpdateConversation(archived=False) failed for %s: %s", sid, exc)

        if not rpc_ok:
            await asyncio.to_thread(self._update_annotation_archived_sync, sid, False)
        archived = await asyncio.to_thread(self._load_archived_ids)
        if sid in archived:
            archived.discard(sid)
            await asyncio.to_thread(self._save_archived_ids, archived)
        return RestoreSessionResponse(
            ok=True,
            session_id=sid,
            archived=False,
            message="已召回会话",
        )

    async def _sync_model_catalog(self, force: bool = False) -> ModelsResponse | None:
        now = time.time()
        if not force and self._model_catalog_cache and (now - self._last_models_sync) < 120.0:
            return self._model_catalog_cache

        try:
            data = await self._rpc_post("GetCascadeModelConfigData", {}, timeout=5.0)
        except Exception as exc:
            logger.debug("GetCascadeModelConfigData failed: %s", exc)
            return self._model_catalog_cache

        if not isinstance(data, dict):
            return self._model_catalog_cache

        raw_configs = data.get("clientModelConfigs", [])
        if not isinstance(raw_configs, list) or not raw_configs:
            return self._model_catalog_cache

        default_moa = (data.get("defaultOverrideModelConfig") or {}).get("modelOrAlias")
        default_moa_key = default_moa.get("model") if isinstance(default_moa, dict) else None

        models: list[ModelOption] = []
        id_to_alias: dict[str, dict[str, Any]] = {}
        enum_num_to_id: dict[int, str] = {}
        orchestrator_by_core: dict[str, str] = {}
        default_model_id = ""
        seen_ids: set[str] = set()

        for cfg in raw_configs:
            if not isinstance(cfg, dict):
                continue
            moa = cfg.get("modelOrAlias")
            moa_dict = moa if isinstance(moa, dict) and moa else None
            raw_moa_val = str(moa_dict.get("model") or moa_dict.get("alias") or "").strip() if moa_dict else ""
            model_id = str(cfg.get("modelId") or "").strip() or raw_moa_val
            if not model_id or model_id in seen_ids:
                continue
            seen_ids.add(model_id)

            label = str(cfg.get("label") or "").strip() or self.prettify_model_id(model_id)
            tag = str(cfg.get("tagTitle") or "").strip()
            quota_info = cfg.get("quotaInfo") if isinstance(cfg.get("quotaInfo"), dict) else {}
            rem_raw = quota_info.get("remainingFraction")
            rem_frac: float | None = None
            if isinstance(rem_raw, (int, float)):
                rem_frac = float(rem_raw)
            reset_time = str(quota_info.get("resetTime") or "").strip()

            is_default = bool(default_moa_key and raw_moa_val == default_moa_key)
            if is_default and not default_model_id:
                default_model_id = model_id

            if moa_dict:
                id_to_alias[model_id.lower()] = moa_dict
                id_to_alias[label.lower()] = moa_dict
                if raw_moa_val:
                    id_to_alias[raw_moa_val.lower()] = moa_dict
                    m_enum = re.fullmatch(r"MODEL_PLACEHOLDER_M(\d+)", raw_moa_val)
                    if m_enum:
                        enum_num_to_id[1000 + int(m_enum.group(1))] = model_id

            m_orch = re.search(r"orchestrator\s*\(([^)]+)\)", label, flags=re.IGNORECASE)
            if m_orch:
                orchestrator_by_core[m_orch.group(1).strip().lower()] = model_id

            icon_details = cfg.get("iconDetails")
            icon_url = str(icon_details.get("uri") or "").strip() if isinstance(icon_details, dict) else ""

            models.append(
                ModelOption(
                    id=model_id,
                    label=label,
                    group=self.infer_model_group(model_id, label),
                    tag=tag,
                    icon_url=icon_url,
                    remaining_fraction=rem_frac,
                    reset_time=reset_time,
                    is_default=is_default,
                )
            )

        if not models:
            return self._model_catalog_cache

        if not default_model_id:
            default_model_id = models[0].id
            models[0].is_default = True

        catalog = ModelsResponse(
            models=models,
            default_model=default_model_id,
            supports_mid_session_switch=True,
        )
        self._model_catalog_cache = catalog
        self._model_id_to_alias = id_to_alias
        self._enum_num_to_model_id = enum_num_to_id
        self._orchestrator_by_core = orchestrator_by_core
        self._last_models_sync = now
        return catalog

    def resolve_model_id_by_enum(self, model_enum: int | None) -> str:
        if model_enum is None:
            return ""
        return self._enum_num_to_model_id.get(model_enum, "")

    def resolve_orchestrator_model_id(self, plan_enum: int | None, fallback_model: str = "") -> str:
        primary_hint = self.resolve_model_id_by_enum(plan_enum) or fallback_model
        low = primary_hint.lower()
        for core, orch_id in self._orchestrator_by_core.items():
            if core and core in low:
                return orch_id
        return super().resolve_orchestrator_model_id(plan_enum, fallback_model=fallback_model)

    async def _resolve_model_or_alias(self, model: str | None) -> dict[str, Any] | None:
        raw = (model or "").strip()
        if not raw:
            return None
        mapped = _MODEL_ALIAS_MAP.get(raw.lower(), raw)
        key = mapped.lower()

        cached = self._model_id_to_alias.get(key) or self._model_id_to_alias.get(raw.lower())
        if cached:
            return cached

        should_refresh = not self._model_id_to_alias or (time.time() - self._last_models_sync) > 10.0
        if should_refresh:
            await self._sync_model_catalog(force=True)
            cached = self._model_id_to_alias.get(key) or self._model_id_to_alias.get(raw.lower())
            if cached:
                return cached

        if raw.startswith("MODEL_"):
            return {"model": raw}
        return None

    async def fetch_models(self) -> ModelsResponse:
        catalog = await self._sync_model_catalog()
        if catalog and catalog.models:
            return catalog
        return await super().fetch_models()

    @staticmethod
    def _map_effort_to_thinking_level(effort: str | None) -> str | None:
        clean = (effort or "").strip().lower()
        mapping = {
            "default": "THINKING_LEVEL_MODEL_DEFAULT",
            "low": "THINKING_LEVEL_LOW",
            "medium": "THINKING_LEVEL_MEDIUM",
            "high": "THINKING_LEVEL_HIGH",
            "xhigh": "THINKING_LEVEL_MAX",
            "max": "THINKING_LEVEL_MAX",
        }
        return mapping.get(clean)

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
        sid = self.validate_session_id(session_id)
        self.clear_revert_ceiling(sid)
        if not await self.is_engine_alive():
            await self.ensure_engine_started(wait_ready=True, reason="on_demand")
        base_payload: dict[str, Any] = {
            "cascadeId": sid,
            "messageText": content,
            "items": [{"text": content}],
        }
        requested_model = await self._resolve_model_or_alias(model) if (model and model.strip()) else None
        exec_alias = await self._resolve_model_or_alias(execution_model) if (execution_model and execution_model.strip()) else None
        exec_model_str = str((exec_alias or {}).get("model") or (exec_alias or {}).get("alias") or "").strip() if exec_alias else ""
        thinking_level = self._map_effort_to_thinking_level(effort)
        planner_cfg: dict[str, Any] = {}
        if requested_model:
            planner_cfg["requestedModel"] = requested_model
        if exec_model_str:
            planner_cfg["planExecuteConfig"] = {"executionModel": exec_model_str}
        if thinking_level:
            planner_cfg["thinkingLevel"] = thinking_level
        norm_mode = (mode or "").strip().lower()
        if norm_mode == "plan":
            planner_cfg["conversationalPlannerMode"] = "CONVERSATIONAL_PLANNER_MODE_READ_ONLY"
        elif norm_mode == "turbo":
            planner_cfg["toolConfig"] = {
                "runCommand": {
                    "autoCommandConfig": {
                        "autoExecutionPolicy": "CASCADE_COMMANDS_AUTO_EXECUTION_EAGER",
                    }
                }
            }

        payload = dict(base_payload)
        if planner_cfg:
            payload["cascadeConfig"] = {"plannerConfig": planner_cfg}
        try:
            await self._rpc_post("SendUserCascadeMessage", payload, timeout=5.0)
            msg = f"Sent via Connect-RPC (model={model.strip()})" if requested_model and model else "Sent via Connect-RPC"
            return ActionAckResponse(ok=True, session_id=sid, message=msg)
        except httpx.HTTPStatusError as exc:
            if norm_mode == "plan" and 400 <= exc.response.status_code < 500:
                logger.warning(
                    "SendUserCascadeMessage rejected Plan cascadeConfig (%s), retrying with read-only constraint intact",
                    exc,
                )
                readonly_cfg: dict[str, Any] = {
                    "conversationalPlannerMode": "CONVERSATIONAL_PLANNER_MODE_READ_ONLY",
                }
                if requested_model:
                    readonly_cfg["requestedModel"] = requested_model
                if len(planner_cfg) > len(readonly_cfg):
                    try:
                        await self._rpc_post(
                            "SendUserCascadeMessage",
                            {**base_payload, "cascadeConfig": {"plannerConfig": readonly_cfg}},
                            timeout=5.0,
                        )
                        return ActionAckResponse(ok=True, session_id=sid, message="Sent via Connect-RPC (plan read-only)")
                    except Exception as retry_exc:
                        logger.warning("SendUserCascadeMessage read-only retry failed (%s)", retry_exc)
                return ActionAckResponse(
                    ok=False,
                    session_id=sid,
                    message=f"Plan 只读模式被引擎拒绝，已中止发送以防越权执行 ({exc.response.status_code})",
                )
            if planner_cfg and 400 <= exc.response.status_code < 500:
                logger.warning(
                    "SendUserCascadeMessage rejected cascadeConfig (%s), retrying with minimal override",
                    exc,
                )
                # First retry with requestedModel only if extra overrides caused 4xx
                if requested_model and len(planner_cfg) > 1:
                    try:
                        await self._rpc_post(
                            "SendUserCascadeMessage",
                            {**base_payload, "cascadeConfig": {"plannerConfig": {"requestedModel": requested_model}}},
                            timeout=5.0,
                        )
                        return ActionAckResponse(ok=True, session_id=sid, message="Sent via Connect-RPC")
                    except Exception:
                        pass
                try:
                    await self._rpc_post("SendUserCascadeMessage", base_payload, timeout=5.0)
                    return ActionAckResponse(ok=True, session_id=sid, message="Sent via Connect-RPC")
                except Exception as retry_exc:
                    logger.warning("SendUserCascadeMessage retry failed (%s), falling back to agentapi", retry_exc)
            else:
                logger.warning("SendUserCascadeMessage failed (%s), falling back to agentapi", exc)
        except Exception as exc:
            if norm_mode == "plan":
                return ActionAckResponse(
                    ok=False,
                    session_id=sid,
                    message=f"Plan 只读模式发送失败，已中止回退以防越权执行: {exc}",
                )
            logger.warning("SendUserCascadeMessage failed (%s), falling back to agentapi", exc)

        hub = await asyncio.to_thread(self._discover_hub_sync)
        if not self._ls_exe.exists() and not self.config.language_server_exe:
            self._ls_exe = self._discover_language_server_exe(hub=hub)
        if self._ls_exe.exists():
            sub_env = self._build_agentapi_env(hub)
            proc = await asyncio.create_subprocess_exec(
                str(self._ls_exe),
                "agentapi",
                "send-message",
                "--title=AGY Web",
                sid,
                content,
                env=sub_env,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            try:
                stdout_b, stderr_b = await asyncio.wait_for(proc.communicate(), timeout=10.0)
            except TimeoutError:
                proc.kill()
                try:
                    await asyncio.wait_for(proc.wait(), timeout=2.0)
                except Exception:
                    pass
                return ActionAckResponse(ok=False, session_id=sid, message="agentapi send-message timed out")
            if proc.returncode == 0:
                return ActionAckResponse(ok=True, session_id=sid, message="Sent via agentapi")
            err = stderr_b.decode("utf-8", errors="replace").strip() or stdout_b.decode("utf-8", errors="replace").strip()
            return ActionAckResponse(ok=False, session_id=sid, message=err or "agentapi send-message failed")

        return ActionAckResponse(ok=False, session_id=sid, message="Antigravity LanguageServer is not running")

    def _snapshot_brain_dirs_sync(self) -> set[str]:
        if not self.brain_dir.exists() or not self.brain_dir.is_dir():
            return set()
        try:
            return {p.name for p in self.brain_dir.iterdir() if p.is_dir()}
        except OSError:
            return set()

    def _lookup_project_id_by_workspace_sync(self, workspace_path: Path) -> str:
        conn = self._connect_ro()
        if conn is None:
            return ""
        target_norm = os.path.normcase(os.path.normpath(str(workspace_path.resolve())))
        try:
            cur = conn.cursor()
            cols = [c[1] for c in cur.execute("PRAGMA table_info(conversation_summaries)").fetchall()]
            if not cols or "project_id" not in cols or "workspace_uris" not in cols:
                return ""
            order_col = "last_modified_time" if "last_modified_time" in cols else "rowid"
            rows = cur.execute(
                f"SELECT project_id, workspace_uris FROM conversation_summaries "
                f"WHERE project_id IS NOT NULL AND project_id != '' AND project_id != 'outside-of-project' "
                f"ORDER BY {order_col} DESC LIMIT 500"
            ).fetchall()
            for pid, ws_uris in rows:
                pid_str = str(pid or "").strip()
                if not pid_str or pid_str == "outside-of-project":
                    continue
                for candidate in parse_all_workspace_paths(ws_uris):
                    cand_norm = os.path.normcase(os.path.normpath(str(Path(candidate).resolve())))
                    if cand_norm == target_norm:
                        return pid_str
        except Exception as exc:
            logger.debug("Lookup project_id failed for %s: %s", workspace_path, exc)
        finally:
            conn.close()
        return ""

    async def create_session(
        self,
        content: str,
        model: str | None = None,
        mode: str = "auto",
        workspace_path: str | None = None,
        effort: str | None = None,
        execution_model: str | None = None,
    ) -> CreateSessionResponse:
        if not await self.is_engine_alive():
            await self.ensure_engine_started(wait_ready=True, reason="on_demand")
        hub = await asyncio.to_thread(self._discover_hub_sync)
        sub_env = self._build_agentapi_env(hub)
        if not sub_env.get("ANTIGRAVITY_LS_ADDRESS"):
            return CreateSessionResponse(
                ok=False,
                session_id="",
                message="未检测到运行中的 Antigravity 主进程，请先在电脑上打开 Antigravity",
            )

        raw_model = (model or "gemini-3.8-flash-high").strip().lower()
        model_flag = _MODEL_ALIAS_MAP.get(raw_model, raw_model)

        target_cwd: Path | None = None
        if workspace_path:
            ws_candidate = Path(os.path.expanduser(workspace_path))
            if ws_candidate.exists() and ws_candidate.is_dir():
                target_cwd = ws_candidate

        before_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)

        project_id = ""
        if target_cwd is not None:
            project_id = await asyncio.to_thread(self._lookup_project_id_by_workspace_sync, target_cwd)

        # When mode is "plan" or "turbo" or execution_model is set, StartCascade + send_message applies config on turn 1.
        requires_strict_config = (mode or "").strip().lower() in ("plan", "turbo") or bool(
            execution_model and execution_model.strip()
        )
        if requires_strict_config:
            new_cid = ""
            try:
                start_payload: dict[str, Any] = {
                    "source": "CORTEX_TRAJECTORY_SOURCE_INTERACTIVE_CASCADE",
                }
                if target_cwd is not None:
                    start_payload["workspaceUris"] = [target_cwd.resolve().as_uri()]
                start_resp = await self._rpc_post("StartCascade", start_payload, timeout=8.0)
                new_cid = str((start_resp or {}).get("cascadeId") or "").strip()
                if not new_cid:
                    return CreateSessionResponse(
                        ok=False,
                        session_id="",
                        message=f"StartCascade did not return cascadeId for mode={mode}",
                    )
                ack = await self.send_message(
                    new_cid,
                    content=content,
                    model=model,
                    workspace_path=workspace_path,
                    mode=mode,
                    effort=effort,
                    execution_model=execution_model,
                )
                if ack.ok:
                    return CreateSessionResponse(
                        ok=True,
                        session_id=new_cid,
                        message=f"Session created via StartCascade (mode={mode})",
                    )
                return CreateSessionResponse(
                    ok=False,
                    session_id=new_cid,
                    message=ack.message or f"Failed to send initial message in mode={mode}",
                )
            except Exception as exc:
                logger.warning("StartCascade session failed for mode=%s (%s)", mode, exc)
                return CreateSessionResponse(
                    ok=False,
                    session_id=new_cid,
                    message=f"Failed to create session in mode={mode}: {exc}",
                )

        # Prefer official Connect-RPC CreateConversation (sub-second + deterministic conversation.id)
        if target_cwd is None or project_id:
            rpc_payload: dict[str, Any] = {
                "model": model_flag,
                "prompt": [{"text": content}],
            }
            if project_id:
                rpc_payload["projectId"] = project_id
            try:
                resp = await self._conversation_rpc_post("CreateConversation", rpc_payload, timeout=8.0)
                if isinstance(resp, dict):
                    conv_obj = resp.get("conversation") if isinstance(resp.get("conversation"), dict) else {}
                    conv_id = str(conv_obj.get("id") or resp.get("conversationId") or "").strip()
                    if conv_id:
                        return CreateSessionResponse(
                            ok=True,
                            session_id=conv_id,
                            message=f"Session created via RPC (mode={mode})",
                        )
            except Exception as exc:
                logger.warning("CreateConversation RPC failed (%s), falling back to agentapi", exc)

        if not self._ls_exe.exists() and not self.config.language_server_exe:
            self._ls_exe = self._discover_language_server_exe(hub=hub)
        if not self._ls_exe.exists():
            return CreateSessionResponse(ok=False, session_id="", message=f"language_server not found: {self._ls_exe}")

        run_cwd = target_cwd or self.default_workspace
        cmd = [str(self._ls_exe), "agentapi", "new-conversation", f"--model={model_flag}", content]
        try:
            proc = await asyncio.create_subprocess_exec(
                *cmd,
                cwd=str(run_cwd) if run_cwd.exists() else None,
                env=sub_env,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
        except OSError as exc:
            return CreateSessionResponse(ok=False, session_id="", message=f"Failed to launch language_server: {exc}")
        try:
            stdout_b, stderr_b = await asyncio.wait_for(proc.communicate(), timeout=12.0)
        except TimeoutError:
            proc.kill()
            return CreateSessionResponse(ok=False, session_id="", message="new-conversation timed out")

        out_text = stdout_b.decode("utf-8", errors="replace").strip()
        if proc.returncode == 0:
            new_cid = ""
            try:
                parsed = json.loads(out_text)
                if isinstance(parsed, dict):
                    new_cid = str(
                        (parsed.get("response") or {}).get("newConversation", {}).get("conversationId")
                        or (parsed.get("conversation") or {}).get("id")
                        or parsed.get("conversationId")
                        or ""
                    ).strip()
            except Exception:
                pass
            if not new_cid:
                m_uuid = re.search(
                    r"\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b",
                    out_text,
                )
                if m_uuid:
                    new_cid = m_uuid.group(0)
            if not new_cid:
                after_dirs = await asyncio.to_thread(self._snapshot_brain_dirs_sync)
                added = sorted(after_dirs - before_dirs)
                if len(added) == 1:
                    new_cid = added[0]
            return CreateSessionResponse(ok=True, session_id=new_cid, message=f"Session created (mode={mode})")

        err_text = stderr_b.decode("utf-8", errors="replace").strip() or out_text or "Failed to create session"
        return CreateSessionResponse(ok=False, session_id="", message=err_text)

    async def stop_session(self, session_id: str) -> ActionAckResponse:
        sid = self.validate_session_id(session_id)
        hub = await asyncio.to_thread(self._discover_hub_sync)
        if not hub:
            return ActionAckResponse(ok=False, session_id=sid, message="Active Antigravity daemon hub not found")

        errors: list[str] = []
        any_ok = False
        try:
            await self._rpc_post(
                "CancelCascadeInvocation",
                {"cascadeId": sid, "killBackgroundTasks": True},
                timeout=3.0,
            )
            any_ok = True
        except Exception as exc:
            errors.append(f"CancelCascadeInvocation: {exc}")

        try:
            await self._rpc_post(
                "ForceStopCascadeTree",
                {"conversationId": sid},
                timeout=3.0,
            )
            any_ok = True
        except Exception as exc:
            errors.append(f"ForceStopCascadeTree: {exc}")

        if any_ok:
            return ActionAckResponse(ok=True, session_id=sid, message="Session stop signal dispatched")
        return ActionAckResponse(ok=False, session_id=sid, message="; ".join(errors) or "Stop failed")

    async def fetch_quota(self, force: bool = False) -> QuotaResponse:
        quota_res, status_res = await asyncio.gather(
            self._rpc_post("RetrieveUserQuotaSummary", {}, timeout=5.0),
            self._rpc_post("GetUserStatus", {}, timeout=3.0),
            return_exceptions=True,
        )

        account_email = ""
        account_tier = ""
        account_mode = "personal"
        if isinstance(status_res, dict):
            user_status = status_res.get("userStatus")
            if isinstance(user_status, dict):
                account_email = mask_account_email(str(user_status.get("email") or ""))
                tier_obj = user_status.get("userTier")
                if isinstance(tier_obj, dict):
                    account_tier = str(tier_obj.get("name") or "").strip()
                    tier_id = str(tier_obj.get("id") or "").strip().lower()
                    uses_gcp_tos = bool(tier_obj.get("usesGcpTos"))
                    if (
                        tier_id == "agy-business-paygo-tier"
                        or "agent platform" in account_tier.lower()
                        or uses_gcp_tos
                    ):
                        account_mode = "agent_platform"

        token_usage = await self._collect_token_usage(include_total=(account_mode == "agent_platform"))

        if isinstance(quota_res, Exception):
            return QuotaResponse(
                groups=[],
                description=f"Failed to retrieve Windows quota: {quota_res}",
                account_email=account_email,
                account_tier=account_tier,
                account_mode=account_mode,
                token_usage=token_usage,
            )

        data = quota_res
        if not data:
            return QuotaResponse(
                groups=[],
                description="Antigravity LanguageServer is not running",
                account_email=account_email,
                account_tier=account_tier,
                account_mode=account_mode,
                token_usage=token_usage,
            )

        raw_groups = data.get("response", {}).get("groups", [])
        if not raw_groups:
            raw_groups = data.get("userStatus", {}).get("cascadeModelQuotaStatus", {}).get("groups", [])

        groups: list[QuotaGroup] = []
        for g in raw_groups:
            if not isinstance(g, dict):
                continue
            buckets: list[QuotaBucket] = []
            for b in g.get("buckets", []):
                if not isinstance(b, dict):
                    continue
                buckets.append(
                    QuotaBucket(
                        bucket_id=str(b.get("bucketId", "")),
                        display_name=str(b.get("displayName", "")),
                        window=str(b.get("window", "")),
                        remaining_fraction=float(b.get("remainingFraction", 0.0)),
                        disabled=bool(b.get("disabled", False)),
                        reset_time=str(b.get("resetTime", "")),
                    )
                )
            groups.append(
                QuotaGroup(
                    display_name=str(g.get("displayName", "")),
                    description=str(g.get("description", "")),
                    buckets=buckets,
                )
            )
        return QuotaResponse(
            groups=groups,
            description="Windows Antigravity native quota",
            account_email=account_email,
            account_tier=account_tier,
            account_mode=account_mode,
            token_usage=token_usage,
        )

    @staticmethod
    def _parse_iso_local_date(raw_ts: Any) -> Any:
        text = str(raw_ts or "").strip()
        if not text:
            return None
        try:
            if text.endswith("Z"):
                text = text[:-1] + "+00:00"
            if "." in text:
                head, tail = text.split(".", 1)
                tz_idx = max(tail.find("+"), tail.find("-"))
                if tz_idx != -1:
                    frac = tail[:tz_idx][:6]
                    tz = tail[tz_idx:]
                    text = f"{head}.{frac}{tz}"
                else:
                    text = f"{head}.{tail[:6]}"
            dt = datetime.fromisoformat(text)
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=timezone.utc)
            return dt.astimezone().date()
        except Exception:
            return None

    async def _summarize_session_tokens(
        self,
        sid: str,
        last_modified: str,
        today_date: Any,
        *,
        sem: asyncio.Semaphore,
    ) -> tuple[TokenUsageBucket, TokenUsageBucket]:
        day_key = today_date.isoformat()
        cached = self._session_token_cache.get(sid)
        if cached and cached.get("modified") == last_modified and cached.get("day_key") == day_key:
            return cached["today"], cached["total"]

        fallback_date = self._parse_iso_local_date(last_modified)
        is_modified_today = fallback_date == today_date

        async with sem:
            if is_modified_today:
                gm_res, steps_res = await asyncio.gather(
                    self._rpc_post("GetCascadeTrajectoryGeneratorMetadata", {"cascadeId": sid}, timeout=8.0),
                    self._fetch_trajectory_steps(sid, tail_count=200, force_full=False),
                    return_exceptions=True,
                )
            else:
                gm_res = await self._rpc_post(
                    "GetCascadeTrajectoryGeneratorMetadata", {"cascadeId": sid}, timeout=8.0
                )
                steps_res = None

        gm_list = gm_res.get("generatorMetadata", []) if isinstance(gm_res, dict) else []
        step_dates: dict[int, Any] = {}
        if isinstance(steps_res, tuple) and len(steps_res) == 3:
            _traj_id, base_offset, steps = steps_res
            if isinstance(steps, list):
                for idx, step in enumerate(steps):
                    if not isinstance(step, dict):
                        continue
                    meta = step.get("metadata")
                    if isinstance(meta, dict):
                        d = self._parse_iso_local_date(meta.get("createdAt"))
                        if d is not None:
                            step_dates[int(base_offset) + idx] = d

        today_in = today_cache = today_out = today_think = today_turns = 0
        tot_in = tot_cache = tot_out = tot_think = tot_turns = 0

        if isinstance(gm_list, list):
            for entry in gm_list:
                if not isinstance(entry, dict):
                    continue
                cm = entry.get("chatModel")
                if not isinstance(cm, dict):
                    continue
                usage = cm.get("usage")
                if not isinstance(usage, dict):
                    continue
                in_tok = self._safe_int(usage.get("inputTokens"))
                out_tok = self._safe_int(usage.get("outputTokens"))
                cache_tok = self._safe_int(usage.get("cacheReadTokens"))
                think_tok = self._safe_int(usage.get("thinkingOutputTokens"))
                if in_tok <= 0 and out_tok <= 0 and cache_tok <= 0:
                    continue

                tot_in += in_tok
                tot_cache += cache_tok
                tot_out += out_tok
                tot_think += think_tok
                tot_turns += 1

                if not is_modified_today:
                    continue

                entry_date = None
                step_indices = entry.get("stepIndices")
                if isinstance(step_indices, list):
                    for s_idx in step_indices:
                        if s_idx is None:
                            continue
                        d = step_dates.get(self._safe_int(s_idx))
                        if d is not None:
                            entry_date = d
                            break
                if entry_date is None:
                    entry_date = fallback_date

                if entry_date == today_date:
                    today_in += in_tok
                    today_cache += cache_tok
                    today_out += out_tok
                    today_think += think_tok
                    today_turns += 1

        today_bucket = TokenUsageBucket(
            input_tokens=today_in,
            cache_read_tokens=today_cache,
            output_tokens=today_out,
            thinking_tokens=today_think,
            turns=today_turns,
        )
        total_bucket = TokenUsageBucket(
            input_tokens=tot_in,
            cache_read_tokens=tot_cache,
            output_tokens=tot_out,
            thinking_tokens=tot_think,
            turns=tot_turns,
        )
        self._session_token_cache[sid] = {
            "modified": last_modified,
            "day_key": day_key,
            "today": today_bucket,
            "total": total_bucket,
        }
        return today_bucket, total_bucket

    async def _collect_token_usage(self, *, include_total: bool) -> TokenUsageSummary | None:
        try:
            res = await self._rpc_post("GetAllCascadeTrajectories", {}, timeout=5.0)
        except Exception as exc:
            logger.debug("GetAllCascadeTrajectories failed during token aggregation: %s", exc)
            return None
        summaries = (res or {}).get("trajectorySummaries", {})
        if not isinstance(summaries, dict):
            return None

        today_date = datetime.now().astimezone().date()
        targets: list[tuple[str, str]] = []
        for sid, info in summaries.items():
            if not isinstance(info, dict):
                continue
            modified = str(info.get("lastModifiedTime") or "")
            if include_total or self._parse_iso_local_date(modified) == today_date:
                targets.append((str(sid), modified))

        if not targets:
            return TokenUsageSummary(
                today=TokenUsageBucket(),
                total=TokenUsageBucket() if include_total else None,
            )

        sem = asyncio.Semaphore(4)
        results = await asyncio.gather(
            *(
                self._summarize_session_tokens(sid, modified, today_date, sem=sem)
                for sid, modified in targets
            ),
            return_exceptions=True,
        )

        today_sum = [0, 0, 0, 0, 0]
        total_sum = [0, 0, 0, 0, 0]
        for item in results:
            if isinstance(item, Exception):
                continue
            td, tt = item
            today_sum[0] += td.input_tokens
            today_sum[1] += td.cache_read_tokens
            today_sum[2] += td.output_tokens
            today_sum[3] += td.thinking_tokens
            today_sum[4] += td.turns
            if include_total:
                total_sum[0] += tt.input_tokens
                total_sum[1] += tt.cache_read_tokens
                total_sum[2] += tt.output_tokens
                total_sum[3] += tt.thinking_tokens
                total_sum[4] += tt.turns

        return TokenUsageSummary(
            today=TokenUsageBucket(
                input_tokens=today_sum[0],
                cache_read_tokens=today_sum[1],
                output_tokens=today_sum[2],
                thinking_tokens=today_sum[3],
                turns=today_sum[4],
            ),
            total=(
                TokenUsageBucket(
                    input_tokens=total_sum[0],
                    cache_read_tokens=total_sum[1],
                    output_tokens=total_sum[2],
                    thinking_tokens=total_sum[3],
                    turns=total_sum[4],
                )
                if include_total
                else None
            ),
        )

    @staticmethod
    def _extract_rpc_error_detail(exc: httpx.HTTPStatusError) -> str:
        if exc.response is not None:
            try:
                data = exc.response.json()
                if isinstance(data, dict):
                    msg = str(data.get("message") or data.get("detail") or data.get("error") or "").strip()
                    if msg:
                        return msg
            except Exception:
                pass
            text = exc.response.text.strip()
            if text:
                return text
        return str(exc)

    async def _fetch_trajectory_steps(
        self,
        sid: str,
        *,
        tail_count: int = 40,
        force_full: bool = False,
    ) -> tuple[str, int, list[dict[str, Any]]]:
        """Fetch trajectoryId and recent (or full) steps from active Windows LanguageServer."""
        if not force_full:
            summary_resp = await self._rpc_post("GetAllCascadeTrajectories", {}, timeout=5.0)
            summaries = (summary_resp or {}).get("trajectorySummaries")
            if isinstance(summaries, dict) and sid in summaries and isinstance(summaries[sid], dict):
                meta = summaries[sid]
                traj_id = str(meta.get("trajectoryId") or "").strip()
                step_count = int(meta.get("stepCount") or 0)
                if step_count <= 0:
                    return traj_id, 0, []
                offset = max(0, step_count - max(1, tail_count))
                steps_resp = await self._rpc_post(
                    "GetCascadeTrajectorySteps",
                    {"cascadeId": sid, "stepOffset": offset},
                    timeout=5.0,
                )
                steps = (steps_resp or {}).get("steps")
                if isinstance(steps, list) and steps:
                    return traj_id, offset, steps

        full_resp = await self._rpc_post("GetCascadeTrajectory", {"cascadeId": sid}, timeout=6.0)
        traj = (full_resp or {}).get("trajectory")
        if not isinstance(traj, dict):
            return "", 0, []
        traj_id = str(traj.get("trajectoryId") or "").strip()
        steps = traj.get("steps")
        return traj_id, 0, steps if isinstance(steps, list) else []

    @classmethod
    def _find_target_step(
        cls,
        steps: list[dict[str, Any]],
        *,
        trajectory_id: str,
        base_offset: int,
        target_trajectory_id: str,
        target_step_index: int,
    ) -> tuple[str, dict[str, Any]] | None:
        """Locate the exact waiting step by (trajectoryId, stepIndex), checking subtrajectories."""
        for idx, step in enumerate(steps):
            if not isinstance(step, dict):
                continue
            abs_idx = base_offset + idx
            if abs_idx == target_step_index and (
                not target_trajectory_id or target_trajectory_id == trajectory_id
            ):
                return trajectory_id, step

            sub = step.get("subtrajectory")
            if isinstance(sub, dict):
                sub_steps = sub.get("steps")
                sub_tid = str(sub.get("trajectoryId") or trajectory_id).strip()
                if isinstance(sub_steps, list) and sub_steps:
                    found = cls._find_target_step(
                        sub_steps,
                        trajectory_id=sub_tid,
                        base_offset=0,
                        target_trajectory_id=target_trajectory_id,
                        target_step_index=target_step_index,
                    )
                    if found is not None:
                        return found
        return None

    async def get_pending_approvals(self, session_id: str) -> list[ToolApprovalItem]:
        sid = self.validate_session_id(session_id)
        try:
            traj_id, offset, steps = await self._fetch_trajectory_steps(sid, tail_count=40)
        except Exception as exc:
            logger.debug("Failed querying pending approvals for %s: %s", sid, exc)
            return []
        if not steps:
            return []
        return extract_pending_approvals(
            steps,
            session_id=sid,
            trajectory_id=traj_id,
            base_step_offset=offset,
        )

    async def resolve_approval(
        self,
        session_id: str,
        decision: ApprovalDecisionRequest,
    ) -> ApprovalDecisionResponse:
        sid = self.validate_session_id(session_id)
        hub = await asyncio.to_thread(self._discover_hub_sync)
        if not hub:
            return ApprovalDecisionResponse(
                ok=False,
                session_id=sid,
                step_index=decision.step_index,
                decision=decision.decision,
                message="未检测到运行中的 Antigravity LanguageServer",
            )

        try:
            traj_id, offset, steps = await self._fetch_trajectory_steps(sid, tail_count=80)
            located = self._find_target_step(
                steps,
                trajectory_id=traj_id,
                base_offset=offset,
                target_trajectory_id=decision.trajectory_id.strip(),
                target_step_index=decision.step_index,
            )
            if located is None:
                traj_id, offset, steps = await self._fetch_trajectory_steps(sid, force_full=True)
                located = self._find_target_step(
                    steps,
                    trajectory_id=traj_id,
                    base_offset=offset,
                    target_trajectory_id=decision.trajectory_id.strip(),
                    target_step_index=decision.step_index,
                )
        except Exception as exc:
            return ApprovalDecisionResponse(
                ok=False,
                session_id=sid,
                step_index=decision.step_index,
                decision=decision.decision,
                message=f"查询审批步骤失败: {exc}",
            )

        if located is None:
            remaining = await self.get_pending_approvals(sid)
            return ApprovalDecisionResponse(
                ok=False,
                session_id=sid,
                step_index=decision.step_index,
                decision=decision.decision,
                message=f"未找到步骤 #{decision.step_index}，可能已在桌面端处理或会话已切换",
                remaining_approvals=remaining,
            )

        resolved_tid, step = located
        try:
            interaction_payload = build_user_interaction_payload(
                step,
                trajectory_id=resolved_tid,
                step_index=decision.step_index,
                decision=decision,
            )
        except ValueError as exc:
            remaining = await self.get_pending_approvals(sid)
            return ApprovalDecisionResponse(
                ok=False,
                session_id=sid,
                step_index=decision.step_index,
                decision=decision.decision,
                message=str(exc),
                remaining_approvals=remaining,
            )

        rpc_body = {"cascadeId": sid, "interaction": interaction_payload}
        try:
            resp = await self._rpc_post("HandleCascadeUserInteraction", rpc_body, timeout=8.0)
        except httpx.HTTPStatusError as exc:
            detail = self._extract_rpc_error_detail(exc)
            # Some LS builds require PERMISSION_SCOPE_UNSPECIFIED instead of ONCE when declining
            if (
                decision.decision == "deny"
                and "permission" in interaction_payload
                and "declining a permission answer with scope" in detail
            ):
                retry_payload = json.loads(json.dumps(interaction_payload))
                retry_payload["permission"]["scope"] = "PERMISSION_SCOPE_UNSPECIFIED"
                try:
                    resp = await self._rpc_post(
                        "HandleCascadeUserInteraction",
                        {"cascadeId": sid, "interaction": retry_payload},
                        timeout=8.0,
                    )
                except httpx.HTTPStatusError as retry_exc:
                    retry_detail = self._extract_rpc_error_detail(retry_exc)
                    return ApprovalDecisionResponse(
                        ok=False,
                        session_id=sid,
                        step_index=decision.step_index,
                        decision=decision.decision,
                        message=f"提交审批失败: {retry_detail}",
                        remaining_approvals=await self.get_pending_approvals(sid),
                    )
            else:
                return ApprovalDecisionResponse(
                    ok=False,
                    session_id=sid,
                    step_index=decision.step_index,
                    decision=decision.decision,
                    message=f"提交审批失败: {detail}",
                    remaining_approvals=await self.get_pending_approvals(sid),
                )
        except Exception as exc:
            return ApprovalDecisionResponse(
                ok=False,
                session_id=sid,
                step_index=decision.step_index,
                decision=decision.decision,
                message=f"提交审批请求异常: {exc}",
                remaining_approvals=await self.get_pending_approvals(sid),
            )

        if resp is None:
            return ApprovalDecisionResponse(
                ok=False,
                session_id=sid,
                step_index=decision.step_index,
                decision=decision.decision,
                message="LanguageServer 未响应审批请求",
                remaining_approvals=await self.get_pending_approvals(sid),
            )

        await asyncio.sleep(0.05)
        remaining = [
            item
            for item in await self.get_pending_approvals(sid)
            if not (item.trajectory_id == resolved_tid and item.step_index == decision.step_index)
        ]
        action_word = "已允许" if decision.decision == "allow" else "已拒绝"
        return ApprovalDecisionResponse(
            ok=True,
            session_id=sid,
            step_index=decision.step_index,
            decision=decision.decision,
            message=f"{action_word}步骤 #{decision.step_index} 的工具调用",
            remaining_approvals=remaining,
        )

    def _load_btw_index_sync(self) -> dict[str, Any]:
        with self._btw_index_lock:
            if not self._btw_index_path.is_file():
                self._btw_hidden_ids_cache = set()
                return {"parents": {}, "branch_to_parent": {}}
            try:
                raw = json.loads(self._btw_index_path.read_text(encoding="utf-8"))
                if isinstance(raw, dict):
                    parents = raw.get("parents") if isinstance(raw.get("parents"), dict) else {}
                    b2p = raw.get("branch_to_parent") if isinstance(raw.get("branch_to_parent"), dict) else {}
                    self._btw_hidden_ids_cache = set(str(k) for k in b2p.keys())
                    return {"parents": parents, "branch_to_parent": b2p}
            except Exception:
                pass
            self._btw_hidden_ids_cache = set()
            return {"parents": {}, "branch_to_parent": {}}

    def _save_btw_index_sync(self, data: dict[str, Any]) -> None:
        with self._btw_index_lock:
            self._btw_index_path.parent.mkdir(parents=True, exist_ok=True)
            tmp = self._btw_index_path.with_suffix(".tmp")
            tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
            tmp.replace(self._btw_index_path)
            b2p = data.get("branch_to_parent") if isinstance(data.get("branch_to_parent"), dict) else {}
            self._btw_hidden_ids_cache = set(str(k) for k in b2p.keys())

    def _is_hidden_side_branch(self, session_id: str) -> bool:
        with self._btw_index_lock:
            if self._btw_hidden_ids_cache is None:
                self._load_btw_index_sync()
            return session_id in (self._btw_hidden_ids_cache or set())

    def _assert_branch_belongs_to_parent_sync(
        self,
        parent_sid: str,
        branch_id: str,
    ) -> dict[str, Any]:
        with self._btw_index_lock:
            data = self._load_btw_index_sync()
            b2p: dict[str, str] = data["branch_to_parent"]
            if str(b2p.get(branch_id) or "") != parent_sid:
                raise BtwBranchNotFoundError("旁路分支不存在或不属于当前会话")
            for entry in data["parents"].get(parent_sid) or []:
                if str(entry.get("branch_id") or "") == branch_id:
                    return dict(entry)
            raise BtwBranchNotFoundError("旁路分支不存在或不属于当前会话")

    def _register_btw_branch_sync(
        self,
        parent_sid: str,
        branch_id: str,
        *,
        title: str,
        base_step_count: int,
        step_count: int = 0,
    ) -> list[str]:
        with self._btw_index_lock:
            data = self._load_btw_index_sync()
            parents: dict[str, list[dict[str, Any]]] = data["parents"]
            b2p: dict[str, str] = data["branch_to_parent"]
            now = time.time()
            items = list(parents.get(parent_sid) or [])
            existing = next((x for x in items if str(x.get("branch_id")) == branch_id), None)
            if existing is not None:
                existing["updated_at"] = now
                if step_count > 0:
                    existing["step_count"] = step_count
                items.sort(key=lambda x: float(x.get("updated_at") or x.get("created_at") or 0.0), reverse=True)
            else:
                clean_title = (title or "").strip().replace("\n", " ")[:48] or "顺便问"
                items.insert(
                    0,
                    {
                        "branch_id": branch_id,
                        "title": clean_title,
                        "base_step_count": max(0, int(base_step_count)),
                        "created_at": now,
                        "updated_at": now,
                        "step_count": max(0, int(step_count)),
                    },
                )
            evicted = [
                str(x.get("branch_id"))
                for x in items[40:]
                if str(x.get("branch_id") or "").strip()
            ]
            for eid in evicted:
                b2p.pop(eid, None)
            parents[parent_sid] = items[:40]
            b2p[branch_id] = parent_sid
            self._save_btw_index_sync(data)
            return evicted

    def _remove_btw_branch_sync(self, branch_id: str) -> None:
        with self._btw_index_lock:
            data = self._load_btw_index_sync()
            parents: dict[str, list[dict[str, Any]]] = data["parents"]
            b2p: dict[str, str] = data["branch_to_parent"]
            parent_sid = b2p.pop(branch_id, None)
            if parent_sid and parent_sid in parents:
                parents[parent_sid] = [
                    x for x in parents[parent_sid] if str(x.get("branch_id")) != branch_id
                ]
            else:
                for pid, plist in list(parents.items()):
                    parents[pid] = [x for x in plist if str(x.get("branch_id")) != branch_id]
            self._save_btw_index_sync(data)

    def _pop_parent_btw_branches_sync(self, parent_sid: str) -> list[str]:
        with self._btw_index_lock:
            data = self._load_btw_index_sync()
            parents: dict[str, list[dict[str, Any]]] = data["parents"]
            b2p: dict[str, str] = data["branch_to_parent"]
            entries = parents.pop(parent_sid, []) or []
            removed_ids: list[str] = []
            for entry in entries:
                bid = str(entry.get("branch_id") or "").strip()
                if bid:
                    removed_ids.append(bid)
                    b2p.pop(bid, None)
            for bid, pid in list(b2p.items()):
                if pid == parent_sid:
                    b2p.pop(bid, None)
                    if bid not in removed_ids:
                        removed_ids.append(bid)
            if removed_ids:
                self._save_btw_index_sync(data)
            return removed_ids

    async def _cleanup_btw_branch_trajectories(self, branch_ids: list[str]) -> None:
        for bid in branch_ids:
            try:
                await self._rpc_post("CancelCascadeInvocation", {"cascadeId": bid}, timeout=3.0)
            except Exception:
                pass
            try:
                await self._rpc_post("DeleteCascadeTrajectory", {"cascadeId": bid}, timeout=5.0)
            except Exception:
                pass
            try:
                await asyncio.to_thread(self._purge_session_files_sync, bid)
            except Exception:
                pass

    @staticmethod
    def _extract_btw_user_text(step: dict[str, Any]) -> str:
        ui = step.get("userInput") or {}
        raw = str(ui.get("userResponse") or "").strip()
        if not raw:
            items = ui.get("items") or []
            if isinstance(items, list):
                raw = "\n".join(
                    str(it.get("text") or "").strip()
                    for it in items
                    if isinstance(it, dict) and str(it.get("text") or "").strip()
                ).strip()
        if raw.startswith("[SIDE QUESTION (/btw)"):
            parts = raw.split("\n\n", 1)
            if len(parts) == 2:
                return parts[1].strip()
        return raw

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
        """Run a native Side Question trajectory branched from the parent session via Connect-RPC."""
        clean_sid = (session_id or "").strip()
        if not clean_sid or clean_sid == "_none":
            return await super().ask_btw(
                session_id,
                question,
                model=model,
                history=history,
                branch_id=branch_id,
                async_mode=async_mode,
                timeout_seconds=timeout_seconds,
            )

        valid_sid = self.validate_session_id(clean_sid)
        chosen_model = (model or "").strip() or "gemini-3.8-flash-high"
        clean_branch_id = (branch_id or "").strip()
        is_new_branch = False
        base_step_count = 0

        if clean_branch_id:
            side_cid = self.validate_session_id(clean_branch_id)
            entry = await asyncio.to_thread(
                self._assert_branch_belongs_to_parent_sync,
                valid_sid,
                side_cid,
            )
            base_step_count = int(entry.get("base_step_count") or 0)
        else:
            side_cid = ""

        if not side_cid:
            try:
                start_resp = await self._rpc_post(
                    "StartCascade",
                    {
                        "baseTrajectoryIdentifier": {"cascadeId": valid_sid},
                        "source": "CORTEX_TRAJECTORY_SOURCE_INTERACTIVE_CASCADE",
                        "trajectoryType": "CORTEX_TRAJECTORY_TYPE_SIDE_QUESTION",
                    },
                    timeout=8.0,
                )
            except Exception as exc:
                logger.debug("Native StartCascade for /btw failed (%s), falling back to base ask_btw", exc)
                start_resp = None

            side_cid = str((start_resp or {}).get("cascadeId") or "").strip()
            if not side_cid:
                return await super().ask_btw(
                    valid_sid,
                    question,
                    model=model,
                    history=history,
                    branch_id=branch_id,
                    async_mode=async_mode,
                    timeout_seconds=timeout_seconds,
                )
            is_new_branch = True

        try:
            init_len = base_step_count
            try:
                init_resp = await self._rpc_post(
                    "GetCascadeTrajectorySteps",
                    {"cascadeId": side_cid},
                    timeout=5.0,
                )
                if isinstance(init_resp, dict) and isinstance(init_resp.get("steps"), list):
                    init_len = len(init_resp["steps"])
                    if is_new_branch:
                        base_step_count = init_len
            except Exception:
                pass

            evicted_ids = await asyncio.to_thread(
                self._register_btw_branch_sync,
                valid_sid,
                side_cid,
                title=question.strip(),
                base_step_count=base_step_count,
            )
            if evicted_ids:
                await self._cleanup_btw_branch_trajectories(evicted_ids)
            if is_new_branch:
                prompt_text = (
                    "[SIDE QUESTION (/btw) — READ-ONLY] "
                    "请仅基于当前父对话上下文直接、简明地回答用户的顺便提问，不要修改任何文件。\n\n"
                    f"{question.strip()}"
                )
            else:
                prompt_text = (
                    "[SIDE QUESTION (/btw) — READ-ONLY]\n\n"
                    f"{question.strip()}"
                )

            base_payload: dict[str, Any] = {
                "cascadeId": side_cid,
                "messageText": prompt_text,
                "items": [{"text": prompt_text}],
            }
            requested_model = await self._resolve_model_or_alias(chosen_model)
            send_payload = dict(base_payload)
            if requested_model:
                send_payload["cascadeConfig"] = {
                    "plannerConfig": {"requestedModel": requested_model},
                }

            try:
                await self._rpc_post("SendUserCascadeMessage", send_payload, timeout=8.0)
            except httpx.HTTPStatusError as exc:
                if requested_model and 400 <= exc.response.status_code < 500:
                    await self._rpc_post("SendUserCascadeMessage", base_payload, timeout=8.0)
                else:
                    raise

            if async_mode:
                return BtwQuestionResponse(
                    ok=True,
                    model=chosen_model,
                    branch_id=side_cid,
                    is_native_branch=True,
                    is_running=True,
                )

            deadline = time.monotonic() + timeout_seconds
            last_partial = ""
            while time.monotonic() < deadline:
                await asyncio.sleep(0.4)
                try:
                    steps_resp = await self._rpc_post(
                        "GetCascadeTrajectorySteps",
                        {"cascadeId": side_cid},
                        timeout=5.0,
                    )
                except Exception:
                    continue
                steps = steps_resp.get("steps") if isinstance(steps_resp, dict) else None
                if not isinstance(steps, list):
                    continue

                tail = steps[init_len:]
                last_user_idx = -1
                for idx, step in enumerate(tail):
                    if isinstance(step, dict) and step.get("type") == "CORTEX_STEP_TYPE_USER_INPUT":
                        last_user_idx = idx
                scan_slice = tail[last_user_idx + 1 :] if last_user_idx >= 0 else tail

                for step in reversed(scan_slice):
                    if not isinstance(step, dict):
                        continue
                    stype = str(step.get("type") or "")
                    sstatus = str(step.get("status") or "")
                    if stype == "CORTEX_STEP_TYPE_PLANNER_RESPONSE":
                        pr = step.get("plannerResponse") or {}
                        ans = str(pr.get("modifiedResponse") or pr.get("response") or "").strip()
                        if ans:
                            last_partial = ans
                        if sstatus == "CORTEX_STEP_STATUS_DONE" and ans:
                            return BtwQuestionResponse(
                                ok=True,
                                answer=ans,
                                model=chosen_model,
                                branch_id=side_cid,
                                is_native_branch=True,
                                is_running=False,
                            )
                        if sstatus == "CORTEX_STEP_STATUS_ERROR":
                            err_msg = str(pr.get("errorMessage") or "旁路提问执行失败").strip()
                            return BtwQuestionResponse(
                                ok=False,
                                model=chosen_model,
                                message=err_msg,
                                branch_id=side_cid,
                                is_native_branch=True,
                                is_running=False,
                            )
                        break

            if last_partial:
                return BtwQuestionResponse(
                    ok=True,
                    answer=last_partial,
                    model=chosen_model,
                    branch_id=side_cid,
                    is_native_branch=True,
                    is_running=False,
                )
            return BtwQuestionResponse(
                ok=False,
                model=chosen_model,
                message="旁路提问超时，未获取到完整回答",
                branch_id=side_cid,
                is_native_branch=True,
                is_running=False,
            )
        except Exception as exc:
            logger.warning("Native side-question ask_btw failed for %s: %s", valid_sid, exc)
            return BtwQuestionResponse(
                ok=False,
                model=chosen_model,
                message=f"旁路提问失败: {exc}",
                branch_id=side_cid,
                is_native_branch=bool(side_cid),
                is_running=False,
            )

    async def list_btw_branches(self, session_id: str) -> BtwBranchListResponse:
        valid_sid = self.validate_session_id(session_id)
        data = await asyncio.to_thread(self._load_btw_index_sync)
        entries = list(data["parents"].get(valid_sid) or [])
        summaries_map: dict[str, Any] = {}
        try:
            res = await self._rpc_post("GetAllCascadeTrajectories", {}, timeout=5.0)
            if isinstance(res, dict) and isinstance(res.get("trajectorySummaries"), dict):
                summaries_map = res["trajectorySummaries"]
        except Exception:
            pass

        out: list[BtwBranchSummary] = []
        for entry in entries:
            bid = str(entry.get("branch_id") or "").strip()
            if not bid:
                continue
            meta = summaries_map.get(bid)
            if summaries_map and not isinstance(meta, dict):
                continue
            status_str = str((meta or {}).get("status") or "")
            is_running = status_str == "CASCADE_RUN_STATUS_RUNNING"
            total_steps = int((meta or {}).get("stepCount") or 0)
            base_count = int(entry.get("base_step_count") or 0)
            branch_steps = max(0, total_steps - base_count) if total_steps > 0 else int(entry.get("step_count") or 0)
            out.append(
                BtwBranchSummary(
                    branch_id=bid,
                    parent_session_id=valid_sid,
                    title=str(entry.get("title") or "顺便问"),
                    updated_at=float(entry.get("updated_at") or entry.get("created_at") or 0.0),
                    step_count=branch_steps,
                    is_running=is_running,
                )
            )
        out.sort(key=lambda x: x.updated_at, reverse=True)
        return BtwBranchListResponse(supports_native_branches=True, branches=out)

    async def get_btw_branch_messages(
        self,
        session_id: str,
        branch_id: str,
    ) -> BtwBranchMessagesResponse:
        valid_sid = self.validate_session_id(session_id)
        valid_bid = self.validate_session_id(branch_id)
        entry = await asyncio.to_thread(
            self._assert_branch_belongs_to_parent_sync,
            valid_sid,
            valid_bid,
        )
        base_step_count = int(entry.get("base_step_count") or 0)

        is_running = False
        try:
            res = await self._rpc_post("GetAllCascadeTrajectories", {}, timeout=5.0)
            summaries = (res or {}).get("trajectorySummaries") if isinstance(res, dict) else None
            if isinstance(summaries, dict) and isinstance(summaries.get(valid_bid), dict):
                is_running = str(summaries[valid_bid].get("status") or "") == "CASCADE_RUN_STATUS_RUNNING"
        except Exception:
            pass

        try:
            steps_resp = await self._rpc_post(
                "GetCascadeTrajectorySteps",
                {"cascadeId": valid_bid},
                timeout=6.0,
            )
        except Exception as exc:
            return BtwBranchMessagesResponse(
                ok=False,
                branch_id=valid_bid,
                is_running=False,
                message=f"读取分支对话失败: {exc}",
            )

        steps = steps_resp.get("steps") if isinstance(steps_resp, dict) else None
        if not isinstance(steps, list):
            return BtwBranchMessagesResponse(ok=True, branch_id=valid_bid, is_running=is_running, messages=[])

        tail = steps[base_step_count:] if base_step_count <= len(steps) else steps
        messages: list[BtwBranchMessage] = []
        for idx, step in enumerate(tail):
            if not isinstance(step, dict):
                continue
            stype = str(step.get("type") or "")
            sstatus = str(step.get("status") or "")
            if stype == "CORTEX_STEP_TYPE_USER_INPUT":
                txt = self._extract_btw_user_text(step)
                if txt:
                    messages.append(
                        BtwBranchMessage(
                            role="user",
                            content=txt,
                            status=sstatus,
                            step_index=base_step_count + idx,
                        )
                    )
            elif stype == "CORTEX_STEP_TYPE_PLANNER_RESPONSE":
                pr = step.get("plannerResponse") or {}
                ans = str(pr.get("modifiedResponse") or pr.get("response") or "").strip()
                think = str(pr.get("thinking") or "").strip()
                if ans or think:
                    messages.append(
                        BtwBranchMessage(
                            role="assistant",
                            content=ans,
                            thinking=think,
                            status=sstatus,
                            step_index=base_step_count + idx,
                        )
                    )

        return BtwBranchMessagesResponse(
            ok=True,
            branch_id=valid_bid,
            is_running=is_running,
            messages=messages,
        )

    async def stop_btw_branch(
        self,
        session_id: str,
        branch_id: str,
    ) -> ActionAckResponse:
        valid_sid = self.validate_session_id(session_id)
        valid_bid = self.validate_session_id(branch_id)
        await asyncio.to_thread(
            self._assert_branch_belongs_to_parent_sync,
            valid_sid,
            valid_bid,
        )
        try:
            await self._rpc_post("CancelCascadeInvocation", {"cascadeId": valid_bid}, timeout=5.0)
            return ActionAckResponse(ok=True, message="已停止旁路生成")
        except Exception as exc:
            return ActionAckResponse(ok=False, message=f"停止旁路生成失败: {exc}")

    async def delete_btw_branch(
        self,
        session_id: str,
        branch_id: str,
    ) -> ActionAckResponse:
        valid_sid = self.validate_session_id(session_id)
        valid_bid = self.validate_session_id(branch_id)
        await asyncio.to_thread(
            self._assert_branch_belongs_to_parent_sync,
            valid_sid,
            valid_bid,
        )
        await self._cleanup_btw_branch_trajectories([valid_bid])
        await asyncio.to_thread(self._remove_btw_branch_sync, valid_bid)
        return ActionAckResponse(ok=True, message="已删除旁路分支")

    @staticmethod
    def _safe_int(value: Any) -> int:
        if isinstance(value, bool):
            return 0
        if isinstance(value, int):
            return value
        if isinstance(value, float):
            return int(value)
        if isinstance(value, str):
            raw = value.strip()
            if raw.isdigit():
                return int(raw)
        return 0

    @classmethod
    def _parse_context_window_from_gm(cls, gm_list: list[Any]) -> ContextWindowUsage | None:
        for entry in reversed(gm_list):
            if not isinstance(entry, dict):
                continue
            cm = entry.get("chatModel")
            if not isinstance(cm, dict):
                continue
            csm = cm.get("chatStartMetadata")
            cwm = csm.get("contextWindowMetadata") if isinstance(csm, dict) else None
            if not isinstance(cwm, dict):
                continue
            max_tokens = cls._safe_int(cwm.get("maxContextTokens"))
            used_tokens = cls._safe_int(cwm.get("estimatedTokensUsed"))
            tb = cwm.get("tokenBreakdown")
            groups: list[ContextTokenGroup] = []
            if isinstance(tb, dict):
                if used_tokens <= 0:
                    used_tokens = cls._safe_int(tb.get("totalTokens"))
                raw_groups = tb.get("groups")
                if isinstance(raw_groups, list):
                    for grp in raw_groups:
                        if not isinstance(grp, dict):
                            continue
                        name = str(grp.get("name") or "").strip()
                        tokens = cls._safe_int(grp.get("numTokens"))
                        token_type = str(grp.get("type") or "").strip()
                        if name and tokens > 0:
                            groups.append(
                                ContextTokenGroup(name=name, tokens=tokens, token_type=token_type)
                            )
            if max_tokens <= 0:
                continue
            groups.sort(key=lambda g: g.tokens, reverse=True)
            percent = round(min(100.0, max(0.0, (used_tokens / max_tokens) * 100.0)), 1)

            last_turn: ContextLastTurnUsage | None = None
            usage = cm.get("usage")
            if isinstance(usage, dict):
                in_tok = cls._safe_int(usage.get("inputTokens"))
                out_tok = cls._safe_int(usage.get("outputTokens"))
                cache_tok = cls._safe_int(usage.get("cacheReadTokens"))
                think_tok = cls._safe_int(usage.get("thinkingOutputTokens"))
                if in_tok > 0 or out_tok > 0 or cache_tok > 0:
                    last_turn = ContextLastTurnUsage(
                        input_tokens=in_tok,
                        output_tokens=out_tok,
                        cache_read_tokens=cache_tok,
                        thinking_tokens=think_tok,
                    )

            return ContextWindowUsage(
                used_tokens=used_tokens,
                max_tokens=max_tokens,
                percent=percent,
                groups=groups,
                last_turn=last_turn,
            )
        return None

    async def get_context_window(self, session_id: str) -> ContextWindowUsage | None:
        valid_sid = self.validate_session_id(session_id)
        now = time.monotonic()
        cached = self._context_cache.get(valid_sid)
        if cached is not None and (now - cached[0]) < 2.5:
            return cached[1]

        offset = self._context_gm_offsets.get(valid_sid, 0)
        payload: dict[str, Any] = {"cascadeId": valid_sid}
        if offset > 0:
            payload["generatorMetadataOffset"] = offset

        try:
            res = await self._rpc_post("GetCascadeTrajectoryGeneratorMetadata", payload, timeout=3.5)
        except Exception as exc:
            logger.debug("GetCascadeTrajectoryGeneratorMetadata failed for %s: %s", valid_sid, exc)
            return cached[1] if cached is not None else None

        gm = res.get("generatorMetadata") if isinstance(res, dict) else None
        if (not isinstance(gm, list) or not gm) and offset > 0:
            # Trajectory may have been compacted/reset; retry from 0.
            self._context_gm_offsets.pop(valid_sid, None)
            try:
                res = await self._rpc_post(
                    "GetCascadeTrajectoryGeneratorMetadata",
                    {"cascadeId": valid_sid},
                    timeout=3.5,
                )
                gm = res.get("generatorMetadata") if isinstance(res, dict) else None
                offset = 0
            except Exception:
                return cached[1] if cached is not None else None

        if not isinstance(gm, list) or not gm:
            self._context_cache[valid_sid] = (now, None)
            return None

        self._context_gm_offsets[valid_sid] = max(0, offset + len(gm) - 1)
        parsed = self._parse_context_window_from_gm(gm)
        if parsed is None and cached is not None:
            parsed = cached[1]
        self._context_cache[valid_sid] = (now, parsed)
        return parsed

    @staticmethod
    def _parse_revert_preview_files(payload: dict[str, Any]) -> list[RevertPreviewFile]:
        raw_previews = payload.get("codeEditPreviews")
        if not isinstance(raw_previews, list):
            return []
        files: list[RevertPreviewFile] = []
        seen: set[str] = set()
        for item in raw_previews:
            if not isinstance(item, dict):
                continue
            raw_uri = (
                item.get("fileUri")
                or item.get("uri")
                or item.get("absolutePath")
                or item.get("path")
                or ""
            )
            if isinstance(raw_uri, dict):
                raw_uri = raw_uri.get("path") or raw_uri.get("fsPath") or raw_uri.get("uri") or ""
            path_str = str(raw_uri).strip()
            if path_str.startswith("file:///"):
                from urllib.parse import unquote
                path_str = unquote(path_str[8:])
                if len(path_str) >= 2 and path_str[1] == ":":
                    pass
                elif not path_str.startswith("/"):
                    path_str = "/" + path_str
            if not path_str or path_str in seen:
                continue
            seen.add(path_str)
            action_raw = str(item.get("actionType") or item.get("action") or "").upper()
            action: Literal["modify", "create", "delete"] = "modify"
            if "DELETE" in action_raw or item.get("isDeletion") or item.get("willDelete"):
                action = "delete"
            elif "CREATE" in action_raw or item.get("isCreation"):
                action = "create"
            files.append(RevertPreviewFile(file_path=path_str, action=action))
        return files

    async def fork_session(self, session_id: str) -> ForkSessionResponse:
        sid = self.validate_session_id(session_id)
        if not await self.is_engine_alive():
            await self.ensure_engine_started(wait_ready=True, reason="on_demand")
        try:
            resp = await self._rpc_post(
                "StartCascade",
                {
                    "baseTrajectoryIdentifier": {"cascadeId": sid},
                    "source": "CORTEX_TRAJECTORY_SOURCE_INTERACTIVE_CASCADE",
                },
                timeout=8.0,
            )
        except Exception as exc:
            return ForkSessionResponse(
                ok=False,
                session_id=sid,
                message=f"分叉会话失败: {exc}",
            )
        new_sid = str((resp or {}).get("cascadeId") or "").strip()
        if not new_sid:
            return ForkSessionResponse(
                ok=False,
                session_id=sid,
                message="语言服务器未返回新分叉会话 ID",
            )
        return ForkSessionResponse(
            ok=True,
            session_id=sid,
            new_session_id=new_sid,
            message="已分叉出新会话",
        )

    async def get_revert_preview(self, session_id: str, step_index: int) -> RevertPreviewResponse:
        valid_sid = self.validate_session_id(session_id)
        auth_max = await asyncio.to_thread(self.read_authoritative_max_step_index_sync, valid_sid)
        if auth_max is not None and int(step_index) > auth_max:
            return RevertPreviewResponse(
                ok=False,
                supported=True,
                session_id=valid_sid,
                step_index=int(step_index),
                message=f"该步骤已在桌面端被回退（当前最新步骤为 #{auth_max}），请刷新会话",
            )
        try:
            res = await self._rpc_post(
                "GetRevertPreview",
                {"cascadeId": valid_sid, "stepIndex": int(step_index)},
                timeout=6.0,
            )
            files = self._parse_revert_preview_files(res if isinstance(res, dict) else {})
            return RevertPreviewResponse(
                ok=True,
                supported=True,
                session_id=valid_sid,
                step_index=int(step_index),
                files=files,
            )
        except Exception as exc:
            logger.warning("GetRevertPreview failed for %s step=%s: %s", valid_sid, step_index, exc)
            return RevertPreviewResponse(
                ok=False,
                supported=True,
                session_id=valid_sid,
                step_index=int(step_index),
                message=f"获取回退预览失败: {exc}",
            )

    async def revert_to_step(
        self,
        session_id: str,
        step_index: int,
        conversation_only: bool = True,
    ) -> RevertSessionResponse:
        valid_sid = self.validate_session_id(session_id)
        auth_max = await asyncio.to_thread(self.read_authoritative_max_step_index_sync, valid_sid)
        if auth_max is not None and int(step_index) > auth_max:
            return RevertSessionResponse(
                ok=False,
                session_id=valid_sid,
                step_index=int(step_index),
                conversation_only=bool(conversation_only),
                message=f"该步骤已在桌面端被回退（当前最新步骤为 #{auth_max}），请刷新会话",
            )
        try:
            await self._rpc_post(
                "RevertToCascadeStep",
                {
                    "cascadeId": valid_sid,
                    "stepIndex": int(step_index),
                    "conversationOnly": bool(conversation_only),
                },
                timeout=12.0,
            )
            self._context_gm_offsets.pop(valid_sid, None)
            self._context_cache.pop(valid_sid, None)
            conv_db = self.get_conversation_db_path(valid_sid)
            for _ in range(12):
                db_max = await asyncio.to_thread(read_conversation_db_max_step_index, conv_db)
                if db_max is not None and db_max < int(step_index):
                    break
                await asyncio.sleep(0.1)
            self.record_revert_ceiling(valid_sid, int(step_index))
            return RevertSessionResponse(
                ok=True,
                session_id=valid_sid,
                step_index=int(step_index),
                conversation_only=bool(conversation_only),
                message="已回退对话" + ("（保留代码）" if conversation_only else "并撤回代码修改"),
            )
        except Exception as exc:
            logger.warning("RevertToCascadeStep failed for %s step=%s: %s", valid_sid, step_index, exc)
            return RevertSessionResponse(
                ok=False,
                session_id=valid_sid,
                step_index=int(step_index),
                conversation_only=bool(conversation_only),
                message=f"回退失败: {exc}",
            )

    @staticmethod
    def _classify_skill_source(path_str: str) -> str:
        low = path_str.replace("\\", "/").lower()
        if "/builtin/" in low:
            return "builtin"
        if "/plugins/" in low:
            return "plugin"
        return "custom"

    async def get_extensions(self) -> NodeExtensionsResponse:
        mcp_res, plugins_res, skills_res = await asyncio.gather(
            self._rpc_post("GetMcpServerStates", {}, timeout=5.0),
            self._rpc_post("GetAllPlugins", {}, timeout=5.0),
            self._rpc_post("GetAllSkills", {}, timeout=5.0),
            return_exceptions=True,
        )

        mcp_servers: list[McpServerItem] = []
        if isinstance(mcp_res, dict):
            for st in mcp_res.get("states") or []:
                if not isinstance(st, dict):
                    continue
                spec = st.get("spec") if isinstance(st.get("spec"), dict) else {}
                name = str(spec.get("serverName") or st.get("serverName") or "").strip()
                if not name:
                    continue
                raw_status = str(st.get("status") or "").upper()
                err = str(st.get("error") or "").strip()
                if "READY" in raw_status:
                    norm_status = "ready"
                elif "DISABLED" in raw_status:
                    norm_status = "disabled"
                elif "ERROR" in raw_status or err:
                    norm_status = "error"
                elif "START" in raw_status or "INIT" in raw_status or "PENDING" in raw_status:
                    norm_status = "starting"
                else:
                    norm_status = "unknown"
                err_low = err.lower()
                auth_req = any(
                    kw in err_low
                    for kw in ("unauthorized", "401", "403", "oauth", "auth", "token", "sign in", "login")
                )
                tools = st.get("tools")
                mcp_servers.append(
                    McpServerItem(
                        name=name,
                        status=norm_status,
                        enabled=(norm_status != "disabled"),
                        tool_count=len(tools) if isinstance(tools, list) else 0,
                        error=err[:240],
                        auth_required=auth_req,
                    )
                )
        mcp_servers.sort(key=lambda m: (0 if m.status == "error" else 1, m.name.lower()))

        plugins: list[NodePluginItem] = []
        if isinstance(plugins_res, dict):
            for pl in plugins_res.get("plugins") or []:
                if not isinstance(pl, dict):
                    continue
                name = str(pl.get("name") or "").strip()
                if not name:
                    continue
                display_name = str(pl.get("displayName") or name).strip()
                desc = str(pl.get("description") or "").strip()
                ver = str(pl.get("version") or "").strip()
                logo = str(pl.get("logo") or "").strip()
                pl_skills = pl.get("skills")
                plugins.append(
                    NodePluginItem(
                        name=name,
                        display_name=display_name,
                        description=desc[:200],
                        version=ver,
                        logo_url=logo,
                        skill_count=len(pl_skills) if isinstance(pl_skills, list) else 0,
                        scope="global" if pl.get("isGlobal") else "workspace",
                    )
                )
        plugins.sort(key=lambda p: p.display_name.lower())

        skills: list[NodeSkillItem] = []
        if isinstance(skills_res, dict):
            seen_skills: set[str] = set()
            for sk in skills_res.get("skills") or []:
                if not isinstance(sk, dict):
                    continue
                name = str(sk.get("name") or "").strip()
                if not name or name in seen_skills:
                    continue
                seen_skills.add(name)
                path_str = str(sk.get("path") or "").strip()
                desc = str(sk.get("description") or "").strip()
                skills.append(
                    NodeSkillItem(
                        name=name,
                        description=desc[:220],
                        source=self._classify_skill_source(path_str),
                        path=path_str,
                    )
                )
        source_rank = {"custom": 0, "plugin": 1, "builtin": 2}
        skills.sort(key=lambda s: (source_rank.get(s.source, 9), s.name.lower()))

        return NodeExtensionsResponse(
            engine=self.engine_type,
            supports_mcp_control=True,
            mcp_servers=mcp_servers,
            plugins=plugins,
            skills=skills,
        )

    async def toggle_mcp_server(self, server_name: str, enabled: bool) -> ActionAckResponse:
        clean = server_name.strip()
        if not clean:
            return ActionAckResponse(ok=False, message="MCP 服务名不能为空")
        try:
            await self._rpc_post(
                "ToggleMcpServer",
                {"serverName": clean, "disabled": not enabled, "enabled": enabled},
                timeout=6.0,
            )
            return ActionAckResponse(ok=True, message=f"已{'启用' if enabled else '禁用'} MCP: {clean}")
        except Exception as exc:
            logger.warning("ToggleMcpServer failed for %s: %s", clean, exc)
            return ActionAckResponse(ok=False, message=f"切换 MCP 失败: {exc}")

    async def refresh_mcp_servers(self) -> ActionAckResponse:
        try:
            await self._rpc_post("RefreshMcpServers", {}, timeout=10.0)
            return ActionAckResponse(ok=True, message="已触发 MCP 服务刷新重连")
        except Exception as exc:
            logger.warning("RefreshMcpServers failed: %s", exc)
            return ActionAckResponse(ok=False, message=f"刷新 MCP 失败: {exc}")

    async def _resolve_mcp_server_name(self, raw_name: str) -> str:
        clean = raw_name.strip()
        short = clean.rsplit("/", 1)[-1].strip()
        try:
            res = await self._rpc_post("GetMcpServerStates", {}, timeout=5.0)
            states = res.get("states") if isinstance(res, dict) else None
            if isinstance(states, list):
                names = [
                    str((st.get("spec") or {}).get("serverName") or st.get("serverName") or "").strip()
                    for st in states
                    if isinstance(st, dict)
                ]
                for cand in names:
                    if cand.lower() == clean.lower() or cand.lower() == short.lower():
                        return cand
                for cand in names:
                    if cand.lower().startswith(f"{short.lower()}_") or cand.lower().endswith(f"_{short.lower()}"):
                        return cand
        except Exception:
            pass
        return ""

    async def start_remote_oauth(
        self,
        name: str,
        target_type: str = "auto",
        provider: str = "google",
    ) -> RemoteOAuthStartResponse:
        clean = name.strip()
        short = clean.rsplit("/", 1)[-1].strip()
        if not short:
            return RemoteOAuthStartResponse(ok=False, message="缺少插件或 MCP 名称")

        resolved_mcp = ""
        if target_type == "mcp":
            resolved_mcp = clean
        elif target_type == "auto":
            resolved_mcp = await self._resolve_mcp_server_name(clean)

        if resolved_mcp:
            try:
                res = await self._rpc_post("StartMcpOAuthSignIn", {"serverName": resolved_mcp}, timeout=8.0)
                auth_url = str(res.get("authUrl") or "").strip() if isinstance(res, dict) else ""
                if not auth_url:
                    return RemoteOAuthStartResponse(ok=False, message="未获取到授权链接")
                mode = "localhost_callback" if ("127.0.0.1" in auth_url or "localhost" in auth_url) else "paste"
                return RemoteOAuthStartResponse(
                    ok=True,
                    auth_url=auth_url,
                    mode=mode,
                    resolved_target_type="mcp",
                    resolved_name=resolved_mcp,
                )
            except Exception as exc:
                if target_type == "mcp":
                    return RemoteOAuthStartResponse(ok=False, message=f"启动 MCP 授权失败: {exc}")

        try:
            res = await self._rpc_post(
                "StartPluginAuthSignIn",
                {"plugin": short, "provider": (provider or "google").strip() or "google"},
                timeout=8.0,
            )
            auth_url = str(res.get("authUrl") or "").strip() if isinstance(res, dict) else ""
            if not auth_url:
                return RemoteOAuthStartResponse(ok=False, message="未获取到插件授权链接")
            mode = "localhost_callback" if ("127.0.0.1" in auth_url or "localhost" in auth_url) else "paste"
            return RemoteOAuthStartResponse(
                ok=True,
                auth_url=auth_url,
                mode=mode,
                resolved_target_type="plugin",
                resolved_name=short,
            )
        except Exception as exc:
            return RemoteOAuthStartResponse(ok=False, message=f"启动插件授权失败: {exc}")

    async def complete_remote_oauth(
        self,
        name: str,
        target_type: str,
        code_or_url: str,
        state: str = "",
    ) -> ActionAckResponse:
        from urllib.parse import parse_qs, urlparse

        raw_input = code_or_url.strip()
        if not raw_input:
            return ActionAckResponse(ok=False, message="请先粘贴授权码或回调链接")

        if target_type == "plugin":
            parsed = urlparse(raw_input)
            if (
                parsed.scheme != "http"
                or parsed.hostname not in ("127.0.0.1", "localhost")
                or parsed.port is None
                or not (1024 <= parsed.port <= 65535)
                or not parsed.path.startswith("/callback")
            ):
                return ActionAckResponse(
                    ok=False,
                    message="请粘贴完整的本地回调链接（http://127.0.0.1:<端口>/callback?code=...）",
                )
            try:
                async with httpx.AsyncClient(timeout=10.0, follow_redirects=False) as client:
                    resp = await client.get(raw_input)
                if 200 <= resp.status_code < 400:
                    return ActionAckResponse(ok=True, message=f"已完成插件 {name} 的远程授权")
                return ActionAckResponse(
                    ok=False,
                    message=f"本地回调返回状态 {resp.status_code}，请重试授权",
                )
            except Exception as exc:
                return ActionAckResponse(ok=False, message=f"转发本地授权回调失败: {exc}")

        # MCP OAuth completion
        code = raw_input
        resolved_state = state.strip()
        if raw_input.startswith("http://") or raw_input.startswith("https://"):
            qs = parse_qs(urlparse(raw_input).query)
            if qs.get("code"):
                code = qs["code"][0].strip()
            if qs.get("state") and not resolved_state:
                resolved_state = qs["state"][0].strip()

        payload: dict[str, Any] = {"serverName": name.strip(), "code": code}
        if resolved_state:
            payload["state"] = resolved_state
        try:
            await self._rpc_post("CompleteMcpOAuth", payload, timeout=12.0)
            try:
                await self._rpc_post("RefreshMcpServers", {}, timeout=8.0)
            except Exception:
                pass
            return ActionAckResponse(ok=True, message=f"已完成 MCP ({name}) 授权并刷新连接")
        except Exception as exc:
            if isinstance(exc, httpx.HTTPStatusError) and hasattr(self, "_extract_rpc_error_detail"):
                detail = self._extract_rpc_error_detail(exc)
            else:
                detail = str(exc)
            return ActionAckResponse(ok=False, message=f"完成授权失败: {detail}")

    @staticmethod
    def _discover_antigravity_desktop_exe() -> Path | None:
        if sys.platform != "win32":
            return None
        candidates: list[Path] = []
        local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
        if local_app_data:
            candidates.append(Path(local_app_data) / "Programs" / "antigravity" / "Antigravity.exe")
        candidates.append(Path.home() / "AppData" / "Local" / "Programs" / "antigravity" / "Antigravity.exe")
        for cand in candidates:
            if cand.is_file():
                return cand
        return None

    @staticmethod
    def _no_window_flags() -> int:
        return getattr(subprocess, "CREATE_NO_WINDOW", 0) if sys.platform == "win32" else 0

    @classmethod
    def _is_antigravity_running_sync(cls) -> bool:
        probe = subprocess.run(
            ["tasklist", "/FI", "IMAGENAME eq Antigravity.exe", "/NH"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            check=False,
            timeout=5,
            creationflags=cls._no_window_flags(),
        )
        return "antigravity.exe" in (probe.stdout or "").lower()

    @staticmethod
    def _spawn_antigravity_exe_sync(exe_path: Path) -> None:
        """Launch Antigravity.exe in the interactive Explorer desktop session without killing existing processes."""
        try:
            subprocess.Popen(
                ["explorer.exe", str(exe_path)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                stdin=subprocess.DEVNULL,
            )
        except Exception:
            os.startfile(str(exe_path))  # type: ignore[attr-defined]

    async def ensure_engine_started(self, *, wait_ready: bool = False, reason: str = "startup") -> bool:
        """Auto-launch Antigravity.exe on Windows when absent, respecting cooldown and without killing processes."""
        if sys.platform != "win32" or not getattr(self.config, "auto_launch_ide", True):
            return await self.is_engine_alive()
        if await self.is_engine_alive():
            return True

        async with self._auto_launch_lock:
            if await self.is_engine_alive():
                return True
            cooldown = 15.0 if wait_ready else 60.0
            now = time.monotonic()
            if self._last_auto_launch_ts <= 0 or (now - self._last_auto_launch_ts) >= cooldown:
                exe_path = self._discover_antigravity_desktop_exe()
                if exe_path is not None:
                    self._last_auto_launch_ts = now
                    try:
                        running = await asyncio.to_thread(self._is_antigravity_running_sync)
                    except Exception:
                        running = False
                    if not running:
                        logger.info("Auto-launching Antigravity.exe (%s): %s", reason, exe_path)
                        try:
                            await asyncio.to_thread(self._spawn_antigravity_exe_sync, exe_path)
                        except Exception as exc:
                            logger.warning("Failed to auto-launch Antigravity.exe (%s): %s", reason, exc)
                    self._hub_cache = None
                    self._hub_cache_ts = 0.0

        if not wait_ready:
            return False

        deadline = time.monotonic() + 18.0
        while time.monotonic() < deadline:
            await asyncio.sleep(0.8)
            if await self.is_engine_alive():
                return True
        return False

    async def restart_engine_app(self) -> ActionAckResponse:
        """Gracefully restart Antigravity desktop app on Windows so newly switched account takes effect."""
        if sys.platform != "win32":
            return ActionAckResponse(ok=False, message="仅 Windows 桌面端节点支持远程重启 IDE")

        exe_path = self._discover_antigravity_desktop_exe()
        if exe_path is None:
            return ActionAckResponse(ok=False, message="未在默认安装目录找到 Antigravity.exe")

        def _stop_and_launch() -> None:
            # 1. Kill entire Antigravity process tree so Electron single-instance lock is released cleanly.
            subprocess.run(
                ["taskkill", "/IM", "Antigravity.exe", "/T", "/F"],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                check=False,
                timeout=10,
                creationflags=self._no_window_flags(),
            )
            wait_exit = time.monotonic() + 6.0
            while time.monotonic() < wait_exit and self._is_antigravity_running_sync():
                time.sleep(0.4)
            time.sleep(0.8)

            # 2. Launch via Windows Explorer shell so Electron starts in the interactive desktop
            #    session with normal window visibility (identical to double-clicking the app icon),
            #    instead of inheriting hidden PowerShell / DETACHED_PROCESS attributes.
            self._spawn_antigravity_exe_sync(exe_path)

            # 3. Verify a fresh Antigravity.exe process actually spawned.
            wait_spawn = time.monotonic() + 6.0
            while time.monotonic() < wait_spawn:
                if self._is_antigravity_running_sync():
                    return
                time.sleep(0.4)
            # Fallback direct launch via os.startfile if explorer.exe didn't spawn it.
            os.startfile(str(exe_path))  # type: ignore[attr-defined]

        try:
            await asyncio.to_thread(_stop_and_launch)
        except Exception as exc:
            return ActionAckResponse(ok=False, message=f"重启 Antigravity 桌面端失败: {exc}")

        # Clear cached hub discovery & model catalog so the next probe discovers the fresh language server.
        self._hub_cache = None
        self._hub_cache_ts = 0.0
        self._model_catalog_cache = None
        self._last_models_sync = 0.0

        deadline = time.monotonic() + 20.0
        while time.monotonic() < deadline:
            await asyncio.sleep(1.2)
            try:
                alive, _, _ = await self.get_engine_health_detail()
                if alive:
                    return ActionAckResponse(
                        ok=True,
                        message="已重启 Antigravity 桌面端并重新连接就绪",
                    )
            except Exception:
                continue

        return ActionAckResponse(
            ok=True,
            message="已拉起 Antigravity 桌面端，服务仍在初始化中，请稍候几秒刷新配额",
        )


IdeEngineProvider = WindowsEngineProvider
