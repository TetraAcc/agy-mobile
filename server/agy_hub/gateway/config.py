"""Gateway configuration schema and static frontend directory resolution."""

from __future__ import annotations

import ipaddress
import json
import os
import re
import tempfile
import urllib.parse
from pathlib import Path

from pydantic import BaseModel, Field, field_validator, model_validator

from agy_hub.common.extensions import GatewayExtensionsConfig
from agy_hub.common.security import validate_secret


def _is_public_tunnel_url(base_url: str) -> bool:
    """Return True when base_url is an HTTPS public/tunnel endpoint rather than localhost/LAN."""
    parsed = urllib.parse.urlparse(base_url)
    if parsed.scheme.lower() != "https":
        return False
    host = (parsed.hostname or "").strip().lower()
    if not host or host == "localhost":
        return False
    try:
        ip = ipaddress.ip_address(host)
        return not (ip.is_private or ip.is_loopback or ip.is_link_local)
    except ValueError:
        return True


def normalize_node_base_url(value: str) -> str:
    """Normalize and validate an HTTP/HTTPS node base_url."""
    cleaned = value.strip()
    if not cleaned:
        raise ValueError("base_url must not be empty")
    if "://" not in cleaned:
        if re.match(r"^[A-Za-z0-9.\[\]-]+(:\d+)?$", cleaned):
            cleaned = f"http://{cleaned}"
        else:
            raise ValueError("base_url must start with http:// or https://")
    parsed = urllib.parse.urlparse(cleaned)
    if parsed.scheme.lower() not in ("http", "https"):
        raise ValueError("base_url scheme must be http or https")
    if not (parsed.hostname or "").strip():
        raise ValueError("base_url must include a valid host")
    if parsed.query or parsed.fragment:
        raise ValueError("base_url must not contain query parameters or fragments")
    return cleaned.rstrip("/")


class NodeConfig(BaseModel):
    name: str = Field(..., min_length=1, max_length=64)
    base_url: str = Field(..., min_length=1)
    is_local: bool = False
    health_timeout_seconds: float = Field(default=2.0, gt=0.1, le=30.0)

    @field_validator("base_url")
    @classmethod
    def _normalize_base_url(cls, value: str) -> str:
        return normalize_node_base_url(value)

    @model_validator(mode="after")
    def _default_public_tunnel_timeout(self) -> "NodeConfig":
        if "health_timeout_seconds" not in self.model_fields_set and _is_public_tunnel_url(self.base_url):
            self.health_timeout_seconds = 5.0
        return self


import threading
from urllib.parse import urlparse

_ALLOWED_DISCORD_WEBHOOK_HOSTS = {
    "discord.com",
    "discordapp.com",
    "ptb.discord.com",
    "canary.discord.com",
}
_CONFIG_WRITE_LOCK = threading.Lock()


def normalize_discord_webhook_url(raw: str) -> str:
    """Normalize and validate Discord webhook URL (restrict host to Discord webhook endpoints)."""
    cleaned = (raw or "").strip()
    if not cleaned:
        return ""
    parsed = urlparse(cleaned)
    scheme = (parsed.scheme or "").lower()
    host = (parsed.hostname or "").lower()
    if scheme not in ("https", "http"):
        raise ValueError("discord_webhook_url must start with https:// or http://")
    if host not in _ALLOWED_DISCORD_WEBHOOK_HOSTS:
        raise ValueError("Discord Webhook 仅允许 discord.com / discordapp.com 域名")
    if not (parsed.path or "").startswith("/api/webhooks/"):
        raise ValueError("Discord Webhook 地址应包含 /api/webhooks/<id>/<token>")
    if host == "discordapp.com":
        cleaned = cleaned.replace("://discordapp.com/api/webhooks/", "://discord.com/api/webhooks/", 1)
    return cleaned.rstrip("/")


class NotifyRouteTarget(BaseModel):
    """Target channel and optional recipient override for per-node external notifications."""

    channel: str
    to: str = ""

    @field_validator("channel")
    @classmethod
    def _normalize_channel(cls, value: str) -> str:
        cleaned = (value or "").strip().lower()
        if not cleaned:
            raise ValueError("notify_node_routes channel must not be empty")
        return cleaned

    @field_validator("to")
    @classmethod
    def _strip_to(cls, value: str) -> str:
        return (value or "").strip()


class GatewayConfig(BaseModel):
    host: str = "0.0.0.0"
    port: int = Field(default=8768, ge=1, le=65535)
    db_path: str = "hub.db"
    signing_secret: str
    internal_secret: str
    allowed_origins: list[str] = Field(default_factory=list)
    cookie_secure: bool = True
    access_token_ttl_seconds: int = Field(default=7200, ge=60, le=86400)
    refresh_token_ttl_seconds: int = Field(default=86400 * 30, ge=300)
    native_refresh_token_ttl_seconds: int = Field(default=86400 * 365, ge=300)
    web_dir: str | None = None
    nodes: dict[str, NodeConfig] = Field(default_factory=dict)
    max_login_failures: int = Field(default=5, ge=1, le=50)
    lockout_seconds: int = Field(default=900, ge=10, le=86400)
    probe_interval_seconds: float = Field(default=5.0, ge=1.0, le=300.0)
    discord_webhook_url: str = ""
    discord_webhook_enabled: bool = True
    ntfy_url: str = ""
    ntfy_token: str = ""
    ntfy_enabled: bool = True
    ntfy_nodes: list[str] = Field(default_factory=list)
    notify_command: str = ""
    notify_channels: list[str] = Field(default_factory=list)
    notify_command_nodes: list[str] = Field(default_factory=list)
    notify_node_routes: dict[str, list[NotifyRouteTarget]] = Field(default_factory=dict)
    assistant_node: str = ""
    notify_min_run_seconds: float = Field(default=15.0, ge=0.0, le=3600.0)
    notify_ask_question_delay_seconds: float = Field(default=10.0, ge=1.0, le=600.0)
    notify_poll_interval_seconds: float = Field(default=4.0, ge=0.5, le=60.0)
    public_base_url: str = ""
    github_repo: str = "TetraAcc/agy-mobile"
    auto_update_enabled: bool = False
    auto_update_check_interval_seconds: int = Field(default=3600, ge=300, le=86400)
    auto_update_idle_seconds: int = Field(default=300, ge=30, le=7200)
    extensions: GatewayExtensionsConfig = Field(default_factory=GatewayExtensionsConfig)
    config_file_path: str | None = Field(default=None, exclude=True)

    @field_validator("discord_webhook_url")
    @classmethod
    def _check_discord_webhook_url(cls, value: str) -> str:
        return normalize_discord_webhook_url(value)

    @field_validator("ntfy_url")
    @classmethod
    def _check_ntfy_url(cls, value: str) -> str:
        cleaned = (value or "").strip().rstrip("/")
        if cleaned and not (cleaned.startswith("https://") or cleaned.startswith("http://")):
            raise ValueError("ntfy_url must start with https:// or http://")
        return cleaned

    @field_validator("ntfy_token")
    @classmethod
    def _normalize_ntfy_token(cls, value: str) -> str:
        return (value or "").strip()

    @field_validator("ntfy_nodes", "notify_command_nodes")
    @classmethod
    def _normalize_ntfy_nodes(cls, value: list[str]) -> list[str]:
        return [node.strip() for node in value if node and node.strip()]

    @field_validator("notify_channels")
    @classmethod
    def _normalize_notify_channels(cls, value: list[str]) -> list[str]:
        return [ch.strip().lower() for ch in value if ch and ch.strip()]

    @field_validator("notify_command", "assistant_node")
    @classmethod
    def _strip_optional_str(cls, value: str) -> str:
        return (value or "").strip()

    @model_validator(mode="after")
    def _sync_extensions_with_legacy_fields(self) -> "GatewayConfig":
        """Synchronize legacy top-level fields with structured config.extensions."""
        asst = self.extensions.assistant
        if not asst.node_id and self.assistant_node:
            asst.node_id = self.assistant_node
        self.assistant_node = asst.node_id
        return self

    @field_validator("signing_secret")
    @classmethod
    def _check_signing_secret(cls, value: str) -> str:
        return validate_secret(value, "signing_secret")

    @field_validator("internal_secret")
    @classmethod
    def _check_internal_secret(cls, value: str) -> str:
        return validate_secret(value, "internal_secret")

    @field_validator("allowed_origins")
    @classmethod
    def _disallow_wildcard_origins(cls, value: list[str]) -> list[str]:
        cleaned = [origin.strip().rstrip("/") for origin in value if origin and origin.strip()]
        if "*" in cleaned:
            raise ValueError("Wildcard '*' is forbidden in allowed_origins")
        return cleaned


def load_gateway_config(config_path: str | Path) -> GatewayConfig:
    path = Path(config_path)
    if not path.exists():
        raise FileNotFoundError(f"Gateway config file not found: {path}")
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("Gateway config must be a JSON object")
    if not Path(data.get("db_path", "hub.db")).is_absolute() and data.get("db_path", "hub.db") != ":memory:":
        data["db_path"] = str((path.parent / data.get("db_path", "hub.db")).resolve())
    cfg = GatewayConfig.model_validate(data)
    cfg.config_file_path = str(path.resolve())
    return cfg


_ALLOWED_NOTIFY_CONFIG_KEYS = {
    "discord_webhook_url",
    "discord_webhook_enabled",
    "ntfy_url",
    "ntfy_token",
    "ntfy_enabled",
    "ntfy_nodes",
    "notify_channels",
    "notify_min_run_seconds",
    "notify_ask_question_delay_seconds",
}

_ALLOWED_UPDATE_CONFIG_KEYS = {
    "auto_update_enabled",
    "auto_update_check_interval_seconds",
    "auto_update_idle_seconds",
}


def write_restricted_json(path: Path, payload: dict[str, object]) -> None:
    """Atomically write JSON config with owner-only (0600) permissions."""
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2, ensure_ascii=False) + "\n"
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        try:
            os.chmod(tmp_name, 0o600)
        except OSError:
            pass
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            try:
                os.fsync(handle.fileno())
            except OSError:
                pass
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


def persist_gateway_notification_settings(config: GatewayConfig, updates: dict[str, object]) -> bool:
    """Persist whitelisted notification fields to the active gateway_config.json file atomically with 0600 mode."""
    raw_path = (config.config_file_path or "").strip()
    if not raw_path:
        return False
    cfg_path = Path(raw_path)
    with _CONFIG_WRITE_LOCK:
        if not cfg_path.is_file():
            return False
        data = json.loads(cfg_path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            return False
        for key, value in updates.items():
            if key in _ALLOWED_NOTIFY_CONFIG_KEYS:
                data[key] = value
        write_restricted_json(cfg_path, data)
    return True


def persist_gateway_update_settings(config: GatewayConfig, updates: dict[str, object]) -> bool:
    """Persist whitelisted auto-update fields to the active gateway_config.json file atomically with 0600 mode."""
    raw_path = (config.config_file_path or "").strip()
    if not raw_path:
        return False
    cfg_path = Path(raw_path)
    with _CONFIG_WRITE_LOCK:
        if not cfg_path.is_file():
            return False
        data = json.loads(cfg_path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            return False
        for key, value in updates.items():
            if key in _ALLOWED_UPDATE_CONFIG_KEYS:
                data[key] = value
        write_restricted_json(cfg_path, data)
    return True


def persist_gateway_nodes(config: GatewayConfig) -> bool:
    """Persist config.nodes atomically to the active gateway_config.json file with 0600 mode."""
    raw_path = (config.config_file_path or "").strip()
    if not raw_path:
        return False
    cfg_path = Path(raw_path)
    with _CONFIG_WRITE_LOCK:
        if not cfg_path.is_file():
            return False
        data = json.loads(cfg_path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            return False
        data["nodes"] = {nid: node.model_dump(mode="json") for nid, node in config.nodes.items()}
        write_restricted_json(cfg_path, data)
    return True


def persist_gateway_extensions(config: GatewayConfig) -> bool:
    """Persist config.extensions atomically to the active gateway_config.json file with 0600 mode."""
    raw_path = (config.config_file_path or "").strip()
    if not raw_path:
        return False
    cfg_path = Path(raw_path)
    with _CONFIG_WRITE_LOCK:
        if not cfg_path.is_file():
            return False
        data = json.loads(cfg_path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            return False
        data["extensions"] = config.extensions.model_dump(mode="json")
        # Keep top-level assistant_node alias in sync if present
        if "assistant_node" in data or config.extensions.assistant.node_id:
            data["assistant_node"] = config.extensions.assistant.node_id
        write_restricted_json(cfg_path, data)
    return True


def resolve_web_dir(configured_dir: str | None, server_dir: Path) -> Path | None:
    """Resolve compiled Flutter web output directory without ever mounting Flutter source web/."""
    candidates: list[Path] = []
    if configured_dir:
        candidates.append(Path(configured_dir).expanduser())
    candidates.extend(
        [
            server_dir.parent / "build" / "web",
            server_dir / "web_dist",
            Path.home() / "agy_remote" / "web",
        ]
    )
    for candidate in candidates:
        resolved = candidate.resolve()
        if resolved.is_dir() and (resolved / "index.html").is_file():
            return resolved
    return None
