"""Gateway aggregation helpers for Android desktop widgets."""

from __future__ import annotations

import asyncio
import os
import re
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

import httpx

from agy_hub.common.schemas import (
    NodeStatus,
    UserPermissionGrant,
    UserProfile,
    WidgetCalendarEvent,
    WidgetCalendarSummary,
    WidgetPinnedSessionRef,
    WidgetQuotaItem,
    WidgetSessionItem,
    WidgetSummaryResponse,
)
from agy_hub.common.security import sign_internal_request
from agy_hub.gateway.config import GatewayConfig, NodeConfig
from agy_hub.gateway.registry import NodeRegistryManager

_ICS_DT_RE = re.compile(r"^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$")


def _resolve_ics_path() -> Path | None:
    raw = os.environ.get("AGY_WIDGET_ICS_PATH", "").strip()
    if not raw:
        return None
    return Path(raw).expanduser()


def _unfold_ics_lines(raw_text: str) -> list[str]:
    lines: list[str] = []
    for raw_line in raw_text.splitlines():
        line = raw_line.rstrip("\r\n")
        if (line.startswith(" ") or line.startswith("\t")) and lines:
            lines[-1] += line[1:]
        else:
            lines.append(line)
    return lines


def _unescape_ics_text(text: str) -> str:
    return (
        text.replace("\\n", " ")
        .replace("\\N", " ")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")
        .strip()
    )


def _parse_ics_datetime(raw: str, local_tz: Any) -> tuple[datetime | None, bool]:
    val = raw.strip()
    m = _ICS_DT_RE.match(val)
    if not m:
        return None, False
    year, month, day = int(m.group(1)), int(m.group(2)), int(m.group(3))
    if m.group(4) is None:
        try:
            return datetime(year, month, day, tzinfo=local_tz), True
        except ValueError:
            return None, True
    hour, minute, sec = int(m.group(4)), int(m.group(5)), int(m.group(6))
    try:
        if m.group(7) == "Z":
            from datetime import timezone

            dt_utc = datetime(year, month, day, hour, minute, sec, tzinfo=timezone.utc)
            return dt_utc.astimezone(local_tz), False
        return datetime(year, month, day, hour, minute, sec, tzinfo=local_tz), False
    except ValueError:
        return None, False


def _classify_event_color(title: str) -> str:
    low = title.lower()
    if any(k in low for k in ("ddl", "deadline", "截止", "提交", "发布", "release")):
        return "blue"
    if any(k in low for k in ("会议", "review", "sync", "meeting", "面试")):
        return "green"
    return "amber"


def load_calendar_summary(
    user: UserProfile,
    now: datetime | None = None,
) -> WidgetCalendarSummary:
    """Load optional iCalendar (.ics) events from AGY_WIDGET_ICS_PATH using host local timezone."""
    del user
    cur = now if now is not None else datetime.now().astimezone()
    local_tz = cur.tzinfo
    ics_path = _resolve_ics_path()
    if ics_path is None or not ics_path.exists():
        return WidgetCalendarSummary(
            year=cur.year,
            month=cur.month,
            today_day=cur.day,
            event_days=[],
            upcoming_events=[],
        )

    try:
        raw_text = ics_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return WidgetCalendarSummary(
            year=cur.year,
            month=cur.month,
            today_day=cur.day,
            event_days=[],
            upcoming_events=[],
        )

    today = cur.date()
    horizon_end = cur + timedelta(days=14)
    event_days: set[int] = set()
    candidates: list[tuple[datetime, WidgetCalendarEvent]] = []

    in_event = False
    cur_fields: dict[str, str] = {}

    def _flush_event() -> None:
        summary = _unescape_ics_text(cur_fields.get("SUMMARY", ""))
        dt_raw = cur_fields.get("DTSTART", "")
        if not summary or not dt_raw:
            return
        dt, is_all_day = _parse_ics_datetime(dt_raw, local_tz)
        if dt is None:
            return
        if dt.year == cur.year and dt.month == cur.month:
            event_days.add(dt.day)

        end_of_event = dt.replace(hour=23, minute=59, second=59) if is_all_day else (dt + timedelta(minutes=30))
        if end_of_event < cur or dt > horizon_end:
            return

        delta_days = (dt.date() - today).days
        day_tag = "今天" if delta_days == 0 else ("明天" if delta_days == 1 else dt.strftime("%m/%d"))
        time_label = f"{day_tag} 全天" if is_all_day else f"{day_tag} {dt.strftime('%H:%M')}"
        loc = _unescape_ics_text(cur_fields.get("LOCATION", ""))
        candidates.append(
            (
                dt,
                WidgetCalendarEvent(
                    title=summary,
                    subtitle=loc,
                    time_label=time_label,
                    date_iso=dt.strftime("%Y-%m-%d"),
                    color=_classify_event_color(summary),
                ),
            )
        )

    for line in _unfold_ics_lines(raw_text):
        upper = line.upper()
        if upper == "BEGIN:VEVENT":
            in_event = True
            cur_fields = {}
            continue
        if upper == "END:VEVENT":
            if in_event:
                _flush_event()
            in_event = False
            cur_fields = {}
            continue
        if not in_event or ":" not in line:
            continue
        key_part, value = line.split(":", 1)
        key_name = key_part.split(";", 1)[0].strip().upper()
        cur_fields[key_name] = value

    candidates.sort(key=lambda pair: pair[0])
    return WidgetCalendarSummary(
        year=cur.year,
        month=cur.month,
        today_day=cur.day,
        event_days=sorted(event_days),
        upcoming_events=[item for _, item in candidates[:3]],
    )


async def _fetch_node_json(
    *,
    node_cfg: NodeConfig,
    upstream_path: str,
    user: UserProfile,
    perms: UserPermissionGrant,
    internal_secret: str,
    http_client: httpx.AsyncClient,
    timeout_seconds: float = 4.0,
) -> dict[str, Any] | None:
    headers = sign_internal_request(
        secret=internal_secret,
        method="GET",
        path=upstream_path,
        user=user.username,
        permissions=perms.to_header_value(),
    )
    url = f"{node_cfg.base_url.rstrip('/')}{upstream_path}"
    try:
        resp = await http_client.get(url, headers=headers, timeout=timeout_seconds)
        if resp.status_code != 200:
            return None
        data = resp.json()
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def _extract_top_quotas(quota_payload: dict[str, Any] | None) -> list[WidgetQuotaItem]:
    if not quota_payload:
        return []
    groups = quota_payload.get("groups")
    if not isinstance(groups, list):
        return []
    out: list[WidgetQuotaItem] = []
    for g in groups:
        if not isinstance(g, dict):
            continue
        label = str(g.get("display_name") or g.get("label") or "").strip()
        if not label:
            continue
        buckets = g.get("buckets")
        if not isinstance(buckets, list) or not buckets:
            continue
        min_rem: float | None = None
        reset_time = ""
        for b in buckets:
            if not isinstance(b, dict):
                continue
            rem = b.get("remaining_fraction")
            if isinstance(rem, (int, float)):
                val = float(rem)
                if min_rem is None or val < min_rem:
                    min_rem = val
                    reset_time = str(b.get("reset_time") or "")
        if min_rem is None:
            continue
        pct = max(0, min(100, int(round(min_rem * 100))))
        low = label.lower()
        short_label = (
            "Claude/GPT"
            if ("claude" in low or "gpt" in low or "3p" in low)
            else ("Gemini" if "gemini" in low else label[:12])
        )
        out.append(WidgetQuotaItem(label=short_label, remaining_pct=pct, reset_time=reset_time))
    return out[:2]


def _index_sessions_payload(payload: dict[str, Any] | None) -> dict[str, dict[str, Any]]:
    index: dict[str, dict[str, Any]] = {}
    if not payload:
        return index
    projects = payload.get("projects")
    if isinstance(projects, dict):
        for items in projects.values():
            if isinstance(items, list):
                for s in items:
                    if isinstance(s, dict) and s.get("id"):
                        index[str(s["id"])] = s
    general = payload.get("general_sessions")
    if isinstance(general, list):
        for s in general:
            if isinstance(s, dict) and s.get("id"):
                index[str(s["id"])] = s
    return index


async def build_widget_summary(
    *,
    user: UserProfile,
    config: GatewayConfig,
    registry: NodeRegistryManager,
    http_client: httpx.AsyncClient,
    pinned_refs: list[WidgetPinnedSessionRef] | None = None,
) -> WidgetSummaryResponse:
    all_statuses: list[NodeStatus] = registry.get_visible_nodes(user)
    online_nodes = [n for n in all_statuses if n.online and n.id in config.nodes]

    # Pick primary quota node: prefer "windows", else first online node.
    quota_node: NodeStatus | None = next((n for n in online_nodes if n.id == "windows"), None)
    if quota_node is None and online_nodes:
        quota_node = online_nodes[0]

    # Fetch quotas + sessions only for online nodes referenced by pinned_refs (and quota_node).
    refs = pinned_refs or []
    needed_session_nodes: set[str] = {
        r.node_id
        for r in refs
        if r.node_id in config.nodes and any(n.id == r.node_id and n.online for n in all_statuses)
    }

    async def _get_quota() -> dict[str, Any] | None:
        if quota_node is None:
            return None
        perms = user.node_permissions.get(quota_node.id)
        if perms is None:
            return None
        return await _fetch_node_json(
            node_cfg=config.nodes[quota_node.id],
            upstream_path="/agent/quota",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=http_client,
        )

    async def _get_sessions(nid: str) -> tuple[str, dict[str, Any] | None]:
        perms = user.node_permissions.get(nid)
        if perms is None:
            return nid, None
        data = await _fetch_node_json(
            node_cfg=config.nodes[nid],
            upstream_path="/agent/sessions",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=http_client,
        )
        return nid, data

    quota_task = asyncio.create_task(_get_quota())
    session_tasks = [asyncio.create_task(_get_sessions(nid)) for nid in sorted(needed_session_nodes)]
    calendar_summary = await asyncio.to_thread(load_calendar_summary, user)

    quota_raw = await quota_task
    session_maps: dict[str, dict[str, dict[str, Any]]] = {}
    for t in session_tasks:
        nid, payload = await t
        session_maps[nid] = _index_sessions_payload(payload)

    node_status_map = {n.id: n for n in all_statuses}
    resolved_sessions: list[WidgetSessionItem] = []
    for ref in refs[:5]:
        nstatus = node_status_map.get(ref.node_id)
        if nstatus is None:
            continue
        s_map = session_maps.get(ref.node_id, {})
        s_info = s_map.get(ref.session_id)
        if s_info:
            status_val = "running" if s_info.get("is_running") else "idle"
            resolved_sessions.append(
                WidgetSessionItem(
                    node_id=ref.node_id,
                    node_name=nstatus.name or ref.node_name or ref.node_id,
                    session_id=ref.session_id,
                    title=str(s_info.get("title") or ref.title or "未命名会话"),
                    status=status_val,
                    summary=str(s_info.get("preview") or ""),
                    updated_at=str(s_info.get("updated_at") or ""),
                )
            )
        else:
            resolved_sessions.append(
                WidgetSessionItem(
                    node_id=ref.node_id,
                    node_name=nstatus.name or ref.node_name or ref.node_id,
                    session_id=ref.session_id,
                    title=ref.title or "未命名会话",
                    status="offline" if not nstatus.online else "idle",
                    summary="节点离线" if not nstatus.online else "",
                    updated_at="",
                )
            )

    return WidgetSummaryResponse(
        generated_at=datetime.now().astimezone().isoformat(),
        nodes=all_statuses,
        quotas=_extract_top_quotas(quota_raw),
        calendar=calendar_summary,
        pinned_sessions=resolved_sessions,
    )
