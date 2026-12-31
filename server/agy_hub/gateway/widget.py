"""Gateway aggregation helpers for Android desktop widgets."""

from __future__ import annotations

import asyncio
import json
import os
import re
import sqlite3
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import httpx

from agy_hub.common.extensions import CalendarUserProfile, WidgetCalendarExtensionConfig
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

_JST = timezone(timedelta(hours=9))
_DONE_STATUSES = (
    "completed_user_confirmed",
    "completed_verified",
    "cancelled",
    "submitted",
    "submitted_receipt_reported",
)
_LOCATION_RE = re.compile(r"^\s*(?:地点|場所)\s*[:：]\s*(.+)$", re.MULTILINE)


def _sqlite_ro_uri(path: Path) -> str:
    norm = str(path.resolve()).replace("\\", "/")
    if not norm.startswith("/"):
        norm = f"/{norm}"
    return f"file://{norm}?mode=ro"


def _resolve_mail_db_path(explicit: str = "", default_override: str = "") -> Path:
    raw = (
        explicit.strip()
        or default_override.strip()
        or os.environ.get(
            "AGY_ASSISTANT_MAIL_DB",
            str(Path.home() / ".local" / "share" / "astrbot-mail" / "mail.sqlite3"),
        )
    )
    return Path(raw).expanduser()


def _resolve_timetable_path(explicit: str = "", default_override: str = "") -> Path:
    raw = (
        explicit.strip()
        or default_override.strip()
        or os.environ.get(
            "AGY_TIMETABLE_PATH",
            str(Path.home() / "agy_remote" / "timetable.json"),
        )
    )
    return Path(raw).expanduser()


def _resolve_webclass_assignments_path(explicit: str = "", default_override: str = "") -> Path:
    raw = (
        explicit.strip()
        or default_override.strip()
        or os.environ.get(
            "AGY_WEBCLASS_ASSIGNMENTS_PATH",
            str(Path.home() / ".local" / "share" / "webclass-sync" / "state" / "webclass-assignments.json"),
        )
    )
    return Path(raw).expanduser()


_WEEKDAY_KEYS = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
_WEBCLASS_DL_FULL_RE = re.compile(r"(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:\s+(\d{1,2}):(\d{2}))?")
_WEBCLASS_DL_MD_RE = re.compile(r"(\d{1,2})[-/月](\d{1,2})日?(?:\s*(\d{1,2}):(\d{2}))?")


def _format_room_badge(room: str, room_labels: dict[str, str] | None = None) -> str:
    clean = (room or "").strip()
    if not clean:
        return "课程"
    if room_labels and clean in room_labels:
        mapped = (room_labels.get(clean) or "").strip()
        if mapped:
            return mapped
    if clean.isdigit():
        return f"{clean}教室"
    return clean


def _is_holiday_date(day_str: str, holidays: list[Any]) -> bool:
    for entry in holidays:
        if isinstance(entry, str) and entry.strip() == day_str:
            return True
        if isinstance(entry, dict):
            s = str(entry.get("start") or entry.get("date") or "").strip()
            e = str(entry.get("end") or s).strip()
            if s and s <= day_str <= e:
                return True
    return False


def _merge_consecutive_classes(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    if len(items) <= 1:
        return items
    merged: list[dict[str, Any]] = []
    for cur in items:
        if (
            merged
            and merged[-1]["title"] == cur["title"]
            and merged[-1]["room"] == cur["room"]
            and merged[-1]["date"] == cur["date"]
        ):
            merged[-1]["end"] = cur["end"]
        else:
            merged.append(dict(cur))
    return merged


def load_timetable_events(
    now_local: datetime,
    *,
    timetable_path: Path | None = None,
    room_labels: dict[str, str] | None = None,
) -> tuple[list[tuple[datetime, WidgetCalendarEvent]], list[tuple[datetime, WidgetCalendarEvent]]]:
    """Return (today_remaining_classes, tomorrow_classes) from timetable.json."""
    path = timetable_path or _resolve_timetable_path()
    if not path.is_file():
        return [], []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return [], []
    if not isinstance(data, dict):
        return [], []

    tz = now_local.tzinfo or _JST
    start_date = str(data.get("start_date") or "").strip()
    end_date = str(data.get("end_date") or "").strip()
    holidays = data.get("holidays") if isinstance(data.get("holidays"), list) else []
    overrides = data.get("weekday_overrides") if isinstance(data.get("weekday_overrides"), dict) else {}
    cancellations = data.get("cancellations") if isinstance(data.get("cancellations"), list) else []
    extra_sessions = data.get("extra_sessions") if isinstance(data.get("extra_sessions"), list) else []
    weekly = data.get("weekly") if isinstance(data.get("weekly"), dict) else {}
    file_room_labels = data.get("room_labels") if isinstance(data.get("room_labels"), dict) else {}
    merged_room_labels: dict[str, str] = {str(k): str(v) for k, v in file_room_labels.items()}
    if room_labels:
        merged_room_labels.update(room_labels)

    def _classes_for_offset(day_offset: int) -> list[tuple[datetime, WidgetCalendarEvent]]:
        target_day = (now_local + timedelta(days=day_offset)).date()
        day_str = target_day.isoformat()
        prefix = "今日" if day_offset == 0 else "明日"

        cancelled_periods: set[int] = set()
        cancelled_titles: set[str] = set()
        for c in cancellations:
            if not isinstance(c, dict):
                continue
            if str(c.get("date") or "").strip() != day_str:
                continue
            p_val = c.get("period")
            if isinstance(p_val, int):
                cancelled_periods.add(p_val)
            t_val = str(c.get("title") or "").strip()
            if t_val:
                cancelled_titles.add(t_val)

        raw_classes: list[dict[str, Any]] = []
        in_term = (not start_date or day_str >= start_date) and (not end_date or day_str <= end_date)
        if in_term and not _is_holiday_date(day_str, holidays):
            wd_key = str(overrides.get(day_str) or _WEEKDAY_KEYS[target_day.weekday()]).strip().lower()
            day_list = weekly.get(wd_key)
            if isinstance(day_list, list):
                for entry in day_list:
                    if not isinstance(entry, dict):
                        continue
                    period = entry.get("period")
                    title = str(entry.get("title") or "").strip()
                    if not title:
                        continue
                    if isinstance(period, int) and period in cancelled_periods:
                        continue
                    if title in cancelled_titles:
                        continue
                    raw_classes.append(
                        {
                            "date": day_str,
                            "start": str(entry.get("start") or "09:00").strip(),
                            "end": str(entry.get("end") or "10:30").strip(),
                            "title": title,
                            "room": str(entry.get("room") or "").strip(),
                        }
                    )

        for ex in extra_sessions:
            if not isinstance(ex, dict):
                continue
            if str(ex.get("date") or "").strip() != day_str:
                continue
            title = str(ex.get("title") or "").strip()
            if not title:
                continue
            raw_classes.append(
                {
                    "date": day_str,
                    "start": str(ex.get("start") or "09:00").strip(),
                    "end": str(ex.get("end") or "10:30").strip(),
                    "title": title,
                    "room": str(ex.get("room") or "").strip(),
                }
            )

        raw_classes.sort(key=lambda item: item["start"])
        merged = _merge_consecutive_classes(raw_classes)
        out: list[tuple[datetime, WidgetCalendarEvent]] = []
        for cls in merged:
            try:
                sh, sm = (int(x) for x in cls["start"].split(":")[:2])
                eh, em = (int(x) for x in cls["end"].split(":")[:2])
            except Exception:
                continue
            start_dt = datetime(target_day.year, target_day.month, target_day.day, sh, sm, tzinfo=tz)
            end_dt = datetime(target_day.year, target_day.month, target_day.day, eh, em, tzinfo=tz)
            if day_offset == 0 and end_dt <= now_local:
                continue
            room_badge = _format_room_badge(cls["room"], merged_room_labels)
            duration_min = int((end_dt - start_dt).total_seconds() // 60)
            if duration_min > 100 and len(room_badge) <= 3:
                time_label = f"{prefix} {cls['start']}–{cls['end']}"
            else:
                time_label = f"{prefix} {cls['start']}"
            ev = WidgetCalendarEvent(
                title=cls["title"],
                subtitle=room_badge,
                time_label=time_label,
                date_iso=start_dt.isoformat(),
                color="green",
            )
            out.append((start_dt, ev))
        return out

    return _classes_for_offset(0), _classes_for_offset(1)


def _parse_webclass_deadline(raw: str, now_jst: datetime) -> datetime | None:
    text = (raw or "").strip()
    if not text or text == "-":
        return None
    m = _WEBCLASS_DL_FULL_RE.search(text)
    if m:
        y, mo, d = int(m.group(1)), int(m.group(2)), int(m.group(3))
        hh = int(m.group(4)) if m.group(4) is not None else 23
        mm = int(m.group(5)) if m.group(5) is not None else 59
        try:
            return datetime(y, mo, d, hh, mm, tzinfo=_JST)
        except ValueError:
            return None
    m2 = _WEBCLASS_DL_MD_RE.search(text)
    if m2:
        mo, d = int(m2.group(1)), int(m2.group(2))
        hh = int(m2.group(3)) if m2.group(3) is not None else 23
        mm = int(m2.group(4)) if m2.group(4) is not None else 59
        year = now_jst.year
        if now_jst.month >= 10 and mo <= 3:
            year += 1
        elif now_jst.month <= 3 and mo >= 10:
            year -= 1
        try:
            return datetime(year, mo, d, hh, mm, tzinfo=_JST)
        except ValueError:
            return None
    return None


def load_webclass_pending_events(
    now_local: datetime,
    *,
    webclass_path: Path | None = None,
) -> list[tuple[datetime, WidgetCalendarEvent]]:
    """Read pending WebClass assignments from local JSON ledger."""
    path = webclass_path or _resolve_webclass_assignments_path()
    if not path.is_file():
        return []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return []
    items = data.get("assignments") if isinstance(data, dict) else None
    if not isinstance(items, list):
        return []

    horizon = now_local + timedelta(days=30)
    cutoff = now_local - timedelta(hours=24)
    out: list[tuple[datetime, WidgetCalendarEvent]] = []
    for item in items:
        if not isinstance(item, dict):
            continue
        status_text = str(item.get("status") or "").strip()
        if "未提出" not in status_text and status_text.lower() not in ("pending", "unsubmitted"):
            continue
        title = str(item.get("title") or "").strip()
        if not title:
            continue
        dt = _parse_webclass_deadline(str(item.get("deadline") or ""), now_local)
        if dt is None or not (cutoff <= dt <= horizon):
            continue
        raw_course = str(item.get("course") or "").strip()
        course_clean = re.sub(r"^\d+[\s　]+", "", raw_course).strip()
        course_short = course_clean[:12] if course_clean else "WebClass"
        ev = WidgetCalendarEvent(
            title=f"【作业】{title}",
            subtitle=f"WebClass · {course_short}",
            time_label=f"{dt.month}/{dt.day} {dt.strftime('%H:%M')} 截止",
            date_iso=dt.isoformat(),
            color="blue",
        )
        out.append((dt, ev))
    out.sort(key=lambda pair: pair[0])
    return out


def _parse_jst_datetime(raw: str) -> tuple[datetime | None, bool]:
    """Parse ISO datetime or YYYY-MM-DD into JST; returns (dt, is_all_day)."""
    text = (raw or "").strip()
    if not text:
        return None, False
    if len(text) == 10 and text[4] == "-" and text[7] == "-":
        try:
            dt = datetime.strptime(text, "%Y-%m-%d").replace(tzinfo=_JST)
            return dt, True
        except ValueError:
            return None, False
    try:
        dt = datetime.fromisoformat(text)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=_JST)
        else:
            dt = dt.astimezone(_JST)
        return dt, False
    except ValueError:
        return None, False


def _classify_event_color(title: str) -> str:
    low = title.lower()
    if any(k in low for k in ("面接", "面试", "选考", "選考", "面談")):
        return "green"
    if any(k in low for k in ("ddl", "webclass", "考试", "試験", "実験", "实验", "講義", "必修", "课程", "課題", "课题", "提出")):
        return "blue"
    return "amber"


def _clean_event_title(title: str) -> str:
    return re.sub(r"^【[^】]+】\s*", "", title).strip() or title.strip()


def _extract_subtitle(
    note: str,
    account: str,
    is_all_day: bool,
    account_labels: dict[str, str] | None = None,
) -> str:
    m = _LOCATION_RE.search(note or "")
    if m:
        loc = m.group(1).strip()
        if loc:
            return loc[:40]
    if is_all_day:
        return "全天日程"
    if account_labels and account in account_labels:
        custom = (account_labels.get(account) or "").strip()
        if custom:
            return custom[:40]
    if account == "school":
        return "学事 · 课程"
    return "个人 · 日程"


def load_calendar_summary(
    user: UserProfile,
    now_jst: datetime | None = None,
    calendar_config: WidgetCalendarExtensionConfig | None = None,
) -> WidgetCalendarSummary:
    """Query configured calendar sources (mail SQLite, timetable JSON, WebClass ledger).

    Strictly fail-closed: returns an empty summary unless widget_calendar is explicitly
    enabled in GatewayConfig.extensions and matches a profile for the user or user's role.
    """
    tz = timezone(timedelta(hours=calendar_config.timezone_offset_hours)) if calendar_config else _JST
    now = (now_jst or datetime.now(tz)).astimezone(tz)

    profile: CalendarUserProfile | None = (
        calendar_config.resolve_profile(username=user.username, role=user.role)
        if calendar_config is not None
        else None
    )
    if profile is None or calendar_config is None:
        return WidgetCalendarSummary(
            year=now.year,
            month=now.month,
            today_day=now.day,
            event_days=[],
            upcoming_events=[],
        )

    event_days_set: set[int] = set()
    upcoming: list[tuple[datetime, WidgetCalendarEvent]] = []
    horizon = now + timedelta(days=45)
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)

    today_classes: list[tuple[datetime, WidgetCalendarEvent]] = []
    tomorrow_classes: list[tuple[datetime, WidgetCalendarEvent]] = []
    has_timetable = False
    if profile.include_timetable:
        tt_path = _resolve_timetable_path(profile.timetable_path, calendar_config.default_timetable_path)
        has_timetable = tt_path.is_file()
        if has_timetable:
            merged_rooms = dict(calendar_config.room_labels)
            merged_rooms.update(profile.room_labels)
            today_classes, tomorrow_classes = load_timetable_events(
                now,
                timetable_path=tt_path,
                room_labels=merged_rooms,
            )

    if profile.include_webclass:
        wc_path = _resolve_webclass_assignments_path(profile.webclass_path, calendar_config.default_webclass_path)
        wc_events = load_webclass_pending_events(now, webclass_path=wc_path)
        for dt, ev in wc_events:
            if dt.year == now.year and dt.month == now.month:
                event_days_set.add(dt.day)
            upcoming.append((dt, ev))

    if profile.include_mail:
        db_path = _resolve_mail_db_path(profile.mail_db, calendar_config.default_mail_db)
        if db_path.is_file():
            where_clauses: list[str] = []
            sql_params: list[Any] = []
            if profile.mail_accounts:
                acc_ph = ",".join("?" for _ in profile.mail_accounts)
                where_clauses.append(f"account IN ({acc_ph})")
                sql_params.extend(profile.mail_accounts)
            elif profile.exclude_mail_accounts:
                ex_ph = ",".join("?" for _ in profile.exclude_mail_accounts)
                where_clauses.append(f"COALESCE(account, '') NOT IN ({ex_ph})")
                sql_params.extend(profile.exclude_mail_accounts)

            done_ph = ",".join("?" for _ in _DONE_STATUSES)
            where_clauses.append(f"COALESCE(status, '') NOT IN ({done_ph})")
            sql_params.extend(_DONE_STATUSES)

            sql = (
                "SELECT id, title, deadline, event_at, event_start, note, account "
                f"FROM items WHERE {' AND '.join(where_clauses)}"
            )
            try:
                conn = sqlite3.connect(_sqlite_ro_uri(db_path), uri=True, timeout=2.0)
                try:
                    rows = conn.execute(sql, tuple(sql_params)).fetchall()
                finally:
                    conn.close()
            except Exception:
                rows = []

            dedup_prefixes = tuple(profile.timetable_dedup_prefixes)
            for raw_id, raw_title, deadline, event_at, event_start, note, account in rows:
                item_id = str(raw_id or "").strip()
                title_str = str(raw_title or "").strip()
                if not title_str:
                    continue
                if has_timetable and dedup_prefixes and item_id.startswith(dedup_prefixes):
                    continue
                raw_when = str(event_start or "").strip() or str(event_at or "").strip() or str(deadline or "").strip()
                dt, is_all_day = _parse_jst_datetime(raw_when)
                if dt is None:
                    continue
                dt = dt.astimezone(tz)

                if dt.year == now.year and dt.month == now.month:
                    event_days_set.add(dt.day)

                cutoff = today_start if is_all_day else (now - timedelta(minutes=30))
                if cutoff <= dt <= horizon:
                    time_label = f"{dt.month}/{dt.day} 全天" if is_all_day else f"{dt.month}/{dt.day} {dt.strftime('%H:%M')}"
                    ev = WidgetCalendarEvent(
                        title=_clean_event_title(title_str),
                        subtitle=_extract_subtitle(
                            str(note or ""),
                            str(account or ""),
                            is_all_day,
                            profile.account_labels,
                        ),
                        time_label=time_label,
                        date_iso=dt.isoformat(),
                        color=_classify_event_color(title_str),
                    )
                    upcoming.append((dt, ev))

    upcoming.sort(key=lambda item: item[0])

    # Today's remaining classes pinned first, then upcoming DDL + calendar events;
    # if today has no remaining classes and it's evening (>= 17:00) or upcoming is short, include tomorrow's classes.
    merged_events: list[WidgetCalendarEvent] = [ev for _, ev in today_classes]
    if not today_classes and tomorrow_classes and (now.hour >= 17 or len(upcoming) < 2):
        merged_events.extend(ev for _, ev in tomorrow_classes[:2])
    for _, ev in upcoming:
        if len(merged_events) >= 5:
            break
        merged_events.append(ev)

    return WidgetCalendarSummary(
        year=now.year,
        month=now.month,
        today_day=now.day,
        event_days=sorted(event_days_set),
        upcoming_events=merged_events[:5],
    )


async def _fetch_node_json(
    *,
    http_client: httpx.AsyncClient,
    node_cfg: NodeConfig,
    internal_secret: str,
    user: UserProfile,
    perms: UserPermissionGrant,
    upstream_path: str,
    timeout_s: float = 3.5,
) -> dict[str, Any] | None:
    perm_json = json.dumps(
        {"can_write": perms.can_write, "can_delete": perms.can_delete},
        separators=(",", ":"),
        sort_keys=True,
    )
    signed_headers = sign_internal_request(
        secret=internal_secret,
        method="GET",
        path=upstream_path,
        user=user.username,
        permissions=perm_json,
    )
    try:
        resp = await http_client.get(
            f"{node_cfg.base_url}{upstream_path}",
            headers=signed_headers,
            timeout=timeout_s,
        )
        if resp.status_code == 200:
            data = resp.json()
            if isinstance(data, dict):
                return data
    except Exception:
        return None
    return None


def _extract_top_quotas(quota_payload: dict[str, Any] | None) -> list[WidgetQuotaItem]:
    if not quota_payload:
        return []

    parsed: list[tuple[str, int]] = []
    # Current QuotaResponse schema: {"groups": [{"display_name": ..., "buckets": [{"remaining_fraction": 0.85, ...}]}]}
    raw_groups = quota_payload.get("groups")
    if isinstance(raw_groups, list):
        for g in raw_groups:
            if not isinstance(g, dict):
                continue
            g_name = str(g.get("display_name") or g.get("group_id") or "").strip()
            buckets = g.get("buckets")
            if not isinstance(buckets, list):
                continue
            for b in buckets:
                if not isinstance(b, dict):
                    continue
                label = str(
                    b.get("label") or b.get("model_name") or g_name or b.get("model_id") or ""
                ).strip()
                if not label:
                    continue
                frac = b.get("remaining_fraction")
                if frac is not None:
                    try:
                        pct = max(0, min(100, int(round(float(frac) * 100.0))))
                        parsed.append((label, pct))
                        continue
                    except (TypeError, ValueError):
                        pass
                rem = b.get("remaining_percent")
                if rem is not None:
                    try:
                        pct = max(0, min(100, int(round(float(rem)))))
                        parsed.append((label, pct))
                    except (TypeError, ValueError):
                        pass

    # Backward-compatible fallback for legacy {"models": [{"label": ..., "remaining_percent": ...}]}
    if not parsed:
        raw_models = quota_payload.get("models")
        if isinstance(raw_models, list):
            for m in raw_models:
                if not isinstance(m, dict):
                    continue
                label = str(m.get("label") or m.get("name") or m.get("model_id") or "").strip()
                if not label:
                    continue
                rem = m.get("remaining_percent")
                if rem is None:
                    rem = m.get("remaining")
                try:
                    pct = max(0, min(100, int(round(float(rem)))))
                except (TypeError, ValueError):
                    continue
                parsed.append((label, pct))

    if not parsed:
        return []

    chosen: list[WidgetQuotaItem] = []
    used_labels: set[str] = set()
    for keyword, short_name in (("gemini", "Gemini Pro"), ("claude", "Claude")):
        for label, pct in parsed:
            if keyword in label.lower() and label not in used_labels:
                chosen.append(WidgetQuotaItem(label=short_name if len(label) > 16 else label, remaining_pct=pct))
                used_labels.add(label)
                break

    for label, pct in parsed:
        if len(chosen) >= 2:
            break
        if label not in used_labels:
            chosen.append(WidgetQuotaItem(label=label[:18], remaining_pct=pct))
            used_labels.add(label)

    return chosen[:2]


def _index_sessions_payload(payload: dict[str, Any] | None) -> dict[str, dict[str, Any]]:
    index: dict[str, dict[str, Any]] = {}
    if not payload:
        return index
    for item in payload.get("general_sessions") or []:
        if isinstance(item, dict) and item.get("id"):
            index[str(item["id"])] = item
    projects = payload.get("projects")
    if isinstance(projects, dict):
        for proj_name, items in projects.items():
            if not isinstance(items, list):
                continue
            for item in items:
                if isinstance(item, dict) and item.get("id"):
                    enriched = dict(item)
                    if proj_name and not enriched.get("project_name"):
                        enriched["project_name"] = str(proj_name)
                    index[str(item["id"])] = enriched
    return index


def _normalize_session_label(text: str) -> str:
    return " ".join((text or "").split()).strip().lower()


def _extract_short_session_date(raw: str) -> str:
    clean = (raw or "").strip()
    if not clean:
        return ""
    m = re.search(r"\d{4}-(\d{2}-\d{2})", clean)
    if m:
        return m.group(1)
    return clean[:10]


def _build_widget_session_summary(found: dict[str, Any], *, title: str, is_running: bool) -> str:
    """Return a concise non-redundant subtitle for a pinned widget session."""
    preview = str(
        found.get("preview")
        or found.get("last_message_preview")
        or found.get("summary")
        or ""
    ).strip()
    norm_title = _normalize_session_label(title)
    norm_preview = _normalize_session_label(preview)
    if preview and (not norm_title or norm_preview != norm_title):
        return preview[:80]

    parts: list[str] = []
    if is_running:
        parts.append("运行中")
    proj = str(found.get("project_name") or "").strip()
    if proj and _normalize_session_label(proj) != norm_title:
        parts.append(proj)
    short_date = _extract_short_session_date(
        str(found.get("updated_at") or found.get("last_modified") or "")
    )
    if short_date:
        parts.append(short_date)
    if parts:
        return " · ".join(parts)[:80]
    return "正在执行指令…" if is_running else "已就绪 · 点击直达会话"


async def build_widget_summary(
    *,
    user: UserProfile,
    pinned_refs: list[WidgetPinnedSessionRef],
    config: GatewayConfig,
    registry: NodeRegistryManager,
    http_client: httpx.AsyncClient,
) -> WidgetSummaryResponse:
    """Aggregate account-scoped nodes, quota, calendar, and pinned sessions for Android widgets."""
    visible_nodes: list[NodeStatus] = registry.get_visible_nodes(user)
    node_map = {n.id: n for n in visible_nodes}

    quota_node_id = ""
    if user.default_node and user.default_node in node_map and node_map[user.default_node].online:
        quota_node_id = user.default_node
    else:
        for n in visible_nodes:
            if n.online:
                quota_node_id = n.id
                break

    filtered_refs = [ref for ref in pinned_refs if ref.node_id in user.node_permissions][:5]
    session_node_ids: list[str] = []
    for ref in filtered_refs:
        if ref.node_id not in session_node_ids and ref.node_id in node_map and node_map[ref.node_id].online:
            session_node_ids.append(ref.node_id)

    tasks: dict[str, Any] = {}
    if quota_node_id and quota_node_id in config.nodes:
        grant = user.node_permissions[quota_node_id]
        tasks["quota"] = _fetch_node_json(
            http_client=http_client,
            node_cfg=config.nodes[quota_node_id],
            internal_secret=config.internal_secret,
            user=user,
            perms=grant,
            upstream_path="/agent/quota",
        )
    for nid in session_node_ids:
        if nid in config.nodes:
            grant = user.node_permissions[nid]
            tasks[f"sessions:{nid}"] = _fetch_node_json(
                http_client=http_client,
                node_cfg=config.nodes[nid],
                internal_secret=config.internal_secret,
                user=user,
                perms=grant,
                upstream_path="/agent/sessions",
            )

    results: dict[str, dict[str, Any] | None] = {}
    if tasks:
        keys = list(tasks.keys())
        values = await asyncio.gather(*(tasks[k] for k in keys), return_exceptions=True)
        for k, v in zip(keys, values):
            results[k] = v if isinstance(v, dict) else None

    quotas = _extract_top_quotas(results.get("quota"))
    session_indices = {
        nid: _index_sessions_payload(results.get(f"sessions:{nid}"))
        for nid in session_node_ids
    }

    pinned_items: list[WidgetSessionItem] = []
    for ref in filtered_refs:
        node_status = node_map.get(ref.node_id)
        node_display = (node_status.name if node_status else "") or ref.node_name or ref.node_id
        s_map = session_indices.get(ref.node_id, {})
        found = s_map.get(ref.session_id)
        if found:
            is_running = bool(found.get("is_running", False))
            status_val = "running" if is_running else "idle"
            title_val = str(found.get("title") or ref.title or "未命名会话").strip()
            preview = _build_widget_session_summary(found, title=title_val, is_running=is_running)
            pinned_items.append(
                WidgetSessionItem(
                    node_id=ref.node_id,
                    node_name=node_display,
                    session_id=ref.session_id,
                    title=title_val,
                    status=status_val,
                    summary=preview[:80],
                    updated_at=str(found.get("last_modified") or found.get("updated_at") or "").strip(),
                )
            )
        else:
            is_online = bool(node_status and node_status.online)
            pinned_items.append(
                WidgetSessionItem(
                    node_id=ref.node_id,
                    node_name=node_display,
                    session_id=ref.session_id,
                    title=ref.title or "已关注会话",
                    status="idle" if is_online else "offline",
                    summary="点击进入会话查看最新状态" if is_online else "节点当前离线",
                    updated_at="",
                )
            )

    calendar_summary = await asyncio.to_thread(
        load_calendar_summary,
        user,
        None,
        config.extensions.widget_calendar,
    )
    return WidgetSummaryResponse(
        ok=True,
        generated_at=datetime.now(_JST).isoformat(),
        username=user.username,
        display_name=user.display_name or user.username,
        nodes=visible_nodes,
        quotas=quotas,
        calendar=calendar_summary,
        pinned_sessions=pinned_items,
    )
