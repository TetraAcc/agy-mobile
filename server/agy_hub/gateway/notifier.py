"""Gateway-side Discord Webhook & ntfy notification monitor for long-running / blocked Antigravity sessions."""

from __future__ import annotations

import asyncio
import base64
import inspect
import logging
import time
from dataclasses import dataclass
from typing import Any, Awaitable, Callable

import httpx

from agy_hub.common.security import sign_internal_request
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.registry import NodeRegistryManager

logger = logging.getLogger(__name__)

WebhookSender = Callable[[str, dict[str, Any]], Awaitable[tuple[bool, str]]]
NtfySender = Callable[[str, str, dict[str, str]], Awaitable[tuple[bool, str]]]
CommandSender = Callable[[str, str, str, str], Awaitable[tuple[bool, str]]]

_COLOR_SUCCESS = 0x10B981
_COLOR_WARN = 0xF59E0B
_COLOR_ERROR = 0xEF4444
_COLOR_INFO = 0x3B82F6


def _format_duration_label(seconds: float) -> str:
    total = max(0, int(seconds))
    if total < 60:
        return f"{total}s"
    mins, secs = divmod(total, 60)
    if mins < 60:
        return f"{mins}m {secs}s" if secs else f"{mins}m"
    hours, mins = divmod(mins, 60)
    return f"{hours}h {mins}m" if mins else f"{hours}h"


def _truncate_text(raw: str, max_len: int = 220) -> str:
    cleaned = " ".join((raw or "").strip().split())
    if len(cleaned) <= max_len:
        return cleaned
    return cleaned[: max_len - 1] + "…"


def _encode_rfc2047_header(value: str) -> str:
    """Encode non-ASCII HTTP header values as single-line RFC 2047 UTF-8 Base64."""
    cleaned = " ".join((value or "").splitlines()).strip()
    if not cleaned:
        return ""
    if cleaned.isascii():
        return cleaned
    encoded = base64.b64encode(cleaned.encode("utf-8")).decode("ascii")
    return f"=?UTF-8?B?{encoded}?="


@dataclass
class _TrackedSessionState:
    running: bool = False
    started_at: float = 0.0
    title: str = ""
    project_name: str = ""
    ask_step_index: int | None = None
    ask_first_seen_at: float | None = None
    notified_ask_step: int | None = None
    approval_id: str | None = None
    approval_first_seen_at: float | None = None
    notified_approval_id: str | None = None


class DiscordNotificationMonitor:
    """Monitors online Node Agents and sends Discord Embed notifications when tasks finish, fail, or block."""

    def __init__(
        self,
        config: GatewayConfig,
        registry: NodeRegistryManager,
        http_client: httpx.AsyncClient,
        *,
        webhook_sender: WebhookSender | None = None,
        ntfy_sender: NtfySender | None = None,
        command_sender: CommandSender | None = None,
        time_fn: Callable[[], float] | None = None,
    ) -> None:
        self.config = config
        self.registry = registry
        self.http_client = http_client
        self._webhook_sender = webhook_sender
        self._ntfy_sender = ntfy_sender
        self._command_sender = command_sender
        self._time_fn = time_fn or time.monotonic
        self._active_subs: dict[tuple[str, str], int] = {}
        self._tracked: dict[tuple[str, str], _TrackedSessionState] = {}
        self._primed_nodes: set[str] = set()
        self._task: asyncio.Task[None] | None = None

    @property
    def discord_enabled(self) -> bool:
        return bool(self.config.discord_webhook_enabled and self.config.discord_webhook_url.strip())

    @property
    def ntfy_enabled(self) -> bool:
        return bool(self.config.ntfy_enabled and self.config.ntfy_url.strip())

    @property
    def command_enabled(self) -> bool:
        return bool(
            self.config.notify_command.strip()
            and (self.config.notify_channels or any(self.config.notify_node_routes.values()))
        )

    @property
    def is_enabled(self) -> bool:
        return self.discord_enabled or self.ntfy_enabled or self.command_enabled

    def _is_ntfy_node_allowed(self, node_id: str) -> bool:
        if not self.ntfy_enabled:
            return False
        allowed = self.config.ntfy_nodes
        return not allowed or node_id in allowed

    def _resolve_command_targets(self, node_id: str) -> list[tuple[str, str]]:
        if not self.config.notify_command.strip():
            return []
        if node_id in self.config.notify_node_routes:
            return [(t.channel, t.to) for t in self.config.notify_node_routes[node_id]]
        allowed = self.config.notify_command_nodes
        if allowed and node_id not in allowed:
            return []
        return [(ch, "") for ch in self.config.notify_channels]

    def _is_command_node_allowed(self, node_id: str) -> bool:
        return bool(self._resolve_command_targets(node_id))

    def on_ws_subscription_change(self, node_id: str, session_id: str, is_subscribed: bool) -> None:
        key = (node_id, session_id)
        current = self._active_subs.get(key, 0)
        if is_subscribed:
            self._active_subs[key] = current + 1
        elif current <= 1:
            self._active_subs.pop(key, None)
        else:
            self._active_subs[key] = current - 1

    def has_active_subscriber(self, node_id: str, session_id: str) -> bool:
        return self._active_subs.get((node_id, session_id), 0) > 0

    def _signed_get_headers(self, upstream_path: str) -> dict[str, str]:
        return sign_internal_request(
            secret=self.config.internal_secret,
            method="GET",
            path=upstream_path,
            user="gateway_notifier",
            permissions='{"can_delete":false,"can_write":false}',
        )

    async def _node_get_json(self, node_cfg: NodeConfig, upstream_path: str, params: dict[str, Any] | None = None) -> dict[str, Any] | None:
        try:
            resp = await self.http_client.get(
                f"{node_cfg.base_url}{upstream_path}",
                params=params,
                headers=self._signed_get_headers(upstream_path),
                timeout=max(3.0, node_cfg.health_timeout_seconds + 2.0),
            )
            if resp.status_code == 200:
                data = resp.json()
                return data if isinstance(data, dict) else None
        except Exception as exc:
            logger.debug("Notifier GET %s%s failed: %s", node_cfg.base_url, upstream_path, exc)
        return None

    @staticmethod
    def mask_webhook_url(raw: str) -> str:
        """Mask a webhook/topic URL for safe display without exposing secret tokens."""
        cleaned = (raw or "").strip()
        if not cleaned:
            return ""
        if "/api/webhooks/" in cleaned:
            prefix, tail = cleaned.split("/api/webhooks/", 1)
            parts = tail.split("/", 1)
            wid = parts[0]
            masked_id = f"{wid[:6]}…" if len(wid) > 6 else wid
            return f"{prefix}/api/webhooks/{masked_id}/***"
        if "://" in cleaned:
            scheme, rest = cleaned.split("://", 1)
            host = rest.split("/", 1)[0]
            return f"{scheme}://{host}/***"
        return "***"

    async def _post_webhook(self, payload: dict[str, Any]) -> tuple[bool, str]:
        url = self.config.discord_webhook_url.strip()
        if not url:
            return False, "未配置 discord_webhook_url"
        if "://discordapp.com/api/webhooks/" in url:
            url = url.replace("://discordapp.com/api/webhooks/", "://discord.com/api/webhooks/", 1)
        if self._webhook_sender is not None:
            return await self._webhook_sender(url, payload)
        headers = {
            "User-Agent": "AGYRemoteHub/2.5 (+https://github.com/TetraAcc/agy-mobile)",
            "Accept": "application/json",
        }
        try:
            resp = await self.http_client.post(url, json=payload, headers=headers, timeout=12.0)
            if 200 <= resp.status_code < 300:
                return True, "通知已发送到 Discord"
            detail = (resp.text or "").strip()[:180]
            return False, f"Discord 返回 HTTP {resp.status_code}: {detail}"
        except Exception as exc:
            return False, f"请求 Discord Webhook 失败: {exc}"

    async def _post_ntfy(
        self,
        *,
        title: str,
        message: str,
        priority: int = 3,
        tags: list[str] | None = None,
        click_url: str | None = None,
    ) -> tuple[bool, str]:
        url = self.config.ntfy_url.strip()
        if not url:
            return False, "未配置 ntfy_url"

        headers: dict[str, str] = {
            "Content-Type": "text/plain; charset=utf-8",
            "Priority": str(priority),
        }
        encoded_title = _encode_rfc2047_header(_truncate_text(title, 200))
        if encoded_title:
            headers["Title"] = encoded_title
        cleaned_tags = [t.strip() for t in (tags or []) if t and t.strip()]
        if cleaned_tags:
            headers["Tags"] = ",".join(cleaned_tags)

        target_click = (click_url if click_url is not None else self.config.public_base_url).strip().rstrip("/")
        if target_click:
            headers["Click"] = target_click

        token = self.config.ntfy_token.strip()
        if token:
            headers["Authorization"] = f"Bearer {token}"

        body_text = message.strip() or "请在客户端查看详情。"
        if self._ntfy_sender is not None:
            return await self._ntfy_sender(url, body_text, headers)
        try:
            resp = await self.http_client.post(
                url,
                content=body_text.encode("utf-8"),
                headers=headers,
                timeout=10.0,
            )
            if 200 <= resp.status_code < 300:
                return True, "通知已发送到 ntfy"
            detail = (resp.text or "").strip()[:180]
            return False, f"ntfy 返回 HTTP {resp.status_code}: {detail}"
        except Exception as exc:
            return False, f"请求 ntfy 失败: {exc}"

    def _build_ntfy_message(
        self,
        *,
        summary_hint: str,
        node_cfg: NodeConfig,
        session_title: str,
        project_name: str = "",
        duration_label: str = "",
    ) -> str:
        lines = [f"会话: {_truncate_text(session_title or '未命名会话', 80)}"]
        meta_parts = [f"节点: {node_cfg.name}"]
        if project_name:
            meta_parts.append(f"项目: {_truncate_text(project_name, 40)}")
        if duration_label:
            meta_parts.append(f"耗时: {duration_label}")
        lines.append(" · ".join(meta_parts))
        if summary_hint:
            lines.append(summary_hint)
        return "\n".join(lines)

    async def _dispatch_notification(
        self,
        *,
        node_id: str,
        node_cfg: NodeConfig,
        title: str,
        description: str,
        ntfy_hint: str,
        color: int,
        ntfy_priority: int,
        ntfy_tags: list[str],
        event_label: str,
        session_title: str,
        project_name: str = "",
        duration_label: str = "",
    ) -> None:
        if self.discord_enabled:
            payload = self._build_embed_payload(
                title=title,
                description=description,
                color=color,
                node_cfg=node_cfg,
                session_title=session_title,
                project_name=project_name,
                duration_label=duration_label,
            )
            ok, err_msg = await self._post_webhook(payload)
            if not ok:
                logger.warning("Discord %s notification failed: %s", event_label, err_msg)

        if self._is_ntfy_node_allowed(node_id):
            ntfy_body = self._build_ntfy_message(
                summary_hint=ntfy_hint,
                node_cfg=node_cfg,
                session_title=session_title,
                project_name=project_name,
                duration_label=duration_label,
            )
            ok, err_msg = await self._post_ntfy(
                title=title,
                message=ntfy_body,
                priority=ntfy_priority,
                tags=ntfy_tags,
            )
            if not ok:
                logger.warning("ntfy %s notification failed: %s", event_label, err_msg)

        ext_targets = self._resolve_command_targets(node_id)
        if ext_targets:
            for ch, target_to in ext_targets:
                hint = ntfy_hint if ch == "qq" else (_truncate_text(description, 260) or ntfy_hint)
                ext_body = self._build_ntfy_message(
                    summary_hint=hint,
                    node_cfg=node_cfg,
                    session_title=session_title,
                    project_name=project_name,
                    duration_label=duration_label,
                )
                ok, err_msg = await self._post_external_channel(
                    channel=ch,
                    title=title,
                    message=ext_body,
                    to=target_to,
                )
                if not ok:
                    logger.warning("External notify (%s) %s failed: %s", ch, event_label, err_msg)

    async def _post_external_channel(
        self,
        *,
        channel: str,
        title: str,
        message: str,
        to: str = "",
    ) -> tuple[bool, str]:
        cmd = self.config.notify_command.strip()
        if not cmd:
            return False, "未配置 notify_command"
        if self._command_sender is not None:
            sig = inspect.signature(self._command_sender)
            if len(sig.parameters) >= 5:
                return await self._command_sender(cmd, channel, title, message, to)
            return await self._command_sender(cmd, channel, title, message)
        argv = [
            cmd,
            "--channel",
            channel,
            "--title",
            _truncate_text(title, 120),
            "--stdin",
        ]
        cleaned_to = (to or "").strip()
        if cleaned_to:
            argv.extend(["--to", cleaned_to])
        proc: asyncio.subprocess.Process | None = None
        try:
            proc = await asyncio.create_subprocess_exec(
                *argv,
                stdin=asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
            )
            stdout, stderr = await asyncio.wait_for(
                proc.communicate(input=(message or "").encode("utf-8")),
                timeout=15.0,
            )
            if proc.returncode == 0:
                return True, f"已发送到 {channel}"
            err = (stderr or stdout or b"").decode("utf-8", errors="replace").strip()[:180]
            return False, f"{channel} 推送失败 (exit {proc.returncode}): {err}"
        except asyncio.TimeoutError:
            if proc is not None and proc.returncode is None:
                try:
                    proc.kill()
                except ProcessLookupError:
                    pass
                try:
                    await asyncio.wait_for(proc.wait(), timeout=3.0)
                except Exception:
                    pass
            return False, f"{channel} 推送超时 (>15s)"
        except Exception as exc:
            return False, f"{channel} 推送异常: {exc}"

    def _build_embed_payload(
        self,
        *,
        title: str,
        description: str,
        color: int,
        node_cfg: NodeConfig,
        session_title: str,
        project_name: str = "",
        duration_label: str = "",
    ) -> dict[str, Any]:
        fields: list[dict[str, Any]] = [
            {"name": "节点", "value": node_cfg.name, "inline": True},
        ]
        if project_name:
            fields.append({"name": "项目", "value": _truncate_text(project_name, 80), "inline": True})
        if duration_label:
            fields.append({"name": "耗时", "value": duration_label, "inline": True})
        fields.append({"name": "会话", "value": _truncate_text(session_title or "未命名会话", 100), "inline": False})

        embed: dict[str, Any] = {
            "title": _truncate_text(title, 250),
            "description": _truncate_text(description, 1500) if description else "请在手机端查看详情。",
            "color": color,
            "fields": fields,
            "footer": {"text": "AGY Remote Hub"},
        }
        pub_url = self.config.public_base_url.strip().rstrip("/")
        if pub_url:
            embed["url"] = pub_url
        return {"username": "AGY Remote Hub", "embeds": [embed]}

    @staticmethod
    def _extract_ask_question_preview(messages: list[dict[str, Any]]) -> tuple[int, str] | None:
        for msg in reversed(messages):
            if not isinstance(msg, dict):
                continue
            tool_calls = msg.get("tool_calls") or []
            if not isinstance(tool_calls, list):
                continue
            for tc in tool_calls:
                if not isinstance(tc, dict) or tc.get("name") != "ask_question":
                    continue
                step_idx = int(msg.get("step_index") or 0)
                args = tc.get("args") if isinstance(tc.get("args"), dict) else {}
                raw_qs = args.get("questions") if isinstance(args, dict) else None
                preview = "存在待确认交互选项，请打开客户端选择。"
                if isinstance(raw_qs, list) and raw_qs:
                    first = raw_qs[0]
                    if isinstance(first, dict) and first.get("question"):
                        preview = str(first["question"])
                return step_idx, preview
            # Stop at latest non-user response so stale ask_question calls don't re-trigger
            if msg.get("msg_type") != "USER_INPUT" and (msg.get("content") or tool_calls):
                break
        return None

    @staticmethod
    def _extract_pending_approval_preview(approvals: Any) -> tuple[str, str] | None:
        if not isinstance(approvals, list) or not approvals:
            return None
        first = approvals[0]
        if not isinstance(first, dict):
            return None
        approval_id = str(first.get("approval_id") or "").strip()
        if not approval_id:
            return None
        title = str(first.get("title") or "工具操作审批").strip()
        action = str(first.get("action_label") or "").strip()
        target = str(first.get("target") or "").strip()
        lines = [f"**{title}**" + (f" · {action}" if action else "")]
        if target:
            lines.append(f"`{_truncate_text(target, 220)}`")
        if len(approvals) > 1:
            lines.append(f"另有 {len(approvals) - 1} 项等待审批。")
        return approval_id, "\n".join(lines)

    @staticmethod
    def _extract_latest_reply(messages: list[dict[str, Any]]) -> tuple[str, str]:
        for msg in reversed(messages):
            if not isinstance(msg, dict):
                continue
            if msg.get("msg_type") == "USER_INPUT":
                continue
            status_val = str(msg.get("status") or "").upper()
            content = str(msg.get("content") or "").strip()
            if content or status_val == "ERROR":
                return status_val, content
        return "", ""

    async def send_test_notification(self, channel: str | None = None) -> tuple[bool, str]:
        if not self.is_enabled:
            return False, "网关未配置任何通知渠道（discord_webhook_url / ntfy_url / notify_command）"
        target = (channel or "").strip().lower()
        online_names = [
            cfg.name for nid, cfg in list(self.config.nodes.items()) if self.registry.is_node_online(nid)
        ]
        node_summary = "、".join(online_names) if online_names else "暂无在线节点"
        results: list[tuple[bool, str]] = []

        if self.discord_enabled and target in {"", "discord_webhook"}:
            payload = {
                "username": "AGY Remote Hub",
                "embeds": [
                    {
                        "title": "[测试通知] AGY Remote Discord Webhook 已连通",
                        "description": "当任务耗时达到阈值完成、异常中断，或 `ask_question` 等待超 10 秒未响应时，会自动向本频道发送卡片提醒。",
                        "color": _COLOR_INFO,
                        "fields": [
                            {"name": "在线节点", "value": node_summary, "inline": True},
                            {
                                "name": "完成提醒阈值",
                                "value": f">= {int(self.config.notify_min_run_seconds)}s",
                                "inline": True,
                            },
                            {
                                "name": "选项等待提醒",
                                "value": f">= {int(self.config.notify_ask_question_delay_seconds)}s",
                                "inline": True,
                            },
                        ],
                        "footer": {"text": "AGY Remote Hub"},
                    }
                ],
            }
            results.append(await self._post_webhook(payload))

        if self.ntfy_enabled and target in {"", "ntfy"}:
            scope = "、".join(self.config.ntfy_nodes) if self.config.ntfy_nodes else "全部在线节点"
            ntfy_body = (
                "当后台任务完成（达到耗时阈值）、等待工具审批、需要确认选项或异常中断时，将通过 ntfy 推送提醒。\n\n"
                f"在线节点: {node_summary} | 推送节点范围: {scope} | "
                f"完成阈值: >= {int(self.config.notify_min_run_seconds)}s"
            )
            results.append(
                await self._post_ntfy(
                    title="[测试通知] AGY Remote ntfy 推送已连通",
                    message=ntfy_body,
                    priority=3,
                    tags=["white_check_mark"],
                )
            )

        if self.command_enabled:
            ext_targets = (
                [target] if target in self.config.notify_channels else ([] if target else list(self.config.notify_channels))
            )
            for ch in ext_targets:
                results.append(
                    await self._post_external_channel(
                        channel=ch,
                        title=f"[测试通知] AGY Remote {ch} 通道已连通",
                        message=f"在线节点: {node_summary} | 完成阈值: >= {int(self.config.notify_min_run_seconds)}s",
                    )
                )

        if not results:
            return False, f"未启用目标通知通道: {target or 'unknown'}"
        all_ok = all(ok for ok, _ in results)
        summary = "；".join(msg for _, msg in results)
        return all_ok, summary

    async def poll_once(self) -> None:
        if not self.is_enabled:
            return
        now = float(self._time_fn())

        for node_id, node_cfg in list(self.config.nodes.items()):
            if not self.registry.is_node_online(node_id):
                continue
            if not self.discord_enabled and not self._is_ntfy_node_allowed(node_id) and not self._is_command_node_allowed(node_id):
                continue
            tree = await self._node_get_json(node_cfg, "/agent/sessions")
            if not tree:
                continue

            is_primed = node_id in self._primed_nodes
            running_ids: set[str] = {
                str(sid) for sid in (tree.get("running_session_ids") or []) if sid
            }
            meta_map: dict[str, tuple[str, str]] = {}

            projects = tree.get("projects") or {}
            if isinstance(projects, dict):
                for proj_name, items in projects.items():
                    if not isinstance(items, list):
                        continue
                    for item in items:
                        if not isinstance(item, dict) or not item.get("id"):
                            continue
                        sid = str(item["id"])
                        meta_map[sid] = (str(item.get("title") or sid), str(proj_name))
                        if item.get("is_running"):
                            running_ids.add(sid)

            for item in tree.get("general_sessions") or []:
                if not isinstance(item, dict) or not item.get("id"):
                    continue
                sid = str(item["id"])
                meta_map[sid] = (str(item.get("title") or sid), "")
                if item.get("is_running"):
                    running_ids.add(sid)

            # Handle newly running or continuing running sessions
            for sid in running_ids:
                key = (node_id, sid)
                tracked = self._tracked.get(key)
                title, proj_name = meta_map.get(sid, (sid, ""))
                if tracked is None:
                    tracked = _TrackedSessionState()
                    self._tracked[key] = tracked
                tracked.title = title or tracked.title
                tracked.project_name = proj_name or tracked.project_name
                if not tracked.running:
                    tracked.running = True
                    tracked.started_at = now
                    tracked.ask_step_index = None
                    tracked.ask_first_seen_at = None
                    tracked.approval_id = None
                    tracked.approval_first_seen_at = None

                msg_data = await self._node_get_json(
                    node_cfg,
                    f"/agent/sessions/{sid}/messages",
                    params={"limit": 3},
                )
                messages = msg_data.get("messages") if isinstance(msg_data, dict) else None
                if isinstance(messages, list):
                    ask_info = self._extract_ask_question_preview(messages)
                    if ask_info is not None:
                        ask_step, preview = ask_info
                        if ask_step != tracked.notified_ask_step:
                            if tracked.ask_step_index != ask_step or tracked.ask_first_seen_at is None:
                                tracked.ask_step_index = ask_step
                                tracked.ask_first_seen_at = now
                            elif (now - tracked.ask_first_seen_at) >= self.config.notify_ask_question_delay_seconds:
                                tracked.notified_ask_step = ask_step
                                await self._dispatch_notification(
                                    node_id=node_id,
                                    node_cfg=node_cfg,
                                    title=f"[{node_cfg.name}] 需要你确认选项",
                                    description=preview,
                                    ntfy_hint="存在待确认交互选项，请打开客户端选择。",
                                    color=_COLOR_WARN,
                                    ntfy_priority=4,
                                    ntfy_tags=["question"],
                                    event_label="ask_question",
                                    session_title=tracked.title,
                                    project_name=tracked.project_name,
                                )
                    else:
                        tracked.ask_step_index = None
                        tracked.ask_first_seen_at = None

                approval_info = (
                    self._extract_pending_approval_preview(msg_data.get("pending_approvals"))
                    if isinstance(msg_data, dict)
                    else None
                )
                if approval_info is not None:
                    approval_id, preview = approval_info
                    if approval_id != tracked.notified_approval_id:
                        if tracked.approval_id != approval_id or tracked.approval_first_seen_at is None:
                            tracked.approval_id = approval_id
                            tracked.approval_first_seen_at = now
                        elif (now - tracked.approval_first_seen_at) >= self.config.notify_ask_question_delay_seconds:
                            tracked.notified_approval_id = approval_id
                            await self._dispatch_notification(
                                node_id=node_id,
                                node_cfg=node_cfg,
                                title=f"[{node_cfg.name}] 等待工具审批",
                                description=preview,
                                ntfy_hint="存在待审批操作，请打开客户端确认。",
                                color=_COLOR_WARN,
                                ntfy_priority=4,
                                ntfy_tags=["warning"],
                                event_label="tool_approval",
                                session_title=tracked.title,
                                project_name=tracked.project_name,
                            )
                else:
                    tracked.approval_id = None
                    tracked.approval_first_seen_at = None

            # Handle sessions that just transitioned from running -> idle
            for (t_node_id, sid), tracked in list(self._tracked.items()):
                if t_node_id != node_id or not tracked.running or sid in running_ids:
                    continue
                tracked.running = False
                tracked.ask_step_index = None
                tracked.ask_first_seen_at = None
                tracked.approval_id = None
                tracked.approval_first_seen_at = None
                if not is_primed:
                    continue

                elapsed = max(0.0, now - tracked.started_at) if tracked.started_at > 0 else 0.0
                msg_data = await self._node_get_json(
                    node_cfg,
                    f"/agent/sessions/{sid}/messages",
                    params={"limit": 3},
                )
                messages = msg_data.get("messages") if isinstance(msg_data, dict) else None
                last_status, reply_summary = (
                    self._extract_latest_reply(messages) if isinstance(messages, list) else ("", "")
                )

                if self.has_active_subscriber(node_id, sid):
                    continue

                if last_status == "ERROR":
                    await self._dispatch_notification(
                        node_id=node_id,
                        node_cfg=node_cfg,
                        title=f"[{node_cfg.name}] 任务异常中断",
                        description=reply_summary or "执行过程中发生错误，请打开客户端排查。",
                        ntfy_hint="执行异常中断，请打开客户端排查。",
                        color=_COLOR_ERROR,
                        ntfy_priority=5,
                        ntfy_tags=["rotating_light"],
                        event_label="error",
                        session_title=tracked.title,
                        project_name=tracked.project_name,
                        duration_label=_format_duration_label(elapsed),
                    )
                elif elapsed >= self.config.notify_min_run_seconds:
                    await self._dispatch_notification(
                        node_id=node_id,
                        node_cfg=node_cfg,
                        title=f"[{node_cfg.name}] 任务已完成",
                        description=reply_summary or "后台任务已执行完毕。",
                        ntfy_hint="任务已执行完毕，请打开客户端查看。",
                        color=_COLOR_SUCCESS,
                        ntfy_priority=3,
                        ntfy_tags=["white_check_mark"],
                        event_label="completion",
                        session_title=tracked.title,
                        project_name=tracked.project_name,
                        duration_label=_format_duration_label(elapsed),
                    )

            # Prune stale non-running sessions that disappeared from meta_map to avoid unbounded growth.
            for t_key in [k for k in self._tracked if k[0] == node_id]:
                t_state = self._tracked.get(t_key)
                if t_state is not None and not t_state.running and t_key[1] not in meta_map and t_key[1] not in running_ids:
                    self._tracked.pop(t_key, None)

            if not is_primed:
                self._primed_nodes.add(node_id)

    def start(self) -> None:
        if self._task is None or self._task.done():
            self._task = asyncio.create_task(self._monitor_loop())

    async def stop(self) -> None:
        if self._task and not self._task.done():
            self._task.cancel()
            try:
                await self._task
            except asyncio.CancelledError:
                pass
        self._task = None

    async def _monitor_loop(self) -> None:
        while True:
            try:
                await self.poll_once()
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                logger.warning("Discord notification monitor error: %s", exc)
            await asyncio.sleep(self.config.notify_poll_interval_seconds)
