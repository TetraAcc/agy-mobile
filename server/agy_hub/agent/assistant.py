"""Personal Assistant overview & lightweight action runner for AGY Node Agent."""

from __future__ import annotations

import asyncio
import hashlib
import json
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import threading
import time
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from agy_hub.common.extensions import ALL_ASSISTANT_PLUGINS, AgentAssistantExtensionConfig

_JST = timezone(timedelta(hours=9))
_DONE_STATUSES = (
    "completed_user_confirmed",
    "completed_verified",
    "cancelled",
    "submitted",
    "submitted_receipt_reported",
)
_QUOTA_TTL_SECONDS = 300.0

_QUOTA_SERVICES: tuple[tuple[str, str, str, str, str, float], ...] = (
    ("tavily", "Tavily", "api_keys", "tavily_min_remaining", "次", 100.0),
    ("openrouter", "OpenRouter", "openrouter_api_keys", "openrouter_min_balance", "$", 1.0),
    ("deepseek", "DeepSeek", "deepseek_api_keys", "deepseek_min_balance", "¥", 5.0),
    ("github", "GitHub", "github_tokens", "github_min_remaining", "次", 500.0),
    ("siliconflow", "SiliconFlow", "siliconflow_api_keys", "siliconflow_min_balance", "¥", 5.0),
    ("moonshot", "Moonshot (Kimi)", "moonshot_api_keys", "moonshot_min_balance", "¥", 5.0),
    ("zhipu", "智谱 (GLM)", "zhipu_api_keys", "zhipu_min_balance", "¥", 5.0),
    ("serper", "Serper", "serper_api_keys", "serper_min_credits", "次", 100.0),
)


def _mask_secret(raw: str) -> str:
    s = (raw or "").strip()
    if len(s) > 12:
        return f"{s[:4]}…{s[-4:]}"
    if len(s) > 6:
        return f"{s[:2]}…{s[-2:]}"
    return "***"


def _key_fingerprint(raw: str) -> str:
    return hashlib.sha256(raw.strip().encode("utf-8")).hexdigest()[:12]


def _normalize_key_list(raw: Any) -> list[str]:
    if isinstance(raw, list):
        return [str(x).strip() for x in raw if str(x).strip()]
    if isinstance(raw, str):
        return [x.strip() for x in raw.split(",") if x.strip()]
    return []


_ASSISTANT_IO_LOCK = threading.RLock()


def _atomic_write_json(path: Path, data: dict[str, Any]) -> None:
    with _ASSISTANT_IO_LOCK:
        path.parent.mkdir(parents=True, exist_ok=True)
        if path.is_file():
            bak = path.with_suffix(path.suffix + ".bak")
            try:
                shutil.copy2(path, bak)
                try:
                    os.chmod(bak, 0o600)
                except OSError:
                    pass
            except OSError:
                pass
        fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
        try:
            try:
                os.chmod(tmp_name, 0o600)
            except OSError:
                pass
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
                handle.flush()
            os.replace(tmp_name, path)
            tmp_name = ""
            try:
                os.chmod(path, 0o600)
            except OSError:
                pass
        finally:
            if tmp_name and os.path.exists(tmp_name):
                try:
                    os.unlink(tmp_name)
                except OSError:
                    pass


def _sqlite_ro_uri(path: Path) -> str:
    norm = str(path.resolve()).replace("\\", "/")
    if not norm.startswith("/"):
        norm = f"/{norm}"
    return f"file://{norm}?mode=ro"


@dataclass
class AssistantPaths:
    webclass_bin: Path
    mail_db: Path
    mail_runner: Path
    mail_runtime_dir: Path
    quota_bin: Path
    webclass_config: Path = Path()
    mail_config: Path = Path()
    quota_local_config: Path = Path()
    quota_astr_config: Path = Path()

    def __post_init__(self) -> None:
        if not str(self.webclass_config) or str(self.webclass_config) == ".":
            self.webclass_config = self.webclass_bin.parent / "webclass-config.json"
        if not str(self.mail_config) or str(self.mail_config) == ".":
            self.mail_config = self.mail_runtime_dir / "config.json"
        if not str(self.quota_local_config) or str(self.quota_local_config) == ".":
            self.quota_local_config = self.quota_bin.parent / "quota.json"
        if not str(self.quota_astr_config) or str(self.quota_astr_config) == ".":
            self.quota_astr_config = self.quota_bin.parent / "astr_quota.json"

    @classmethod
    def from_env(cls) -> "AssistantPaths":
        home = Path.home()
        mail_runtime = Path(
            os.environ.get("ASTRBOT_MAIL_RUNTIME_DIR", str(home / ".local" / "share" / "astrbot-mail"))
        ).expanduser()
        webclass_dir = Path(
            os.environ.get("WEBCLASS_SYNC_DIR", str(home / ".local" / "share" / "webclass-sync"))
        ).expanduser()
        raw_mail_runner = os.environ.get("AGY_ASSISTANT_MAIL_RUNNER", "").strip()
        mail_runner = Path(raw_mail_runner).expanduser() if raw_mail_runner else Path()
        return cls(
            webclass_bin=Path(os.environ.get("AGY_ASSISTANT_WEBCLASS_BIN", str(home / ".local" / "bin" / "agy-webclass"))).expanduser(),
            mail_db=Path(os.environ.get("AGY_ASSISTANT_MAIL_DB", str(mail_runtime / "mail.sqlite3"))).expanduser(),
            mail_runner=mail_runner,
            mail_runtime_dir=mail_runtime,
            quota_bin=Path(os.environ.get("AGY_ASSISTANT_QUOTA_BIN", str(home / ".local" / "bin" / "agy-quota"))).expanduser(),
            webclass_config=Path(
                os.environ.get("AGY_ASSISTANT_WEBCLASS_CONFIG", str(webclass_dir / "config.json"))
            ).expanduser(),
            mail_config=Path(
                os.environ.get("AGY_ASSISTANT_MAIL_CONFIG", str(mail_runtime / "config.json"))
            ).expanduser(),
            quota_local_config=Path(
                os.environ.get("AGY_QUOTA_CONFIG", str(home / ".config" / "agy-tools" / "quota.json"))
            ).expanduser(),
            quota_astr_config=Path(
                os.environ.get(
                    "AGY_QUOTA_ASTR_CONFIG",
                    str(home / ".astrbot" / "data" / "config" / "astrbot_plugin_tavily_quota_config.json"),
                )
            ).expanduser(),
        )

    @classmethod
    def from_config(cls, cfg: AgentAssistantExtensionConfig) -> "AssistantPaths":
        base = cls.from_env()
        mail_runtime = (
            Path(cfg.mail.runtime_dir).expanduser()
            if cfg.mail.runtime_dir.strip()
            else base.mail_runtime_dir
        )
        return cls(
            webclass_bin=Path(cfg.webclass.bin_path).expanduser() if cfg.webclass.bin_path.strip() else base.webclass_bin,
            mail_db=Path(cfg.mail.db_path).expanduser() if cfg.mail.db_path.strip() else (mail_runtime / "mail.sqlite3" if cfg.mail.runtime_dir.strip() else base.mail_db),
            mail_runner=Path(cfg.mail.runner_path).expanduser() if cfg.mail.runner_path.strip() else base.mail_runner,
            mail_runtime_dir=mail_runtime,
            quota_bin=Path(cfg.quota.bin_path).expanduser() if cfg.quota.bin_path.strip() else base.quota_bin,
            webclass_config=Path(cfg.webclass.config_path).expanduser() if cfg.webclass.config_path.strip() else base.webclass_config,
            mail_config=Path(cfg.mail.config_path).expanduser() if cfg.mail.config_path.strip() else (mail_runtime / "config.json" if cfg.mail.runtime_dir.strip() else base.mail_config),
            quota_local_config=Path(cfg.quota.local_config_path).expanduser() if cfg.quota.local_config_path.strip() else base.quota_local_config,
            quota_astr_config=Path(cfg.quota.extra_config_path).expanduser() if cfg.quota.extra_config_path.strip() else base.quota_astr_config,
        )


class AssistantService:
    """Queries local personal-assistant tools and dispatches whitelisted lightweight actions."""

    def __init__(
        self,
        paths: AssistantPaths | None = None,
        *,
        enabled_plugins: set[str] | None = None,
    ) -> None:
        self.paths = paths or AssistantPaths.from_env()
        self.enabled_plugins: set[str] = (
            set(ALL_ASSISTANT_PLUGINS)
            if enabled_plugins is None
            else {p for p in enabled_plugins if p in ALL_ASSISTANT_PLUGINS}
        )
        self._quota_cache: tuple[float, dict[str, Any]] | None = None

    @classmethod
    def from_config(cls, cfg: AgentAssistantExtensionConfig) -> "AssistantService":
        return cls(
            paths=AssistantPaths.from_config(cfg),
            enabled_plugins=cfg.enabled_plugin_names(),
        )

    def _effective_plugins(self, allowed_plugins: set[str] | None = None) -> set[str]:
        if allowed_plugins is None:
            return set(self.enabled_plugins)
        return self.enabled_plugins.intersection(allowed_plugins)

    def is_available(self, allowed_plugins: set[str] | None = None) -> bool:
        active = self._effective_plugins(allowed_plugins)
        if not active:
            return False
        return any(
            (
                "webclass" in active and self.paths.webclass_bin.is_file(),
                "mail" in active and self.paths.mail_db.is_file(),
                "quota" in active and self.paths.quota_bin.is_file(),
            )
        )

    @staticmethod
    async def _run_exec(
        cmd: list[str],
        *,
        timeout: float = 15.0,
        cwd: Path | None = None,
        env: dict[str, str] | None = None,
    ) -> tuple[int, str, str]:
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            cwd=str(cwd) if cwd else None,
            env=env,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        try:
            out_b, err_b = await asyncio.wait_for(proc.communicate(), timeout=timeout)
        except asyncio.TimeoutError:
            try:
                proc.kill()
                await proc.wait()
            except Exception:
                pass
            return 124, "", f"执行超时 (>{int(timeout)}s)"
        return (
            int(proc.returncode or 0),
            out_b.decode("utf-8", errors="replace"),
            err_b.decode("utf-8", errors="replace"),
        )

    async def _fetch_webclass_pending(self) -> dict[str, Any]:
        if not self.paths.webclass_bin.is_file():
            return {"available": False, "count": 0, "items": []}
        code, out, err = await self._run_exec([str(self.paths.webclass_bin), "pending", "--json"], timeout=12.0)
        if code != 0:
            return {"available": True, "count": 0, "items": [], "error": (err or out).strip()[:180]}
        try:
            data = json.loads(out)
            items = data.get("pending") if isinstance(data.get("pending"), list) else []
            return {"available": True, "count": int(data.get("count") or len(items)), "items": items}
        except Exception as exc:
            return {"available": True, "count": 0, "items": [], "error": f"解析失败: {exc}"}

    def _read_mail_and_events_sync(self) -> tuple[dict[str, Any], list[dict[str, Any]]]:
        if not self.paths.mail_db.is_file():
            return {"available": False, "accounts": [], "active_todos": 0}, []

        conn = sqlite3.connect(_sqlite_ro_uri(self.paths.mail_db), uri=True, timeout=5.0)
        conn.row_factory = sqlite3.Row
        try:
            accounts: list[dict[str, Any]] = []
            try:
                for row in conn.execute(
                    "SELECT account, last_read_success, last_organize_success FROM accounts ORDER BY account"
                ).fetchall():
                    accounts.append(
                        {
                            "account": str(row["account"] or ""),
                            "last_read_success": str(row["last_read_success"] or ""),
                            "last_organize_success": str(row["last_organize_success"] or ""),
                        }
                    )
            except sqlite3.Error:
                pass

            active_todos = 0
            events: list[dict[str, Any]] = []
            try:
                placeholders = ",".join("?" for _ in _DONE_STATUSES)
                active_todos = int(
                    conn.execute(
                        f"SELECT COUNT(1) FROM items WHERE status NOT IN ({placeholders})",
                        _DONE_STATUSES,
                    ).fetchone()[0]
                )

                now_jst = datetime.now(_JST)
                today_prefix = now_jst.strftime("%Y-%m-%d")
                end_prefix = (now_jst + timedelta(days=14)).strftime("%Y-%m-%d")
                rows = conn.execute(
                    f"""
                    SELECT id, title, source_kind,
                           COALESCE(NULLIF(event_start, ''), NULLIF(event_at, ''), NULLIF(deadline, '')) AS sort_time
                    FROM items
                    WHERE status NOT IN ({placeholders})
                      AND COALESCE(NULLIF(event_start, ''), NULLIF(event_at, ''), NULLIF(deadline, '')) IS NOT NULL
                    ORDER BY sort_time ASC
                    """,
                    _DONE_STATUSES,
                ).fetchall()
                for r in rows:
                    st = str(r["sort_time"] or "").strip()
                    if not st:
                        continue
                    date_part = st[:10]
                    if date_part < today_prefix or date_part > end_prefix:
                        continue
                    events.append(
                        {
                            "id": str(r["id"] or ""),
                            "title": str(r["title"] or ""),
                            "time": st,
                            "source_kind": str(r["source_kind"] or ""),
                        }
                    )
                    if len(events) >= 6:
                        break
            except sqlite3.Error:
                pass

            return {"available": True, "accounts": accounts, "active_todos": active_todos}, events
        finally:
            conn.close()

    async def _fetch_quota(self, refresh: bool = False) -> dict[str, Any]:
        if not self.paths.quota_bin.is_file():
            return {"available": False, "items": [], "alerts": []}
        now = time.monotonic()
        if not refresh and self._quota_cache and (now - self._quota_cache[0]) < _QUOTA_TTL_SECONDS:
            return self._quota_cache[1]

        code, out, err = await self._run_exec(
            [str(self.paths.quota_bin), "all", "--json", "--check-alerts"],
            timeout=18.0,
        )
        if code != 0:
            return {"available": True, "items": [], "alerts": [], "error": (err or out).strip()[:180]}
        try:
            data = json.loads(out)
            res = {
                "available": True,
                "items": data.get("items") if isinstance(data.get("items"), list) else [],
                "alerts": data.get("alerts") if isinstance(data.get("alerts"), list) else [],
            }
            self._quota_cache = (now, res)
            return res
        except Exception as exc:
            return {"available": True, "items": [], "alerts": [], "error": f"解析失败: {exc}"}

    async def get_overview(
        self,
        refresh_quota: bool = False,
        *,
        allowed_plugins: set[str] | None = None,
    ) -> dict[str, Any]:
        active = self._effective_plugins(allowed_plugins)
        if not self.is_available(active):
            return {"available": False}

        async def _empty_webclass() -> dict[str, Any]:
            return {"available": False, "count": 0, "items": []}

        async def _empty_mail() -> tuple[dict[str, Any], list[dict[str, Any]]]:
            return {"available": False, "accounts": [], "active_todos": 0}, []

        async def _empty_quota() -> dict[str, Any]:
            return {"available": False, "items": [], "alerts": []}

        webclass_task = asyncio.create_task(
            self._fetch_webclass_pending() if "webclass" in active else _empty_webclass()
        )
        mail_task = (
            asyncio.to_thread(self._read_mail_and_events_sync)
            if "mail" in active
            else asyncio.create_task(_empty_mail())
        )
        quota_task = asyncio.create_task(
            self._fetch_quota(refresh=refresh_quota) if "quota" in active else _empty_quota()
        )

        webclass, (mail, events), quota = await asyncio.gather(
            webclass_task, mail_task, quota_task
        )
        return {
            "available": True,
            "generated_at": datetime.now(_JST).isoformat(),
            "enabled_plugins": sorted(active),
            "webclass": webclass,
            "events": events,
            "mail": mail,
            "quota": quota,
        }

    async def run_action(
        self,
        action: str,
        payload: dict[str, Any] | None = None,
        *,
        allowed_plugins: set[str] | None = None,
    ) -> dict[str, Any]:
        act = (action or "").strip().lower()
        active = self._effective_plugins(allowed_plugins)

        if act in {"mail_report", "mail_organize"}:
            if "mail" not in active:
                return {"ok": False, "message": "多邮箱插件未启用"}
            if not str(self.paths.mail_runner) or str(self.paths.mail_runner) == "." or not self.paths.mail_runner.is_file():
                return {"ok": False, "message": "未找到多邮箱整理脚本"}
            env = dict(os.environ, PYTHONUNBUFFERED="1", ASTRBOT_MAIL_RUNTIME_DIR=str(self.paths.mail_runtime_dir))
            if act == "mail_organize":
                code, out, err = await self._run_exec(
                    [sys.executable, str(self.paths.mail_runner), "--organize"],
                    timeout=180.0,
                    cwd=self.paths.mail_runner.parent,
                    env=env,
                )
                if code != 0:
                    return {"ok": False, "message": f"整理失败 (exit {code}): {(err or out)[-300:]}"}
            code, out, err = await self._run_exec(
                [sys.executable, str(self.paths.mail_runner), "--report"],
                timeout=90.0,
                cwd=self.paths.mail_runner.parent,
                env=env,
            )
            if code != 0:
                return {"ok": False, "message": f"生成报告失败 (exit {code}): {(err or out)[-300:]}"}
            lines = [ln for ln in out.splitlines() if not re.match(r"^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\]", ln)]
            return {"ok": True, "message": "\n".join(lines).strip() or "已完成"}

        if act == "webclass_sync":
            if "webclass" not in active:
                return {"ok": False, "message": "WebClass 插件未启用"}
            if not self.paths.webclass_bin.is_file():
                return {"ok": False, "message": "未找到 WebClass 巡检脚本"}
            code, out, err = await self._run_exec(
                [str(self.paths.webclass_bin), "sync"],
                timeout=180.0,
            )
            if code != 0:
                return {"ok": False, "message": f"WebClass 巡检失败 (exit {code}): {(err or out)[-300:]}"}
            return {"ok": True, "message": (out or "WebClass 巡检已完成").strip()[-400:]}

        return {"ok": False, "message": f"不支持的操作: {act}"}

    def _load_merged_quota_config_sync(self) -> dict[str, Any]:
        merged: dict[str, Any] = {}
        for cfg_path in (self.paths.quota_astr_config, self.paths.quota_local_config):
            if cfg_path.is_file():
                try:
                    data = json.loads(cfg_path.read_text(encoding="utf-8-sig"))
                    if isinstance(data, dict):
                        merged.update(data)
                except Exception:
                    pass
        return merged

    def get_settings_sync(self, *, allowed_plugins: set[str] | None = None) -> dict[str, Any]:
        active = self._effective_plugins(allowed_plugins)
        # 1. Quota plugin settings (masked keys + thresholds)
        if "quota" in active:
            q_cfg = self._load_merged_quota_config_sync()
            raw_thresholds = q_cfg.get("alert_thresholds") if isinstance(q_cfg.get("alert_thresholds"), dict) else {}
            quota_services: list[dict[str, Any]] = []
            for svc, label, field_name, thresh_key, unit, default_thresh in _QUOTA_SERVICES:
                keys = _normalize_key_list(q_cfg.get(field_name))
                try:
                    thresh_val = float(raw_thresholds.get(thresh_key, default_thresh))
                except (TypeError, ValueError):
                    thresh_val = default_thresh
                quota_services.append(
                    {
                        "service": svc,
                        "label": label,
                        "field": field_name,
                        "threshold_key": thresh_key,
                        "unit": unit,
                        "threshold": thresh_val,
                        "keys": [{"id": _key_fingerprint(k), "masked": _mask_secret(k)} for k in keys],
                    }
                )
            quota_section = {
                "available": self.paths.quota_bin.is_file() or self.paths.quota_local_config.is_file() or self.paths.quota_astr_config.is_file(),
                "config_path": str(self.paths.quota_local_config),
                "services": quota_services,
            }
        else:
            quota_section = {"available": False, "config_path": "", "services": []}

        # 2. WebClass plugin settings
        wc_section: dict[str, Any] = {"available": False, "config_path": str(self.paths.webclass_config) if "webclass" in active else ""}
        if "webclass" in active and self.paths.webclass_config.is_file():
            try:
                wc = json.loads(self.paths.webclass_config.read_text(encoding="utf-8-sig"))
                if isinstance(wc, dict):
                    auth = wc.get("auth") if isinstance(wc.get("auth"), dict) else {}
                    rc = wc.get("rclone") if isinstance(wc.get("rclone"), dict) else {}
                    wc_section = {
                        "available": True,
                        "config_path": str(self.paths.webclass_config),
                        "username": str(auth.get("username") or ""),
                        "has_password": bool(str(auth.get("password") or "").strip()),
                        "webclass_entry": str(wc.get("webclass_entry") or ""),
                        "daily_time": str(wc.get("daily_time") or "19:00"),
                        "timezone": str(wc.get("timezone") or "Asia/Tokyo"),
                        "enable_schedule_after_acceptance": bool(wc.get("enable_schedule_after_acceptance", False)),
                        "rclone_remote": str(rc.get("remote") or ""),
                        "rclone_root_folder_id": str(rc.get("root_folder_id") or ""),
                        "shared_state_id": str(wc.get("shared_state_id") or ""),
                        "shared_report_id": str(wc.get("shared_report_id") or ""),
                    }
            except Exception as exc:
                wc_section["error"] = f"读取配置失败: {exc}"

        # 3. Dual-Mail plugin settings
        mail_section: dict[str, Any] = {"available": False, "config_path": str(self.paths.mail_config) if "mail" in active else ""}
        if "mail" in active and self.paths.mail_config.is_file():
            try:
                mc = json.loads(self.paths.mail_config.read_text(encoding="utf-8-sig"))
                if isinstance(mc, dict):
                    tokens_dir = self.paths.mail_runtime_dir / "tokens"
                    raw_accounts = mc.get("accounts") if isinstance(mc.get("accounts"), dict) else {}
                    accounts_out: list[dict[str, Any]] = []
                    for acc_name, acc_val in raw_accounts.items():
                        acc_dict = acc_val if isinstance(acc_val, dict) else {}
                        accounts_out.append(
                            {
                                "name": str(acc_name),
                                "email": str(acc_dict.get("email") or ""),
                                "enabled": bool(acc_dict.get("enabled", True)),
                                "token_ready": (tokens_dir / f"{acc_name}-token.json").is_file(),
                            }
                        )
                    delivery = mc.get("delivery") if isinstance(mc.get("delivery"), dict) else {}
                    backup = mc.get("backup") if isinstance(mc.get("backup"), dict) else {}
                    mail_section = {
                        "available": True,
                        "config_path": str(self.paths.mail_config),
                        "daily_time": str(mc.get("daily_time") or "09:00"),
                        "timezone": str(mc.get("timezone") or "Asia/Tokyo"),
                        "dry_run": bool(mc.get("dry_run", False)),
                        "trash_enabled": bool(mc.get("trash_enabled", True)),
                        "initial_lookback_days": int(mc.get("initial_lookback_days") or 7),
                        "incremental_overlap_hours": int(mc.get("incremental_overlap_hours") or 48),
                        "priority_hours": int(mc.get("priority_hours") or 72),
                        "delivery_enabled": bool(delivery.get("enabled", False)),
                        "backup_enabled": bool(backup.get("enabled", False)),
                        "backup_remote": str(backup.get("existing_remote") or ""),
                        "accounts": accounts_out,
                    }
            except Exception as exc:
                mail_section["error"] = f"读取配置失败: {exc}"

        return {
            "available": any((quota_section["available"], wc_section["available"], mail_section["available"])),
            "enabled_plugins": sorted(active),
            "quota": quota_section,
            "webclass": wc_section,
            "mail": mail_section,
        }

    def update_settings_sync(
        self,
        plugin: str,
        data: dict[str, Any],
        *,
        allowed_plugins: set[str] | None = None,
    ) -> dict[str, Any]:
        kind = (plugin or "").strip().lower()
        active = self._effective_plugins(allowed_plugins)
        if kind in ALL_ASSISTANT_PLUGINS and kind not in active:
            return {"ok": False, "message": f"插件 {kind} 未启用"}
        payload = data if isinstance(data, dict) else {}

        if kind == "quota":
            merged = self._load_merged_quota_config_sync()
            add_keys = payload.get("add_keys") if isinstance(payload.get("add_keys"), dict) else {}
            remove_ids = payload.get("remove_key_ids") if isinstance(payload.get("remove_key_ids"), dict) else {}
            thresholds_in = payload.get("thresholds") if isinstance(payload.get("thresholds"), dict) else {}

            thresholds = dict(merged.get("alert_thresholds") or {}) if isinstance(merged.get("alert_thresholds"), dict) else {}
            for svc, _label, field_name, thresh_key, _unit, default_thresh in _QUOTA_SERVICES:
                cur_keys = _normalize_key_list(merged.get(field_name))
                rm_set = {str(x).strip() for x in (remove_ids.get(svc) or []) if str(x).strip()}
                if rm_set:
                    cur_keys = [k for k in cur_keys if _key_fingerprint(k) not in rm_set]
                for new_k in _normalize_key_list(add_keys.get(svc)):
                    if new_k not in cur_keys:
                        cur_keys.append(new_k)
                merged[field_name] = cur_keys

                if thresh_key in thresholds_in:
                    try:
                        thresholds[thresh_key] = float(thresholds_in[thresh_key])
                    except (TypeError, ValueError):
                        pass
                elif svc in thresholds_in:
                    try:
                        thresholds[thresh_key] = float(thresholds_in[svc])
                    except (TypeError, ValueError):
                        pass
                elif thresh_key not in thresholds:
                    thresholds[thresh_key] = default_thresh

            merged["alert_thresholds"] = thresholds
            _atomic_write_json(self.paths.quota_local_config, merged)
            self._quota_cache = None
            return {"ok": True, "message": "API 额度配置已保存", "settings": self.get_settings_sync(allowed_plugins=active)}

        if kind == "webclass":
            if not self.paths.webclass_config.is_file():
                return {"ok": False, "message": "未找到 WebClass 配置文件"}
            wc = json.loads(self.paths.webclass_config.read_text(encoding="utf-8-sig"))
            if not isinstance(wc, dict):
                wc = {}
            auth = dict(wc.get("auth") or {}) if isinstance(wc.get("auth"), dict) else {}
            if "username" in payload:
                auth["username"] = str(payload.get("username") or "").strip()
            new_pw = str(payload.get("password") or "")
            if new_pw.strip():
                auth["password"] = new_pw.strip()
            wc["auth"] = auth

            for key in ("webclass_entry", "daily_time", "timezone", "shared_state_id", "shared_report_id"):
                if key in payload:
                    wc[key] = str(payload.get(key) or "").strip()
            if "enable_schedule_after_acceptance" in payload:
                wc["enable_schedule_after_acceptance"] = bool(payload["enable_schedule_after_acceptance"])

            rc = dict(wc.get("rclone") or {}) if isinstance(wc.get("rclone"), dict) else {}
            if "rclone_remote" in payload:
                rc["remote"] = str(payload.get("rclone_remote") or "").strip()
            if "rclone_root_folder_id" in payload:
                rc["root_folder_id"] = str(payload.get("rclone_root_folder_id") or "").strip()
            wc["rclone"] = rc

            _atomic_write_json(self.paths.webclass_config, wc)
            return {"ok": True, "message": "WebClass 配置已保存", "settings": self.get_settings_sync(allowed_plugins=active)}

        if kind == "mail":
            if not self.paths.mail_config.is_file():
                return {"ok": False, "message": "未找到多邮箱配置文件"}
            mc = json.loads(self.paths.mail_config.read_text(encoding="utf-8-sig"))
            if not isinstance(mc, dict):
                mc = {}
            for key in ("daily_time", "timezone"):
                if key in payload:
                    mc[key] = str(payload.get(key) or "").strip()
            for bkey in ("dry_run", "trash_enabled"):
                if bkey in payload:
                    mc[bkey] = bool(payload[bkey])
            # Always keep permanent deletion disabled for safety
            mc["permanent_delete_allowed"] = False
            for ikey, lo, hi in (
                ("initial_lookback_days", 1, 90),
                ("incremental_overlap_hours", 1, 168),
                ("priority_hours", 6, 336),
            ):
                if ikey in payload:
                    try:
                        mc[ikey] = max(lo, min(hi, int(payload[ikey])))
                    except (TypeError, ValueError):
                        pass
            if "delivery_enabled" in payload:
                delivery = dict(mc.get("delivery") or {}) if isinstance(mc.get("delivery"), dict) else {}
                delivery["enabled"] = bool(payload["delivery_enabled"])
                mc["delivery"] = delivery
            if "backup_enabled" in payload or "backup_remote" in payload:
                backup = dict(mc.get("backup") or {}) if isinstance(mc.get("backup"), dict) else {}
                if "backup_enabled" in payload:
                    backup["enabled"] = bool(payload["backup_enabled"])
                if "backup_remote" in payload:
                    backup["existing_remote"] = str(payload.get("backup_remote") or "").strip()
                mc["backup"] = backup
            if isinstance(payload.get("accounts"), list):
                accounts_map = dict(mc.get("accounts") or {}) if isinstance(mc.get("accounts"), dict) else {}
                for item in payload["accounts"]:
                    if not isinstance(item, dict):
                        continue
                    acc_name = str(item.get("name") or "").strip()
                    if not acc_name or acc_name not in accounts_map:
                        continue
                    cur = dict(accounts_map[acc_name]) if isinstance(accounts_map[acc_name], dict) else {}
                    if "email" in item:
                        cur["email"] = str(item.get("email") or "").strip()
                    if "enabled" in item:
                        cur["enabled"] = bool(item["enabled"])
                    accounts_map[acc_name] = cur
                mc["accounts"] = accounts_map

            _atomic_write_json(self.paths.mail_config, mc)
            return {"ok": True, "message": "多邮箱配置已保存", "settings": self.get_settings_sync(allowed_plugins=active)}

        return {"ok": False, "message": f"不支持的插件类型: {kind}"}

    async def get_settings(self, *, allowed_plugins: set[str] | None = None) -> dict[str, Any]:
        return await asyncio.to_thread(self.get_settings_sync, allowed_plugins=allowed_plugins)

    async def update_settings(
        self,
        plugin: str,
        data: dict[str, Any],
        *,
        allowed_plugins: set[str] | None = None,
    ) -> dict[str, Any]:
        return await asyncio.to_thread(
            self.update_settings_sync,
            plugin,
            data,
            allowed_plugins=allowed_plugins,
        )
