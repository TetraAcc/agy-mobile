"""Pluggable extension configuration models shared by Gateway and Node Agent.

Design principles:
- Zero hardcoded personal usernames, node names, room numbers, or machine-specific paths.
- Fail-closed by default: clean/open-source deployments run with personal extensions disabled
  unless explicitly enabled in gateway_config.json / agent_config.json.
- Smooth migration: legacy top-level GatewayConfig fields (e.g. assistant_node)
  automatically hydrate the corresponding extension sections when present.
"""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, field_validator

AssistantPluginName = Literal["webclass", "mail", "quota"]
ALL_ASSISTANT_PLUGINS: tuple[str, ...] = ("webclass", "mail", "quota")


def _clean_str_list(values: list[str], *, lower: bool = False) -> list[str]:
    out: list[str] = []
    for raw in values:
        item = (raw or "").strip()
        if lower:
            item = item.lower()
        if item and item not in out:
            out.append(item)
    return out


class AssistantExtensionConfig(BaseModel):
    """Gateway-side personal assistant routing and plugin exposure switches."""

    enabled: bool | None = None
    node_id: str = ""
    allowed_roles: list[str] = Field(default_factory=lambda: ["admin", "member"])
    allowed_users: list[str] = Field(default_factory=list)
    enabled_plugins: list[str] = Field(default_factory=lambda: list(ALL_ASSISTANT_PLUGINS))

    @field_validator("node_id")
    @classmethod
    def _strip_node(cls, value: str) -> str:
        return (value or "").strip()

    @field_validator("allowed_roles", "allowed_users")
    @classmethod
    def _norm_identities(cls, value: list[str]) -> list[str]:
        return _clean_str_list(value, lower=True)

    @field_validator("enabled_plugins")
    @classmethod
    def _norm_plugins(cls, value: list[str]) -> list[str]:
        cleaned = _clean_str_list(value, lower=True)
        return [p for p in cleaned if p in ALL_ASSISTANT_PLUGINS]

    @property
    def is_enabled(self) -> bool:
        if self.enabled is False:
            return False
        if self.enabled is True:
            return True
        # Auto-enable only when an assistant target node is explicitly configured.
        return bool(self.node_id)

    def allows_user(self, *, username: str, role: str) -> bool:
        if not self.is_enabled:
            return False
        return _identity_matches(
            username=username,
            role=role,
            allowed_roles=self.allowed_roles,
            allowed_users=self.allowed_users,
        )


class CalendarUserProfile(BaseModel):
    """Per-user or per-role widget calendar data source profile."""

    include_mail: bool = True
    mail_db: str = ""
    mail_accounts: list[str] = Field(default_factory=list)
    exclude_mail_accounts: list[str] = Field(default_factory=list)
    account_labels: dict[str, str] = Field(default_factory=dict)
    include_timetable: bool = False
    timetable_path: str = ""
    room_labels: dict[str, str] = Field(default_factory=dict)
    include_webclass: bool = False
    webclass_path: str = ""
    timetable_dedup_prefixes: list[str] = Field(default_factory=list)

    @field_validator("mail_db", "timetable_path", "webclass_path")
    @classmethod
    def _strip_paths(cls, value: str) -> str:
        return (value or "").strip()

    @field_validator("mail_accounts", "exclude_mail_accounts", "timetable_dedup_prefixes")
    @classmethod
    def _norm_lists(cls, value: list[str]) -> list[str]:
        return _clean_str_list(value, lower=False)


class WidgetCalendarExtensionConfig(BaseModel):
    """Gateway-side pluggable calendar aggregation for Android widgets (fail-closed by default)."""

    enabled: bool = False
    timezone_offset_hours: int = Field(default=9, ge=-12, le=14)
    default_mail_db: str = ""
    default_timetable_path: str = ""
    default_webclass_path: str = ""
    room_labels: dict[str, str] = Field(default_factory=dict)
    profiles: dict[str, CalendarUserProfile] = Field(default_factory=dict)

    @field_validator("default_mail_db", "default_timetable_path", "default_webclass_path")
    @classmethod
    def _strip_default_paths(cls, value: str) -> str:
        return (value or "").strip()

    def resolve_profile(self, *, username: str, role: str) -> CalendarUserProfile | None:
        """Resolve an explicit profile for username or role:<role>; returns None if disabled or unmapped."""
        if not self.enabled or not self.profiles:
            return None
        uname = (username or "").strip()
        uname_low = uname.lower()
        role_key = f"role:{(role or '').strip().lower()}"

        # 1. Exact or case-insensitive username match
        if uname in self.profiles:
            return self.profiles[uname]
        for key, prof in self.profiles.items():
            if key.strip().lower() == uname_low:
                return prof

        # 2. Role fallback (e.g. "role:admin")
        if role_key in self.profiles:
            return self.profiles[role_key]
        for key, prof in self.profiles.items():
            if key.strip().lower() == role_key:
                return prof

        return None


class GatewayExtensionsConfig(BaseModel):
    """Container for all pluggable Gateway extensions."""

    assistant: AssistantExtensionConfig = Field(default_factory=AssistantExtensionConfig)
    widget_calendar: WidgetCalendarExtensionConfig = Field(default_factory=WidgetCalendarExtensionConfig)


class AgentWebClassPluginConfig(BaseModel):
    enabled: bool = False
    bin_path: str = ""
    config_path: str = ""


class AgentMailPluginConfig(BaseModel):
    enabled: bool = False
    db_path: str = ""
    runner_path: str = ""
    runtime_dir: str = ""
    config_path: str = ""


class AgentQuotaPluginConfig(BaseModel):
    enabled: bool = False
    bin_path: str = ""
    local_config_path: str = ""
    extra_config_path: str = ""


class AgentAssistantExtensionConfig(BaseModel):
    """Node Agent personal assistant plugin configuration (fail-closed by default)."""

    enabled: bool = False
    webclass: AgentWebClassPluginConfig = Field(default_factory=AgentWebClassPluginConfig)
    mail: AgentMailPluginConfig = Field(default_factory=AgentMailPluginConfig)
    quota: AgentQuotaPluginConfig = Field(default_factory=AgentQuotaPluginConfig)

    def enabled_plugin_names(self) -> set[str]:
        if not self.enabled:
            return set()
        names: set[str] = set()
        if self.webclass.enabled:
            names.add("webclass")
        if self.mail.enabled:
            names.add("mail")
        if self.quota.enabled:
            names.add("quota")
        # If top-level assistant.enabled=True and no individual sub-plugin was explicitly toggled,
        # allow auto-detection of all three plugins based on configured paths/files.
        if not names and not any(
            (
                "enabled" in self.webclass.model_fields_set,
                "enabled" in self.mail.model_fields_set,
                "enabled" in self.quota.model_fields_set,
            )
        ):
            return set(ALL_ASSISTANT_PLUGINS)
        return names


class AgentExtensionsConfig(BaseModel):
    """Container for all pluggable Node Agent extensions."""

    assistant: AgentAssistantExtensionConfig = Field(default_factory=AgentAssistantExtensionConfig)


def _identity_matches(
    *,
    username: str,
    role: str,
    allowed_roles: list[str],
    allowed_users: list[str],
) -> bool:
    uname_low = (username or "").strip().lower()
    role_low = (role or "").strip().lower()
    if uname_low and uname_low in {u.lower() for u in allowed_users}:
        return True
    if role_low and role_low in {r.lower() for r in allowed_roles}:
        return True
    return False
