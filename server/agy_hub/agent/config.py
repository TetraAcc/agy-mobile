"""Node Agent configuration schema and platform resolution."""

from __future__ import annotations

import json
import os
import shutil
import socket
import sys
from pathlib import Path
from typing import Literal

from pydantic import BaseModel, Field, field_validator

from agy_hub.common.extensions import AgentExtensionsConfig
from agy_hub.common.security import validate_secret


class AgentConfig(BaseModel):
    platform: Literal["auto", "windows", "deck", "linux"] = "auto"
    engine: Literal["auto", "ide", "cli"] = "auto"
    host: str = "127.0.0.1"
    port: int = Field(default=8765, ge=1, le=65535)
    internal_secret: str
    roots: dict[str, str] = Field(default_factory=dict)
    brain_dir: str | None = None
    db_path: str | None = None
    default_workspace: str | None = None
    language_server_exe: str | None = None
    daemon_dir: str | None = None
    app_storage_path: str | None = None
    agy_bin: str | None = None
    deck_permission_mode: Literal["default", "auto", "skip_permissions"] = "auto"
    archive_file: str | None = None
    max_upload_bytes: int = Field(default=50 * 1024 * 1024, ge=1024)
    poll_interval_seconds: float = Field(default=0.25, ge=0.05, le=5.0)
    enable_terminal: bool = True
    enable_remote_power: bool = True
    auto_launch_ide: bool = True
    max_terminal_sessions: int = Field(default=4, ge=1, le=16)
    transfer_inbox_dir: str | None = None
    portal_history_file: str | None = None
    extensions: AgentExtensionsConfig = Field(default_factory=AgentExtensionsConfig)

    @field_validator("internal_secret")
    @classmethod
    def _check_internal_secret(cls, value: str) -> str:
        return validate_secret(value, "internal_secret")


def resolve_host_os() -> Literal["windows", "linux"]:
    """Return the actual host operating system ('windows' or 'linux')."""
    return "windows" if sys.platform == "win32" else "linux"


def default_transfer_inbox_dir() -> Path:
    """Default user-friendly directory for cross-node received files."""
    return (Path.home() / "Downloads" / "TetraSync").resolve()


def resolve_transfer_inbox_dir(config: AgentConfig) -> Path:
    raw = (config.transfer_inbox_dir or "").strip()
    if raw:
        return Path(os.path.expanduser(raw)).resolve()
    return default_transfer_inbox_dir()


def _safe_mtime(path: Path) -> float:
    try:
        return path.stat().st_mtime
    except OSError:
        return 0.0


def _has_reachable_ide_hub(daemon_dir: Path) -> bool:
    """Return True if any Antigravity daemon hub_*.json points to a reachable local RPC port."""
    if not daemon_dir.is_dir():
        return False
    for path in sorted(daemon_dir.glob("hub_*.json"), key=_safe_mtime, reverse=True):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            port = data.get("httpPort") or data.get("port")
            csrf = data.get("csrfToken") or data.get("csrf_token")
            if not port or not csrf:
                continue
            with socket.create_connection(("127.0.0.1", int(port)), timeout=0.08):
                return True
        except Exception:
            continue
    return False


def _has_available_agy_cli(explicit_agy_bin: str | None = None) -> bool:
    """Return True if an `agy` CLI executable is configured or discoverable on this host."""
    if explicit_agy_bin:
        p = Path(os.path.expanduser(explicit_agy_bin))
        if sys.platform == "win32" and p.suffix.lower() in (".cmd", ".bat"):
            return False
        return p.is_file()
    candidates = ["agy.exe", "agy"] if sys.platform == "win32" else ["agy"]
    for name in candidates:
        found = shutil.which(name)
        if found and not (sys.platform == "win32" and Path(found).suffix.lower() in (".cmd", ".bat")):
            return True
    local_bin = Path.home() / ".local" / "bin"
    if sys.platform == "win32":
        win_candidates = [local_bin / "agy.exe"]
        local_app_data = os.environ.get("LOCALAPPDATA", "").strip()
        if local_app_data:
            win_candidates.append(Path(local_app_data) / "Programs" / "antigravity" / "bin" / "agy.exe")
        return any(c.is_file() for c in win_candidates)
    return (local_bin / "agy").is_file()


def resolve_engine(config: AgentConfig) -> Literal["ide", "cli"]:
    """Resolve the engine backend ('ide' or 'cli') independently from host OS."""
    explicit_engine = (config.engine or "auto").strip().lower()
    if explicit_engine in ("ide", "cli"):
        return explicit_engine  # type: ignore[return-value]

    env_engine = os.environ.get("AGY_ENGINE", "").strip().lower()
    if env_engine in ("ide", "cli"):
        return env_engine  # type: ignore[return-value]

    plat = (config.platform or "auto").strip().lower()
    if plat == "auto":
        plat = os.environ.get("AGY_PLATFORM", "").strip().lower()
    if plat == "deck":
        return "cli"
    if plat == "windows":
        return "ide"

    daemon_dir = (
        Path(os.path.expanduser(config.daemon_dir)).resolve()
        if config.daemon_dir
        else (Path.home() / ".gemini" / "antigravity" / "daemon").resolve()
    )
    if _has_reachable_ide_hub(daemon_dir):
        return "ide"
    if _has_available_agy_cli(config.agy_bin):
        return "cli"
    return "ide" if sys.platform == "win32" else "cli"


def resolve_platform(platform_name: str = "auto") -> Literal["windows", "deck"]:
    target = (platform_name or "auto").strip().lower()
    if target == "auto":
        env_plat = os.environ.get("AGY_PLATFORM", "").strip().lower()
        target = env_plat or ("windows" if sys.platform == "win32" else "deck")
    if target in ("deck", "linux"):
        return "deck"
    return "windows"


def resolve_agent_config_path(config_path: str | Path) -> Path:
    path = Path(config_path)
    if path.exists():
        return path
    if not path.is_absolute():
        from agy_hub.agent.pair_cli import default_appdata_config_path

        fallback = default_appdata_config_path()
        if fallback.exists():
            return fallback
    return path


def load_agent_config(config_path: str | Path) -> AgentConfig:
    path = resolve_agent_config_path(config_path)
    if not path.exists():
        raise FileNotFoundError(f"Agent config file not found: {path}")
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("Agent config must be a JSON object")
    return AgentConfig.model_validate(data)
