"""Entrypoint for the packaged TetraSyncAgent Windows tray & daemon host."""

from __future__ import annotations

import argparse
import logging
import os
import sys
from logging.handlers import RotatingFileHandler
from pathlib import Path

from agy_hub import __version__
from agy_hub.agent.pair_cli import default_appdata_config_path


def _setup_logging() -> None:
    log_dir = default_appdata_config_path().parent / "logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    log_file = log_dir / "tray_agent.log"
    handler = RotatingFileHandler(log_file, maxBytes=2 * 1024 * 1024, backupCount=3, encoding="utf-8")
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        handlers=[handler],
    )
    logging.getLogger("httpx").setLevel(logging.WARNING)
    logging.getLogger("httpcore").setLevel(logging.WARNING)


def _acquire_single_instance_mutex() -> object | None:
    if sys.platform != "win32":
        return None
    import ctypes
    from ctypes import wintypes

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.CreateMutexW.argtypes = [ctypes.c_void_p, wintypes.BOOL, wintypes.LPCWSTR]
    kernel32.CreateMutexW.restype = wintypes.HANDLE
    handle = kernel32.CreateMutexW(None, False, r"Local\TetraSyncAgentTrayMutex")
    err = ctypes.get_last_error()
    if not handle or err == 183:  # ERROR_ALREADY_EXISTS
        return None
    return handle


def _run_self_test() -> int:
    # Verify core imports and config/provider wiring work under PyInstaller freeze
    from agy_hub.agent.app import create_agent_app  # noqa: F401
    from agy_hub.agent.config import AgentConfig
    from agy_hub.agent.updater import NodeSelfUpdater  # noqa: F401
    from agy_hub.agent.win_tray import EmbeddedAgentRunner, Win32TrayHost  # noqa: F401

    cfg = AgentConfig(internal_secret="self-test-secret-0123456789abcdef")
    assert cfg.port == 8765
    if sys.stdout is not None:
        print(f"TetraSyncAgent self-test OK (v{__version__})")
    return 0


def main(argv: list[str] | None = None) -> int:
    raw_argv = list(sys.argv[1:] if argv is None else argv)
    if raw_argv and raw_argv[0] == "--restricted-shell":
        from agy_hub.agent.win_restricted_shell import main as restricted_shell_main

        shell_args = raw_argv[1:]
        if shell_args and shell_args[0] == "--":
            shell_args = shell_args[1:]
        return restricted_shell_main(shell_args)

    parser = argparse.ArgumentParser(description="TetraSync lightweight tray & Node Agent host")
    parser.add_argument("--self-test", action="store_true", help="Run packaging self-test and exit")
    args = parser.parse_args(raw_argv)

    if args.self_test:
        return _run_self_test()

    _setup_logging()
    logger = logging.getLogger("tetrasync.tray")
    logger.info("TetraSyncAgent starting (pid=%s, v%s)", os.getpid(), __version__)
    mutex = _acquire_single_instance_mutex()
    if sys.platform == "win32" and mutex is None:
        logger.info("Another TetraSyncAgent instance is already running; exiting")
        return 0

    from agy_hub.agent.win_tray import EmbeddedAgentRunner, Win32TrayHost

    runner = EmbeddedAgentRunner()
    host = Win32TrayHost(runner)
    try:
        return host.run()
    except BaseException:
        logger.exception("TetraSyncAgent fatal error")
        return 1
    finally:
        runner.stop()


if __name__ == "__main__":
    raise SystemExit(main())
