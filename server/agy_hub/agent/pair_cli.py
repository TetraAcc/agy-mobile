"""Node auto-discovery and 6-digit one-time pairing helpers for AGY Node Agent."""

from __future__ import annotations

import argparse
import ipaddress
import json
import os
import re
import socket
import sys
from pathlib import Path
from typing import Any

import httpx


def default_appdata_config_path() -> Path:
    """Return the canonical per-user persistent config path for packaged/unbundled agents."""
    if sys.platform == "win32":
        appdata = os.environ.get("APPDATA", "").strip()
        if appdata:
            return Path(appdata) / "TetraSync" / "agent_config.json"
        return Path.home() / "AppData" / "Roaming" / "TetraSync" / "agent_config.json"
    return Path.home() / ".config" / "tetrasync" / "agent_config.json"


def _is_tailscale_ipv4(ip_obj: ipaddress.IPv4Address) -> bool:
    cgnat = ipaddress.ip_network("100.64.0.0/10")
    return ip_obj in cgnat


def _collect_local_ipv4_addresses() -> list[str]:
    ips: list[str] = []
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            addr = str(info[4][0]).strip()
            if addr and addr not in ips:
                ips.append(addr)
    except OSError:
        pass
    try:
        # UDP connect probe (does not transmit any packet) to find primary outbound interface
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("100.100.100.100", 80))
            local_ip = s.getsockname()[0]
            if local_ip and local_ip not in ips:
                ips.append(local_ip)
    except OSError:
        pass
    return ips


def detect_preferred_advertise_ip() -> str:
    """Prefer Tailscale 100.64.0.0/10 IPv4, then private LAN IPv4, else 127.0.0.1."""
    candidates = _collect_local_ipv4_addresses()
    parsed: list[tuple[ipaddress.IPv4Address, str]] = []
    for raw in candidates:
        try:
            obj = ipaddress.ip_address(raw)
        except ValueError:
            continue
        if isinstance(obj, ipaddress.IPv4Address) and not obj.is_loopback and not obj.is_link_local:
            parsed.append((obj, raw))

    for obj, raw in parsed:
        if _is_tailscale_ipv4(obj):
            return raw
    for obj, raw in parsed:
        if obj.is_private:
            return raw
    if parsed:
        return parsed[0][1]
    return "127.0.0.1"


def sanitize_node_id(raw: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_-]+", "_", (raw or "").strip().lower()).strip("_-")
    if not cleaned:
        return "node_1"
    if not cleaned[0].isalnum():
        cleaned = f"n_{cleaned}"
    return cleaned[:48]


def write_agent_config_file(
    path: Path,
    *,
    internal_secret: str,
    host: str | None = None,
    port: int = 8765,
    extra: dict[str, Any] | None = None,
) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    existing: dict[str, Any] = {}
    if path.is_file():
        try:
            loaded = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                existing = loaded
        except Exception:
            existing = {}

    bind_host = host or existing.get("host") or detect_preferred_advertise_ip()
    if bind_host == "127.0.0.1" and existing.get("host") not in (None, "", "127.0.0.1"):
        bind_host = str(existing["host"])

    payload: dict[str, Any] = {
        **existing,
        "platform": existing.get("platform", "auto"),
        "engine": existing.get("engine", "auto"),
        "host": bind_host,
        "port": int(existing.get("port", port) or port),
        "internal_secret": internal_secret,
    }
    if extra:
        payload.update(extra)

    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    os.replace(tmp, path)
    return path


def redeem_pair_code(
    *,
    gateway_url: str,
    code: str,
    node_id: str | None = None,
    name: str | None = None,
    advertise_ip: str | None = None,
    port: int = 8765,
    output_path: Path | None = None,
    timeout: float = 15.0,
) -> dict[str, Any]:
    gw = gateway_url.strip().rstrip("/")
    if not gw.startswith(("http://", "https://")):
        gw = f"http://{gw}"
    hostname = socket.gethostname() or "node"
    clean_nid = sanitize_node_id(node_id or hostname)
    clean_name = (name or hostname).strip()[:64] or clean_nid
    ip = (advertise_ip or detect_preferred_advertise_ip()).strip()
    base_url = f"http://{ip}:{port}"

    resp = httpx.post(
        f"{gw}/api/v2/pair/redeem",
        json={
            "code": code.strip(),
            "node_id": clean_nid,
            "name": clean_name,
            "base_url": base_url,
        },
        timeout=timeout,
    )
    if resp.status_code >= 400:
        detail = ""
        try:
            detail = str(resp.json().get("detail") or resp.text)
        except Exception:
            detail = resp.text
        raise RuntimeError(f"配对失败 (HTTP {resp.status_code}): {detail}")

    data = resp.json()
    secret = str(data.get("internal_secret") or "").strip()
    if len(secret) < 24:
        raise RuntimeError("网关返回的 internal_secret 无效")

    target_path = (output_path or default_appdata_config_path()).resolve()
    write_agent_config_file(
        target_path,
        internal_secret=secret,
        host=ip,
        port=port,
    )
    return {**data, "config_path": str(target_path), "host": ip, "port": port}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Pair this host as a TetraSync Node Agent using a 6-digit code")
    parser.add_argument("--gateway", required=True, help="Gateway URL, e.g. https://hub.example.com")
    parser.add_argument("--code", required=True, help="6-digit pairing code generated by admin")
    parser.add_argument("--node-id", default="", help="Optional node_id (default: sanitized hostname)")
    parser.add_argument("--name", default="", help="Optional display name (default: hostname)")
    parser.add_argument("--ip", default="", help="Optional bind/advertise IP (default: auto-detect Tailscale/LAN IP)")
    parser.add_argument("--port", type=int, default=8765, help="Agent port (default: 8765)")
    parser.add_argument("--output", default="", help="Config output path (default: OS app config path)")
    args = parser.parse_args(argv)

    out = Path(args.output).expanduser() if args.output.strip() else None
    try:
        res = redeem_pair_code(
            gateway_url=args.gateway,
            code=args.code,
            node_id=args.node_id or None,
            name=args.name or None,
            advertise_ip=args.ip or None,
            port=args.port,
            output_path=out,
        )
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    print(
        f"Paired node '{res['node_id']}' ({res['base_url']}) successfully.\n"
        f"Config written to: {res['config_path']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
