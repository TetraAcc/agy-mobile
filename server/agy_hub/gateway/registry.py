"""Node registry health probing and tenant-scoped status filtering."""

from __future__ import annotations

import asyncio
import logging
import re
import time
from typing import Any

import httpx

from agy_hub.common.schemas import NodeStatus, UserProfile
from agy_hub.gateway.config import NodeConfig

logger = logging.getLogger(__name__)
_SEMVER_RE = re.compile(r"(\d+)\.(\d+)\.(\d+)")


def _parse_semver_tuple(raw: str) -> tuple[int, int, int]:
    m = _SEMVER_RE.search(raw or "")
    if not m:
        return (0, 0, 0)
    return (int(m.group(1)), int(m.group(2)), int(m.group(3)))


class NodeRegistryManager:
    """Probes registered Node Agents and tracks online / engine_alive status."""

    def __init__(
        self,
        nodes: dict[str, NodeConfig],
        http_client: httpx.AsyncClient,
        probe_interval_seconds: float = 5.0,
    ) -> None:
        self.nodes = nodes
        self.http_client = http_client
        self.probe_interval_seconds = probe_interval_seconds
        self._cache: dict[str, dict[str, Any]] = {
            nid: {
                "online": False,
                "engine_alive": False,
                "last_seen": 0.0,
                "version": "",
                "engine": "",
                "os": "",
                "engine_status": "",
                "engine_message": "",
            }
            for nid in nodes
        }
        self._task: asyncio.Task[None] | None = None
        self._bg_probe_task: asyncio.Task[None] | None = None
        self.has_initial_probe: bool = False
        self.last_probe_at: float = 0.0

    def upsert_node(self, node_id: str, node_cfg: NodeConfig) -> None:
        self.nodes[node_id] = node_cfg
        self._cache.setdefault(
            node_id,
            {
                "online": False,
                "engine_alive": False,
                "last_seen": 0.0,
                "version": "",
                "engine": "",
                "os": "",
                "engine_status": "",
                "engine_message": "",
            },
        )

    def remove_node(self, node_id: str) -> bool:
        existed = node_id in self.nodes
        self.nodes.pop(node_id, None)
        self._cache.pop(node_id, None)
        return existed

    async def probe_node(self, node_id: str) -> dict[str, Any]:
        cfg = self.nodes.get(node_id)
        if not cfg:
            return {
                "online": False,
                "engine_alive": False,
                "last_seen": 0.0,
                "version": "",
                "engine": "",
                "os": "",
                "engine_status": "",
                "engine_message": "",
            }
        now = time.time()
        probe_timeout = httpx.Timeout(
            connect=min(1.5, cfg.health_timeout_seconds),
            read=cfg.health_timeout_seconds,
            write=cfg.health_timeout_seconds,
            pool=1.0,
        )
        try:
            resp = await self.http_client.get(
                f"{cfg.base_url}/internal/health",
                timeout=probe_timeout,
            )
            if resp.status_code == 200:
                data = resp.json()
                entry = {
                    "online": True,
                    "engine_alive": bool(data.get("engine_alive", False)),
                    "last_seen": now,
                    "version": str(data.get("version", "") or ""),
                    "sig_version": int(data.get("sig_version") or 0),
                    "engine": str(data.get("engine", "") or ""),
                    "terminal_elevated_available": bool(data.get("terminal_elevated_available", False)),
                    "os": str(data.get("os", "") or ""),
                    "engine_status": str(data.get("engine_status", "") or ""),
                    "engine_message": str(data.get("engine_message", "") or ""),
                }
                if node_id in self.nodes:
                    self._cache[node_id] = entry
                return entry
        except Exception as exc:
            logger.debug("Probe failed for node %s (%s): %s", node_id, cfg.base_url, exc)

        prev = self._cache.get(node_id, {})
        entry = {
            "online": False,
            "engine_alive": False,
            "last_seen": float(prev.get("last_seen", 0.0)),
            "version": str(prev.get("version", "") or ""),
            "engine": str(prev.get("engine", "") or ""),
            "os": str(prev.get("os", "") or ""),
            "engine_status": "offline",
            "engine_message": "",
        }
        if node_id in self.nodes:
            self._cache[node_id] = entry
        return entry

    async def probe_all(self) -> None:
        node_ids = list(self.nodes)
        if not node_ids:
            self.has_initial_probe = True
            self.last_probe_at = time.monotonic()
            return
        await asyncio.gather(*(self.probe_node(nid) for nid in node_ids), return_exceptions=True)
        self.has_initial_probe = True
        self.last_probe_at = time.monotonic()

    def trigger_background_probe(self, min_interval: float = 2.0) -> None:
        if (time.monotonic() - self.last_probe_at) < min_interval:
            return
        if self._bg_probe_task is not None and not self._bg_probe_task.done():
            return
        self._bg_probe_task = asyncio.create_task(self.probe_all())

    def is_node_online(self, node_id: str) -> bool:
        cached = self._cache.get(node_id)
        return bool(cached and cached.get("online", False))

    def supports_v2_signature(self, node_id: str) -> bool:
        """Return True only when the target node is known to support v2 HMAC signatures.

        Defaults to False (v1) before initial probe or for legacy < 3.0.4 agents so rolling
        Gateway upgrades never break older Node Agents.
        """
        cached = self._cache.get(node_id)
        if not cached:
            return False
        try:
            if int(cached.get("sig_version") or 0) >= 2:
                return True
        except (TypeError, ValueError):
            pass
        return _parse_semver_tuple(str(cached.get("version") or "")) >= (3, 0, 4)

    def get_node_status(
        self,
        node_id: str,
        *,
        can_write: bool = True,
        can_delete: bool = True,
    ) -> NodeStatus | None:
        cfg = self.nodes.get(node_id)
        if not cfg:
            return None
        cached = self._cache.get(node_id, {})
        return NodeStatus(
            id=node_id,
            name=cfg.name,
            online=bool(cached.get("online", False)),
            engine_alive=bool(cached.get("engine_alive", False)),
            is_local=cfg.is_local,
            last_seen=float(cached.get("last_seen", 0.0)),
            version=str(cached.get("version", "") or ""),
            terminal_elevated_available=bool(cached.get("terminal_elevated_available", False)),
            can_write=can_write,
            can_delete=can_delete,
            engine=str(cached.get("engine", "") or ""),
            os=str(cached.get("os", "") or ""),
            engine_status=str(cached.get("engine_status", "") or ""),
            engine_message=str(cached.get("engine_message", "") or ""),
        )

    def get_visible_nodes(self, user: UserProfile) -> list[NodeStatus]:
        visible: list[NodeStatus] = []
        for node_id, grant in user.node_permissions.items():
            item = self.get_node_status(
                node_id,
                can_write=grant.can_write,
                can_delete=grant.can_delete,
            )
            if item is not None:
                visible.append(item)
        return visible

    def get_all_nodes(self) -> list[NodeStatus]:
        all_nodes: list[NodeStatus] = []
        for node_id in list(self.nodes):
            item = self.get_node_status(node_id, can_write=True, can_delete=True)
            if item is not None:
                all_nodes.append(item)
        return all_nodes

    def start(self) -> None:
        if self._task is None or self._task.done():
            self._task = asyncio.create_task(self._monitor_loop())

    async def stop(self) -> None:
        for task_attr in ("_task", "_bg_probe_task"):
            task = getattr(self, task_attr, None)
            if task and not task.done():
                task.cancel()
                try:
                    await task
                except asyncio.CancelledError:
                    pass
            setattr(self, task_attr, None)

    async def _monitor_loop(self) -> None:
        while True:
            try:
                await self.probe_all()
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                logger.warning("Node monitor loop error: %s", exc)
            await asyncio.sleep(self.probe_interval_seconds)
