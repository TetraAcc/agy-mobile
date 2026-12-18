#!/usr/bin/env python3
"""AGY Remote Hub v2.0 unified CLI entrypoint."""

from __future__ import annotations

import argparse
import json
import os
import secrets
import sys
import tempfile
from pathlib import Path

import uvicorn

from agy_hub.agent.app import create_agent_app
from agy_hub.agent.config import load_agent_config
from agy_hub.gateway.app import create_gateway_app
from agy_hub.gateway.cli import build_user_parser, run_user_command
from agy_hub.gateway.config import load_gateway_config


def _write_restricted_json(path: Path, payload: dict[str, object]) -> None:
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


def _read_existing_internal_secret(path: Path, label: str) -> str:
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        raise ValueError(f"Existing {label} is unreadable/corrupt ({path}): {exc}") from exc
    secret = str(raw.get("internal_secret") or "").strip() if isinstance(raw, dict) else ""
    if not secret:
        raise ValueError(f"Existing {label} has no internal_secret ({path}); pass --force to regenerate both")
    return secret


def init_configs(
    *,
    gateway_config_path: Path,
    agent_config_path: Path,
    node_id: str = "local",
    node_name: str = "Local Node",
    agent_url: str = "http://127.0.0.1:8765",
    host: str = "127.0.0.1",
    cookie_secure: bool = False,
    force: bool = False,
) -> tuple[bool, bool]:
    """Bootstrap gateway_config.json and agent_config.json with matching random secrets."""
    signing_secret = secrets.token_urlsafe(32)
    internal_secret = secrets.token_urlsafe(32)

    if not force:
        if agent_config_path.exists() and not gateway_config_path.exists():
            internal_secret = _read_existing_internal_secret(agent_config_path, "agent_config.json")
        elif gateway_config_path.exists() and not agent_config_path.exists():
            internal_secret = _read_existing_internal_secret(gateway_config_path, "gateway_config.json")

    wrote_gw = False
    if not gateway_config_path.exists() or force:
        gw_payload = {
            "host": host,
            "port": 8768,
            "db_path": "hub.db",
            "signing_secret": signing_secret,
            "internal_secret": internal_secret,
            "allowed_origins": [],
            "cookie_secure": cookie_secure,
            "access_token_ttl_seconds": 1800,
            "refresh_token_ttl_seconds": 2592000,
            "web_dir": None,
            "discord_webhook_url": "",
            "ntfy_url": "",
            "ntfy_token": "",
            "ntfy_nodes": [],
            "notify_min_run_seconds": 15.0,
            "notify_ask_question_delay_seconds": 10.0,
            "public_base_url": "",
            "nodes": {
                node_id: {
                    "name": node_name,
                    "base_url": agent_url,
                    "is_local": True,
                    "health_timeout_seconds": 2.0,
                }
            },
        }
        _write_restricted_json(gateway_config_path, gw_payload)
        wrote_gw = True

    wrote_ag = False
    if not agent_config_path.exists() or force:
        ag_payload = {
            "platform": "auto",
            "engine": "auto",
            "host": "127.0.0.1",
            "port": 8765,
            "internal_secret": internal_secret,
            "roots": {
                "scratch": "~/.gemini/antigravity/scratch",
            },
            "deck_permission_mode": "auto",
            "max_upload_bytes": 52428800,
        }
        _write_restricted_json(agent_config_path, ag_payload)
        wrote_ag = True

    return wrote_gw, wrote_ag


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="server.py", description="AGY Remote Hub v2.0 CLI")
    subparsers = parser.add_subparsers(dest="command", required=True)

    p_gw = subparsers.add_parser("gateway", help="Run Edge Gateway server")
    p_gw.add_argument("--config", default="gateway_config.json", help="Path to gateway config JSON")
    p_gw.add_argument("--host", default=None, help="Override bind host")
    p_gw.add_argument("--port", type=int, default=None, help="Override bind port")

    p_ag = subparsers.add_parser("agent", help="Run stateless Node Agent server")
    p_ag.add_argument("--config", default="agent_config.json", help="Path to agent config JSON")
    p_ag.add_argument(
        "--platform",
        choices=["auto", "windows", "deck", "linux"],
        default=None,
        help="Override platform",
    )
    p_ag.add_argument(
        "--engine",
        choices=["auto", "ide", "cli"],
        default=None,
        help="Override engine backend (auto, ide, cli)",
    )
    p_ag.add_argument("--host", default=None, help="Override bind host")
    p_ag.add_argument("--port", type=int, default=None, help="Override bind port")

    p_init = subparsers.add_parser("init", help="Generate initial gateway_config.json and agent_config.json")
    p_init.add_argument("--gateway-config", default="gateway_config.json", help="Path to gateway config JSON")
    p_init.add_argument("--agent-config", default="agent_config.json", help="Path to agent config JSON")
    p_init.add_argument("--node-id", default="local", help="Default local node ID")
    p_init.add_argument("--node-name", default="Local Node", help="Default local node display name")
    p_init.add_argument("--agent-url", default="http://127.0.0.1:8765", help="Default local agent URL")
    p_init.add_argument("--host", default="127.0.0.1", help="Default gateway bind host (default: 127.0.0.1)")
    p_init.add_argument("--cookie-secure", action="store_true", help="Require HTTPS for refresh cookies")
    p_init.add_argument("--force", action="store_true", help="Overwrite existing config files")

    p_user = subparsers.add_parser("user", help="Manage Gateway users and node permissions")
    user_sub = p_user.add_subparsers(dest="user_cmd", required=True)
    build_user_parser(user_sub)

    args = parser.parse_args(argv)
    server_dir = Path(__file__).resolve().parent

    if args.command == "init":
        gw_path = Path(args.gateway_config)
        if not gw_path.is_absolute():
            gw_path = (server_dir / gw_path).resolve()
        ag_path = Path(args.agent_config)
        if not ag_path.is_absolute():
            ag_path = (server_dir / ag_path).resolve()
        wrote_gw, wrote_ag = init_configs(
            gateway_config_path=gw_path,
            agent_config_path=ag_path,
            node_id=args.node_id,
            node_name=args.node_name,
            agent_url=args.agent_url,
            host=args.host,
            cookie_secure=args.cookie_secure,
            force=args.force,
        )
        print(f"gateway_config: {'created' if wrote_gw else 'exists'} -> {gw_path}")
        print(f"agent_config: {'created' if wrote_ag else 'exists'} -> {ag_path}")
        if wrote_gw and not args.cookie_secure:
            print(
                "NOTE: cookie_secure=false (local HTTP mode). "
                "For remote HTTPS / reverse-proxy deployments, pass --cookie-secure or set cookie_secure=true."
            )
        return 0

    if args.command == "user":
        return run_user_command(args)

    if args.command == "gateway":
        cfg_path = Path(args.config)
        if not cfg_path.is_absolute():
            cfg_path = (server_dir / cfg_path).resolve()
        cfg = load_gateway_config(cfg_path)
        if args.host:
            cfg = cfg.model_copy(update={"host": args.host})
        if args.port:
            cfg = cfg.model_copy(update={"port": args.port})
        app = create_gateway_app(cfg)
        uvicorn.run(app, host=cfg.host, port=cfg.port)
        return 0

    if args.command == "agent":
        cfg_path = Path(args.config)
        if not cfg_path.is_absolute():
            cfg_path = (server_dir / cfg_path).resolve()
        cfg = load_agent_config(cfg_path)
        updates: dict[str, object] = {}
        if args.platform:
            updates["platform"] = args.platform
        if args.engine:
            updates["engine"] = args.engine
        if args.host:
            updates["host"] = args.host
        if args.port:
            updates["port"] = args.port
        if updates:
            cfg = cfg.model_copy(update=updates)
        app = create_agent_app(cfg)
        uvicorn.run(app, host=cfg.host, port=cfg.port)
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main())
