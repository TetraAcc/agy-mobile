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
import sys
import time
from pathlib import Path
from typing import Any

import httpx

from agy_hub.agent.approvals import build_user_interaction_payload, extract_pending_approvals
from agy_hub.agent.config import AgentConfig
from agy_hub.agent.providers.base import BaseEngineProvider, mask_account_email
from agy_hub.common.sandbox import RootRegistry
from agy_hub.common.transcript import parse_all_workspace_paths
from agy_hub.common.schemas import (
    ActionAckResponse,
    ApprovalDecisionRequest,
    ApprovalDecisionResponse,
    BtwHistoryItem,
    BtwQuestionResponse,
    ContextLastTurnUsage,
    ContextTokenGroup,
    ContextWindowUsage,
    CreateSessionResponse,
    DeleteSessionResponse,
    ModelOption,
    ModelsResponse,
    PinSessionResponse,
    QuotaBucket,
    QuotaGroup,
    QuotaResponse,
    RenameSessionResponse,
    RestoreSessionResponse,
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
        self._orchestrator_by_core: dict[str, str] = {}
        self._last_models_sync: float = 0.0
        self._context_gm_offsets: dict[str, int] = {}
        self._context_cache: dict[str, tuple[float, ContextWindowUsage | None]] = {}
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

            models.append(
                ModelOption(
                    id=model_id,
                    label=label,
                    group=self.infer_model_group(model_id, label),
                    tag=tag,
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

    async def send_message(
        self,
        session_id: str,
        content: str,
        model: str | None = None,
        workspace_path: str | None = None,
    ) -> ActionAckResponse:
        sid = self.validate_session_id(session_id)
        base_payload: dict[str, Any] = {
            "cascadeId": sid,
            "messageText": content,
            "items": [{"text": content}],
        }
        requested_model = await self._resolve_model_or_alias(model) if (model and model.strip()) else None
        payload = dict(base_payload)
        if requested_model:
            payload["cascadeConfig"] = {
                "plannerConfig": {
                    "requestedModel": requested_model,
                }
            }
        try:
            await self._rpc_post("SendUserCascadeMessage", payload, timeout=5.0)
            msg = f"Sent via Connect-RPC (model={model.strip()})" if requested_model and model else "Sent via Connect-RPC"
            return ActionAckResponse(ok=True, session_id=sid, message=msg)
        except httpx.HTTPStatusError as exc:
            if requested_model and 400 <= exc.response.status_code < 500:
                logger.warning(
                    "SendUserCascadeMessage rejected cascadeConfig (%s), retrying without model override",
                    exc,
                )
                try:
                    await self._rpc_post("SendUserCascadeMessage", base_payload, timeout=5.0)
                    return ActionAckResponse(ok=True, session_id=sid, message="Sent via Connect-RPC")
                except Exception as retry_exc:
                    logger.warning("SendUserCascadeMessage retry failed (%s), falling back to agentapi", retry_exc)
            else:
                logger.warning("SendUserCascadeMessage failed (%s), falling back to agentapi", exc)
        except Exception as exc:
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
    ) -> CreateSessionResponse:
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
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            cwd=str(run_cwd) if run_cwd.exists() else None,
            env=sub_env,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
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
        if isinstance(status_res, dict):
            user_status = status_res.get("userStatus")
            if isinstance(user_status, dict):
                account_email = mask_account_email(str(user_status.get("email") or ""))
                tier_obj = user_status.get("userTier")
                if isinstance(tier_obj, dict):
                    account_tier = str(tier_obj.get("name") or "").strip()

        if isinstance(quota_res, Exception):
            return QuotaResponse(
                groups=[],
                description=f"Failed to retrieve Windows quota: {quota_res}",
                account_email=account_email,
                account_tier=account_tier,
            )

        data = quota_res
        if not data:
            return QuotaResponse(
                groups=[],
                description="Antigravity LanguageServer is not running",
                account_email=account_email,
                account_tier=account_tier,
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

    async def ask_btw(
        self,
        session_id: str,
        question: str,
        *,
        model: str | None = None,
        history: list[BtwHistoryItem] | None = None,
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
                timeout_seconds=timeout_seconds,
            )

        valid_sid = self.validate_session_id(clean_sid)
        chosen_model = (model or "").strip() or "gemini-3.8-flash-high"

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
                timeout_seconds=timeout_seconds,
            )

        completed = False
        try:
            init_len = 0
            try:
                init_resp = await self._rpc_post(
                    "GetCascadeTrajectorySteps",
                    {"cascadeId": side_cid},
                    timeout=5.0,
                )
                if isinstance(init_resp, dict) and isinstance(init_resp.get("steps"), list):
                    init_len = len(init_resp["steps"])
            except Exception:
                init_len = 0

            prompt_parts = [
                "[SIDE QUESTION (/btw) — READ-ONLY] 请仅基于当前父对话上下文直接、简明地回答用户的顺便提问，不要修改任何文件。"
            ]
            if history:
                hist_lines: list[str] = []
                for item in history[-6:]:
                    role = "User" if item.role.strip().lower() == "user" else "Assistant"
                    c = (item.content or "").strip()
                    if c:
                        hist_lines.append(f"[{role}] {c[:600]}")
                if hist_lines:
                    prompt_parts.append("[本次 /btw 历史追问]\n" + "\n".join(hist_lines))
            prompt_parts.append(question.strip())
            prompt_text = "\n\n".join(prompt_parts)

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
                            completed = True
                            return BtwQuestionResponse(ok=True, answer=ans, model=chosen_model)
                        if sstatus == "CORTEX_STEP_STATUS_ERROR":
                            err_msg = str(pr.get("errorMessage") or "旁路提问执行失败").strip()
                            completed = True
                            return BtwQuestionResponse(ok=False, model=chosen_model, message=err_msg)
                        break

            if last_partial:
                completed = True
                return BtwQuestionResponse(ok=True, answer=last_partial, model=chosen_model)
            return BtwQuestionResponse(ok=False, model=chosen_model, message="旁路提问超时，未获取到完整回答")
        except Exception as exc:
            logger.warning("Native side-question ask_btw failed for %s: %s", valid_sid, exc)
            return BtwQuestionResponse(ok=False, model=chosen_model, message=f"旁路提问失败: {exc}")
        finally:
            if not completed:
                try:
                    await self._rpc_post("CancelCascadeInvocation", {"cascadeId": side_cid}, timeout=3.0)
                except Exception:
                    pass
            try:
                await self._rpc_post("DeleteCascadeTrajectory", {"cascadeId": side_cid}, timeout=5.0)
            except Exception:
                pass
            try:
                await asyncio.to_thread(self._purge_session_files_sync, side_cid)
            except Exception:
                pass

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


IdeEngineProvider = WindowsEngineProvider
