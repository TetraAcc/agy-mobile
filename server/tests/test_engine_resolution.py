"""Tests for Step 2 OS/Engine decoupling across Windows/Linux and IDE/CLI."""

from __future__ import annotations

import json
import socket
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

import agy_hub.agent.config as cfg_mod
import agy_hub.agent.providers.deck as deck_mod
import agy_hub.agent.providers.windows as win_mod
import server as server_cli
from agy_hub.agent.app import _build_default_provider, create_agent_app
from agy_hub.agent.config import AgentConfig, resolve_engine, resolve_host_os
from agy_hub.agent.providers import CliEngineProvider, IdeEngineProvider
from agy_hub.common.sandbox import RootRegistry
from tests.conftest import TEST_INTERNAL_SECRET


def test_resolve_engine_explicit_and_legacy_compatibility(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.delenv("AGY_ENGINE", raising=False)
    monkeypatch.delenv("AGY_PLATFORM", raising=False)

    # 1. Explicit engine takes precedence regardless of host OS / platform
    for host_plat in ("win32", "linux"):
        monkeypatch.setattr(cfg_mod.sys, "platform", host_plat)
        assert resolve_engine(AgentConfig(platform="auto", engine="ide", internal_secret=TEST_INTERNAL_SECRET)) == "ide"
        assert resolve_engine(AgentConfig(platform="auto", engine="cli", internal_secret=TEST_INTERNAL_SECRET)) == "cli"
        assert resolve_engine(AgentConfig(platform="linux", engine="ide", internal_secret=TEST_INTERNAL_SECRET)) == "ide"
        assert resolve_engine(AgentConfig(platform="windows", engine="cli", internal_secret=TEST_INTERNAL_SECRET)) == "cli"

    # 2. AGY_ENGINE env var overrides auto config.engine
    monkeypatch.setenv("AGY_ENGINE", "cli")
    assert resolve_engine(AgentConfig(platform="windows", engine="auto", internal_secret=TEST_INTERNAL_SECRET)) == "cli"
    monkeypatch.delenv("AGY_ENGINE", raising=False)

    # 3. Legacy platform="deck" / "windows" mapping when engine="auto"
    assert resolve_engine(AgentConfig(platform="deck", engine="auto", internal_secret=TEST_INTERNAL_SECRET)) == "cli"
    assert resolve_engine(AgentConfig(platform="windows", engine="auto", internal_secret=TEST_INTERNAL_SECRET)) == "ide"


def test_resolve_engine_auto_probes_ide_hub_and_agy_cli(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.delenv("AGY_ENGINE", raising=False)
    monkeypatch.delenv("AGY_PLATFORM", raising=False)
    daemon_dir = tmp_path / "daemon"
    daemon_dir.mkdir(parents=True)
    missing_agy = tmp_path / "missing_agy"

    # A) Reachable IDE hub on Linux -> auto picks "ide"
    monkeypatch.setattr(cfg_mod.sys, "platform", "linux")
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as srv:
        srv.bind(("127.0.0.1", 0))
        srv.listen(1)
        port = srv.getsockname()[1]
        (daemon_dir / "hub_test.json").write_text(
            json.dumps({"port": port, "csrfToken": "tok-123"}),
            encoding="utf-8",
        )
        cfg_ide = AgentConfig(
            platform="auto",
            engine="auto",
            daemon_dir=str(daemon_dir),
            agy_bin=str(missing_agy),
            internal_secret=TEST_INTERNAL_SECRET,
        )
        assert resolve_engine(cfg_ide) == "ide"

    # B) No reachable hub, but agy CLI exists on Windows -> auto picks "cli"
    monkeypatch.setattr(cfg_mod.sys, "platform", "win32")
    agy_exe = tmp_path / "agy.exe"
    agy_exe.write_text("stub", encoding="utf-8")
    cfg_cli = AgentConfig(
        platform="auto",
        engine="auto",
        daemon_dir=str(tmp_path / "empty_daemon"),
        agy_bin=str(agy_exe),
        internal_secret=TEST_INTERNAL_SECRET,
    )
    assert resolve_engine(cfg_cli) == "cli"

    # C) Neither available -> OS fallback (win32 -> ide, linux -> cli)
    monkeypatch.setattr(cfg_mod.shutil, "which", lambda _name: None)
    monkeypatch.setattr(cfg_mod.Path, "home", classmethod(lambda cls: tmp_path / "empty_home"))
    cfg_none = AgentConfig(
        platform="auto",
        engine="auto",
        daemon_dir=str(tmp_path / "empty_daemon"),
        agy_bin=str(missing_agy),
        internal_secret=TEST_INTERNAL_SECRET,
    )
    monkeypatch.setattr(cfg_mod.sys, "platform", "win32")
    assert resolve_engine(cfg_none) == "ide"
    monkeypatch.setattr(cfg_mod.sys, "platform", "linux")
    assert resolve_engine(cfg_none) == "cli"


def test_ide_engine_provider_linux_paths_and_discovery(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    fake_home = tmp_path / "linux_home"
    fake_home.mkdir(parents=True)
    xdg_dir = tmp_path / "xdg_cfg"
    monkeypatch.setattr(win_mod.sys, "platform", "linux")
    monkeypatch.setattr(win_mod.Path, "home", classmethod(lambda cls: fake_home))
    monkeypatch.setenv("XDG_CONFIG_HOME", str(xdg_dir))
    monkeypatch.setattr(win_mod.shutil, "which", lambda name: str(tmp_path / "bin" / name) if name == "language_server" else None)

    cfg = AgentConfig(platform="linux", engine="ide", internal_secret=TEST_INTERNAL_SECRET)
    provider = IdeEngineProvider(cfg, RootRegistry())

    assert provider.engine_type == "ide"
    assert provider.brain_dir == (fake_home / ".gemini" / "antigravity" / "brain").resolve()
    assert provider.db_path == (fake_home / ".gemini" / "antigravity" / "conversation_summaries.db").resolve()
    assert provider.default_workspace == (fake_home / ".gemini" / "antigravity" / "scratch").resolve()
    assert provider._app_storage_path == xdg_dir / "Antigravity" / "app_storage.json"
    assert provider._ls_exe == tmp_path / "bin" / "language_server"

    # Without XDG_CONFIG_HOME, falls back to ~/.config/Antigravity/app_storage.json
    monkeypatch.delenv("XDG_CONFIG_HOME", raising=False)
    assert IdeEngineProvider._discover_app_storage_path() == fake_home / ".config" / "Antigravity" / "app_storage.json"


@pytest.mark.asyncio
async def test_cli_engine_provider_windows_agy_discovery(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    fake_home = tmp_path / "win_home"
    local_app = tmp_path / "LocalAppData"
    exe_path = local_app / "Programs" / "antigravity" / "bin" / "agy.exe"
    exe_path.parent.mkdir(parents=True)
    exe_path.write_text("stub", encoding="utf-8")
    # Also place a .cmd wrapper in PATH and verify discovery skips .cmd
    cmd_wrapper = tmp_path / "agy.cmd"
    cmd_wrapper.write_text("@echo off\n", encoding="utf-8")

    monkeypatch.setattr(deck_mod.sys, "platform", "win32")
    monkeypatch.setattr(deck_mod.Path, "home", classmethod(lambda cls: fake_home))
    monkeypatch.setattr(deck_mod.shutil, "which", lambda name: str(cmd_wrapper) if name == "agy" else None)
    monkeypatch.setenv("LOCALAPPDATA", str(local_app))

    cfg = AgentConfig(platform="windows", engine="cli", internal_secret=TEST_INTERNAL_SECRET)
    provider = CliEngineProvider(cfg, RootRegistry())
    assert provider.engine_type == "cli"
    assert provider._agy_bin == exe_path

    # Explicit .cmd wrapper on Windows must be rejected by health & send_message
    bad_cfg = AgentConfig(
        platform="windows",
        engine="cli",
        agy_bin=str(cmd_wrapper),
        internal_secret=TEST_INTERNAL_SECRET,
    )
    bad_provider = CliEngineProvider(bad_cfg, RootRegistry())
    alive, status_code, msg = await bad_provider.get_engine_health_detail()
    assert alive is False
    assert status_code == "invalid_binary"
    assert ".cmd/.bat" in msg
    ack = await bad_provider.send_message("11111111-1111-4111-8111-111111111111", "hello")
    assert ack.ok is False
    assert ".cmd/.bat" in ack.message


def test_internal_health_reports_platform_engine_and_os(
    tmp_agent_env: dict,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(cfg_mod.sys, "platform", "linux")
    assert resolve_host_os() == "linux"
    app = create_agent_app(
        tmp_agent_env["config"],
        provider=tmp_agent_env["provider"],
        registry=tmp_agent_env["registry"],
    )
    with TestClient(app) as client:
        resp = client.get("/internal/health")
        assert resp.status_code == 200
        body = resp.json()
        assert body["platform"] == tmp_agent_env["provider"].platform_name
        assert body["engine"] == tmp_agent_env["provider"].engine_type
        assert body["os"] == "linux"

    # Build default provider across both engines
    cli_prov = _build_default_provider(
        AgentConfig(platform="windows", engine="cli", internal_secret=TEST_INTERNAL_SECRET),
        RootRegistry(),
    )
    ide_prov = _build_default_provider(
        AgentConfig(platform="linux", engine="ide", internal_secret=TEST_INTERNAL_SECRET),
        RootRegistry(),
    )
    assert isinstance(cli_prov, CliEngineProvider)
    assert isinstance(ide_prov, IdeEngineProvider)


def test_server_cli_parses_engine_and_linux_platform(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    cfg_file = tmp_path / "agent_config.json"
    cfg_file.write_text(json.dumps({"internal_secret": TEST_INTERNAL_SECRET}), encoding="utf-8")

    captured: list[AgentConfig] = []

    def _fake_create_agent_app(cfg: AgentConfig) -> object:
        captured.append(cfg)
        return object()

    monkeypatch.setattr(server_cli, "create_agent_app", _fake_create_agent_app)
    monkeypatch.setattr(server_cli.uvicorn, "run", lambda app, host, port: None)

    rc = server_cli.main(["agent", "--config", str(cfg_file), "--platform", "linux", "--engine", "cli"])
    assert rc == 0
    assert len(captured) == 1
    assert captured[0].platform == "linux"
    assert captured[0].engine == "cli"

    rc2 = server_cli.main(["agent", "--config", str(cfg_file), "--engine", "ide"])
    assert rc2 == 0
    assert captured[1].engine == "ide"
