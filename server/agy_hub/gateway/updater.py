"""Controlled self-update and idle auto-update service for AGY Remote Hub Gateway."""

from __future__ import annotations

import asyncio
import hashlib
import hmac
import os
import re
import shutil
import tarfile
import tempfile
import time
from collections.abc import Callable
from pathlib import Path

import httpx

from agy_hub import __version__
from agy_hub.common.schemas import (
    GatewayAutoUpdateConfigRequest,
    GatewayUpdateApplyResponse,
    GatewayUpdateStatusResponse,
)
from agy_hub.common.security import sign_internal_request
from agy_hub.gateway.config import GatewayConfig, persist_gateway_update_settings
from agy_hub.gateway.registry import NodeRegistryManager

_SEMVER_RE = re.compile(r"(\d+)")
_RELEASE_CACHE_TTL = 300.0
_DEFAULT_POLL_INTERVAL = 30.0


def _parse_semver(raw: str) -> tuple[int, ...]:
    cleaned = (raw or "").strip().lstrip("vV").split("+", 1)[0].split("-", 1)[0]
    nums = [int(m.group(1)) for m in _SEMVER_RE.finditer(cleaned)]
    return tuple(nums) if nums else (0,)


def _is_newer_version(latest: str, current: str) -> bool:
    a = list(_parse_semver(latest))
    b = list(_parse_semver(current))
    width = max(len(a), len(b), 3)
    a.extend([0] * (width - len(a)))
    b.extend([0] * (width - len(b)))
    return tuple(a) > tuple(b)


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as handle:
        while True:
            chunk = handle.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest().lower()


def _parse_checksum_for_asset(text: str, asset_name: str) -> str:
    target = asset_name.strip().lower()
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        digest = parts[0].strip().lower()
        name = parts[-1].lstrip("*").strip().lower()
        if name == target and len(digest) == 64 and all(c in "0123456789abcdef" for c in digest):
            return digest
    return ""


_MAX_TAR_MEMBERS = 20000
_MAX_TAR_TOTAL_BYTES = 512 * 1024 * 1024


def _is_safe_tar_member(member: tarfile.TarInfo) -> bool:
    if not (member.isfile() or member.isdir()):
        return False
    if member.issym() or member.islnk() or member.isdev() or member.isfifo():
        return False
    if member.size < 0 or member.size > _MAX_TAR_TOTAL_BYTES:
        return False
    name = member.name.replace("\\", "/")
    if not name or name.startswith("/") or re.match(r"^[a-zA-Z]:", name):
        return False
    parts = [p for p in name.split("/") if p]
    if ".." in parts:
        return False
    return True


def _is_protected_server_rel(rel_posix: str, dest_path: Path) -> bool:
    norm = rel_posix.strip("/").replace("\\", "/")
    low = norm.lower()
    if norm == "server.py":
        return True
    if low.startswith("agy_hub/im_bridge/") or low == "agy_hub/im_bridge":
        return True
    if low.startswith(".venv/") or low == ".venv":
        return True
    if low.endswith("_config.json") or ".db" in Path(low).name:
        return True
    return False


class GatewayUpdater:
    """Checks GitHub Releases for gateway bundles, verifies SHA256, applies atomically, and optionally auto-updates when idle."""

    def __init__(
        self,
        *,
        config: GatewayConfig,
        registry: NodeRegistryManager,
        http_client: httpx.AsyncClient,
        server_dir: Path,
        web_dir: Path | None,
        release_http_client: httpx.AsyncClient | None = None,
        restart_callback: Callable[[], None] | None = None,
        poll_interval_seconds: float = _DEFAULT_POLL_INTERVAL,
    ) -> None:
        self.config = config
        self.registry = registry
        self.http_client = http_client
        self.server_dir = Path(server_dir).resolve()
        self.web_dir = Path(web_dir).resolve() if web_dir is not None else None
        self.release_http_client = release_http_client
        self.restart_callback = restart_callback
        self.poll_interval_seconds = max(1.0, float(poll_interval_seconds))

        self._lock = asyncio.Lock()
        self._task: asyncio.Task[None] | None = None
        self._stop_event = asyncio.Event()

        self._cache_ts = 0.0
        self._last_checked_at = 0.0
        self._latest_version = __version__
        self._tag_name = f"v{__version__}"
        self._bundle_url = ""
        self._bundle_name = ""
        self._bundle_size = 0
        self._bundle_asset_id = 0
        self._checksum_url = ""
        self._checksum_asset_id = 0
        self._html_url = ""
        self._published_at = ""
        self._last_error = ""
        self._idle_since: float | None = None

    def _github_token(self) -> str:
        return (os.environ.get("AGY_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN") or "").strip()

    def _repo(self) -> str:
        return (self.config.github_repo or "TetraAcc/agy-mobile").strip().strip("/")

    async def _gh_get(
        self,
        url: str,
        *,
        headers: dict[str, str],
        timeout: float = 15.0,
        follow_redirects: bool = True,
    ) -> httpx.Response:
        if self.release_http_client is not None:
            return await self.release_http_client.get(
                url,
                headers=headers,
                timeout=timeout,
                follow_redirects=follow_redirects,
            )
        async with httpx.AsyncClient(timeout=timeout, follow_redirects=follow_redirects) as gh_client:
            return await gh_client.get(url, headers=headers)

    async def _count_running_sessions(self) -> tuple[int, bool]:
        """Return (running_count, probe_ok). probe_ok is False if any online node failed probing."""
        total = 0
        probe_ok = True
        nodes = self.registry.get_all_nodes()
        for node in nodes:
            if not node.online:
                continue
            node_cfg = self.config.nodes.get(node.id)
            if node_cfg is None:
                continue
            path = "/agent/sessions"
            headers = sign_internal_request(
                secret=self.config.internal_secret,
                method="GET",
                path=path,
                user="gateway-updater",
                permissions='{"can_write":false,"can_delete":false}',
            )
            try:
                resp = await self.http_client.get(
                    f"{node_cfg.base_url}{path}",
                    headers=headers,
                    timeout=2.5,
                )
                if resp.status_code == 200:
                    data = resp.json()
                    if isinstance(data, dict):
                        running = data.get("running_session_ids")
                        if isinstance(running, list):
                            total += len(running)
                        else:
                            probe_ok = False
                    else:
                        probe_ok = False
                else:
                    probe_ok = False
            except Exception:
                probe_ok = False
                continue
        return total, probe_ok

    def _build_status(self, running_sessions: int, *, message: str = "") -> GatewayUpdateStatusResponse:
        update_available = _is_newer_version(self._latest_version, __version__)
        can_update = bool(update_available and self._bundle_url)
        idle_seconds = 0
        if self._idle_since is not None and running_sessions == 0:
            idle_seconds = max(0, int(time.monotonic() - self._idle_since))
        resolved_msg = message
        if not resolved_msg:
            if self._last_error:
                resolved_msg = self._last_error
            elif update_available and can_update:
                if running_sessions > 0:
                    resolved_msg = f"发现新版本 v{self._latest_version}（当前有 {running_sessions} 个运行中会话）"
                else:
                    resolved_msg = f"发现新版本 v{self._latest_version}，可一键更新"
            elif update_available and not can_update:
                resolved_msg = f"发现新版本 v{self._latest_version}，但 Release 尚未包含网关更新包"
            else:
                resolved_msg = f"当前已是最新版本 v{__version__}"
        return GatewayUpdateStatusResponse(
            current_version=__version__,
            latest_version=self._latest_version,
            tag_name=self._tag_name,
            bundle_name=self._bundle_name,
            bundle_size=self._bundle_size,
            update_available=update_available,
            can_update=can_update,
            running_sessions=running_sessions,
            auto_update_enabled=bool(self.config.auto_update_enabled),
            auto_update_check_interval_seconds=int(self.config.auto_update_check_interval_seconds),
            auto_update_idle_seconds=int(self.config.auto_update_idle_seconds),
            idle_seconds=idle_seconds,
            last_checked_at=self._last_checked_at,
            html_url=self._html_url,
            published_at=self._published_at,
            message=resolved_msg,
            error=self._last_error,
        )

    async def _refresh_release_metadata(self, force: bool = False) -> None:
        now = time.monotonic()
        if not force and self._cache_ts > 0 and (now - self._cache_ts) < _RELEASE_CACHE_TTL:
            return
        repo = self._repo()
        api_url = f"https://api.github.com/repos/{repo}/releases/latest"
        headers = {
            "Accept": "application/vnd.github+json",
            "User-Agent": f"agy-remote-gateway/{__version__}",
        }
        gh_token = self._github_token()
        if gh_token:
            headers["Authorization"] = f"Bearer {gh_token}"
        try:
            resp = await self._gh_get(api_url, headers=headers, timeout=10.0)
            resp.raise_for_status()
            payload = resp.json()
            if not isinstance(payload, dict):
                raise ValueError("Invalid GitHub release JSON")

            tag_name = str(payload.get("tag_name") or "").strip()
            latest_ver = tag_name.lstrip("vV").strip() or __version__
            bundle_url = ""
            bundle_name = ""
            bundle_size = 0
            bundle_asset_id = 0
            checksum_url = ""
            checksum_asset_id = 0

            assets = payload.get("assets")
            if isinstance(assets, list):
                for asset in assets:
                    if not isinstance(asset, dict):
                        continue
                    name = str(asset.get("name") or "").strip()
                    low = name.lower()
                    dl_url = str(asset.get("browser_download_url") or "").strip()
                    if not dl_url:
                        continue
                    if low.startswith("gateway-bundle") and low.endswith(".tar.gz") and not bundle_url:
                        bundle_name = name
                        bundle_url = dl_url
                        try:
                            bundle_size = int(asset.get("size") or 0)
                        except (TypeError, ValueError):
                            bundle_size = 0
                        try:
                            bundle_asset_id = int(asset.get("id") or 0)
                        except (TypeError, ValueError):
                            bundle_asset_id = 0
                    elif low == "sha256sums-gateway.txt" and not checksum_url:
                        checksum_url = dl_url
                        try:
                            checksum_asset_id = int(asset.get("id") or 0)
                        except (TypeError, ValueError):
                            checksum_asset_id = 0

            self._latest_version = latest_ver
            self._tag_name = tag_name or f"v{latest_ver}"
            self._bundle_url = bundle_url
            self._bundle_name = bundle_name
            self._bundle_size = bundle_size
            self._bundle_asset_id = bundle_asset_id
            self._checksum_url = checksum_url
            self._checksum_asset_id = checksum_asset_id
            self._html_url = str(payload.get("html_url") or f"https://github.com/{repo}/releases").strip()
            self._published_at = str(payload.get("published_at") or "").strip()
            self._last_error = ""
            self._cache_ts = now
            self._last_checked_at = time.time()
        except Exception as exc:
            self._last_error = f"检查网关更新失败：{exc}"
            self._cache_ts = now
            self._last_checked_at = time.time()

    async def get_status(self, force: bool = False) -> GatewayUpdateStatusResponse:
        await self._refresh_release_metadata(force=force)
        running, _probe_ok = await self._count_running_sessions()
        return self._build_status(running)

    async def _download_asset(self, asset_id: int, fallback_url: str, dest: Path) -> None:
        gh_token = self._github_token()
        if gh_token and asset_id > 0:
            url = f"https://api.github.com/repos/{self._repo()}/releases/assets/{asset_id}"
            headers = {
                "Accept": "application/octet-stream",
                "Authorization": f"Bearer {gh_token}",
                "User-Agent": f"agy-remote-gateway/{__version__}",
            }
        else:
            url = fallback_url
            headers = {"User-Agent": f"agy-remote-gateway/{__version__}"}

        async def _stream_to_file(client: httpx.AsyncClient) -> None:
            async with client.stream(
                "GET",
                url,
                headers=headers,
                timeout=120.0,
                follow_redirects=True,
            ) as resp:
                resp.raise_for_status()
                handle = await asyncio.to_thread(open, dest, "wb")
                try:
                    async for chunk in resp.aiter_bytes(chunk_size=65536):
                        if chunk:
                            await asyncio.to_thread(handle.write, chunk)
                finally:
                    await asyncio.to_thread(handle.close)

        if self.release_http_client is not None:
            await _stream_to_file(self.release_http_client)
        else:
            async with httpx.AsyncClient(timeout=120.0, follow_redirects=True) as gh_client:
                await _stream_to_file(gh_client)

    def _extract_and_apply(self, bundle_path: Path) -> None:
        with tempfile.TemporaryDirectory(prefix="agy_gw_apply_") as staging_raw:
            staging = Path(staging_raw)
            with tarfile.open(bundle_path, "r:gz") as tf:
                members = tf.getmembers()
                if len(members) > _MAX_TAR_MEMBERS:
                    raise ValueError(f"Archive contains too many entries ({len(members)})")
                total_size = 0
                for member in members:
                    if not _is_safe_tar_member(member):
                        raise ValueError(f"Unsafe archive entry blocked: {member.name}")
                    total_size += member.size
                    if total_size > _MAX_TAR_TOTAL_BYTES:
                        raise ValueError("Archive uncompressed size exceeds safety limit")
                try:
                    tf.extractall(staging, members=members, filter="data")
                except TypeError:
                    tf.extractall(staging, members=members)

            staged_web = staging / "web"
            staged_server = staging / "server"
            staged_hub = staged_server / "agy_hub"
            if not (staged_web / "index.html").is_file() or not (staged_web / "main.dart.js").is_file():
                raise ValueError("Gateway bundle missing web/index.html or web/main.dart.js")
            if not (staged_hub / "__init__.py").is_file():
                raise ValueError("Gateway bundle missing server/agy_hub/__init__.py")

            # 1. Stage both web and agy_hub directories before swapping either live target
            target_web = self.web_dir or (self.server_dir / "web_dist")
            target_web.parent.mkdir(parents=True, exist_ok=True)
            web_new = target_web.parent / f".{target_web.name}_new"
            web_bak = target_web.parent / f".{target_web.name}_bak"
            if web_new.exists():
                shutil.rmtree(web_new)
            shutil.copytree(staged_web, web_new)

            target_hub = self.server_dir / "agy_hub"
            target_hub.parent.mkdir(parents=True, exist_ok=True)
            hub_new = self.server_dir / ".agy_hub_new"
            hub_bak = self.server_dir / ".agy_hub_bak"
            if hub_new.exists():
                shutil.rmtree(hub_new)
            hub_new.mkdir(parents=True, exist_ok=True)

            for src in staged_hub.rglob("*"):
                if not src.is_file():
                    continue
                rel_in_hub = src.relative_to(staged_hub)
                rel_posix = f"agy_hub/{rel_in_hub.as_posix()}"
                if _is_protected_server_rel(rel_posix, target_hub / rel_in_hub):
                    continue
                dest = hub_new / rel_in_hub
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(src, dest)

            # Preserve local protected entries inside existing agy_hub/
            if target_hub.exists():
                existing_bridge = target_hub / "im_bridge"
                if existing_bridge.exists():
                    dest_bridge = hub_new / "im_bridge"
                    if dest_bridge.exists():
                        shutil.rmtree(dest_bridge)
                    shutil.copytree(
                        existing_bridge,
                        dest_bridge,
                        symlinks=True,
                        ignore_dangling_symlinks=True,
                    )
                for src in target_hub.rglob("*"):
                    if not src.is_file():
                        continue
                    rel_in_hub = src.relative_to(target_hub)
                    if rel_in_hub.parts and rel_in_hub.parts[0].lower() == "im_bridge":
                        continue
                    fname_low = src.name.lower()
                    if fname_low.endswith("_config.json") or ".db" in fname_low:
                        dest = hub_new / rel_in_hub
                        dest.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(src, dest)

            # 2. Atomically swap web and agy_hub directories with paired rollback
            if web_bak.exists():
                shutil.rmtree(web_bak)
            if hub_bak.exists():
                shutil.rmtree(hub_bak)

            web_swapped = False
            try:
                if target_web.exists():
                    shutil.move(str(target_web), str(web_bak))
                shutil.move(str(web_new), str(target_web))
                web_swapped = True

                if target_hub.exists():
                    shutil.move(str(target_hub), str(hub_bak))
                shutil.move(str(hub_new), str(target_hub))
            except Exception:
                if hub_bak.exists():
                    if target_hub.exists():
                        shutil.rmtree(target_hub, ignore_errors=True)
                    if not target_hub.exists():
                        shutil.move(str(hub_bak), str(target_hub))
                if web_swapped:
                    if target_web.exists():
                        shutil.rmtree(target_web, ignore_errors=True)
                    if web_bak.exists() and not target_web.exists():
                        shutil.move(str(web_bak), str(target_web))
                elif web_bak.exists() and not target_web.exists():
                    shutil.move(str(web_bak), str(target_web))
                raise
            finally:
                if web_new.exists():
                    shutil.rmtree(web_new, ignore_errors=True)
                if hub_new.exists():
                    shutil.rmtree(hub_new, ignore_errors=True)

            if web_bak.exists():
                shutil.rmtree(web_bak, ignore_errors=True)
            if hub_bak.exists():
                shutil.rmtree(hub_bak, ignore_errors=True)

            staged_pyproject = staged_server / "pyproject.toml"
            if staged_pyproject.is_file():
                dest_pyproject = self.server_dir / "pyproject.toml"
                tmp_pyproject = dest_pyproject.with_suffix(".toml.tmp_gw")
                shutil.copy2(staged_pyproject, tmp_pyproject)
                os.replace(tmp_pyproject, dest_pyproject)

    def _schedule_restart(self) -> None:
        if self.restart_callback is not None:
            self.restart_callback()
            return
        try:
            loop = asyncio.get_running_loop()
            if os.name != "nt":
                import signal

                def _graceful_stop() -> None:
                    try:
                        os.kill(os.getpid(), signal.SIGTERM)
                    except OSError:
                        os._exit(0)

                loop.call_later(1.0, _graceful_stop)
                loop.call_later(8.0, os._exit, 0)
            else:
                loop.call_later(1.0, os._exit, 0)
        except RuntimeError:
            pass

    async def apply_update(self, force: bool = False) -> GatewayUpdateApplyResponse:
        async with self._lock:
            status = await self.get_status(force=True)
            if status.error:
                return GatewayUpdateApplyResponse(
                    ok=False,
                    from_version=__version__,
                    to_version=status.latest_version,
                    message=status.error,
                )
            if not status.update_available:
                return GatewayUpdateApplyResponse(
                    ok=True,
                    updated=False,
                    from_version=__version__,
                    to_version=status.latest_version,
                    message=f"当前已是最新版本 v{__version__}",
                )
            if not status.can_update or not self._bundle_url:
                return GatewayUpdateApplyResponse(
                    ok=False,
                    from_version=__version__,
                    to_version=status.latest_version,
                    message="未找到网关更新包（gateway-bundle*.tar.gz）",
                )
            if status.running_sessions > 0 and not force:
                return GatewayUpdateApplyResponse(
                    ok=False,
                    from_version=__version__,
                    to_version=status.latest_version,
                    message=f"当前有 {status.running_sessions} 个运行中会话，已阻止自动重启（可确认后强制更新）",
                )

            with tempfile.TemporaryDirectory(prefix="agy_gw_dl_") as dl_dir:
                bundle_path = Path(dl_dir) / (self._bundle_name or "gateway-bundle.tar.gz")
                try:
                    if not self._checksum_url:
                        return GatewayUpdateApplyResponse(
                            ok=False,
                            from_version=__version__,
                            to_version=status.latest_version,
                            message="Release 缺少 SHA256SUMS-gateway.txt 校验文件，已中止更新",
                        )
                    await self._download_asset(self._bundle_asset_id, self._bundle_url, bundle_path)
                    checksum_path = Path(dl_dir) / "SHA256SUMS-gateway.txt"
                    await self._download_asset(self._checksum_asset_id, self._checksum_url, checksum_path)
                    expected = _parse_checksum_for_asset(
                        checksum_path.read_text(encoding="utf-8", errors="replace"),
                        self._bundle_name,
                    )
                    if not expected:
                        return GatewayUpdateApplyResponse(
                            ok=False,
                            from_version=__version__,
                            to_version=status.latest_version,
                            message="SHA256SUMS-gateway.txt 缺少对应更新包校验条目，已中止更新",
                        )
                    actual = await asyncio.to_thread(_sha256_file, bundle_path)
                    if not hmac.compare_digest(actual, expected):
                        return GatewayUpdateApplyResponse(
                            ok=False,
                            from_version=__version__,
                            to_version=status.latest_version,
                            message="网关更新包 SHA256 校验失败，已中止更新",
                        )
                    await asyncio.to_thread(self._extract_and_apply, bundle_path)
                except Exception as exc:
                    return GatewayUpdateApplyResponse(
                        ok=False,
                        from_version=__version__,
                        to_version=status.latest_version,
                        message=f"网关更新失败：{exc}",
                    )

            self._idle_since = None
            self._schedule_restart()
            return GatewayUpdateApplyResponse(
                ok=True,
                updated=True,
                restarting=True,
                from_version=__version__,
                to_version=status.latest_version,
                message=f"网关已更新至 v{status.latest_version}，正在重启生效",
            )

    async def update_auto_config(self, payload: GatewayAutoUpdateConfigRequest) -> GatewayUpdateStatusResponse:
        updates: dict[str, object] = {
            "auto_update_enabled": bool(payload.auto_update_enabled),
        }
        self.config.auto_update_enabled = bool(payload.auto_update_enabled)
        if payload.auto_update_check_interval_seconds is not None:
            self.config.auto_update_check_interval_seconds = int(payload.auto_update_check_interval_seconds)
            updates["auto_update_check_interval_seconds"] = self.config.auto_update_check_interval_seconds
        if payload.auto_update_idle_seconds is not None:
            self.config.auto_update_idle_seconds = int(payload.auto_update_idle_seconds)
            updates["auto_update_idle_seconds"] = self.config.auto_update_idle_seconds
        if not self.config.auto_update_enabled:
            self._idle_since = None
        await asyncio.to_thread(persist_gateway_update_settings, self.config, updates)
        running, _probe_ok = await self._count_running_sessions()
        return self._build_status(running)

    async def tick_auto_update(self, now: float | None = None) -> bool:
        """Single idle-update evaluation step. Returns True when an update was applied."""
        if not self.config.auto_update_enabled:
            self._idle_since = None
            return False
        ts = time.monotonic() if now is None else now
        fail_until = getattr(self, "_auto_retry_after", 0.0)
        if fail_until > ts:
            return False
        if self._cache_ts <= 0 or (ts - self._cache_ts) >= float(self.config.auto_update_check_interval_seconds):
            await self._refresh_release_metadata(force=True)
        update_available = _is_newer_version(self._latest_version, __version__)
        if not update_available or not self._bundle_url:
            self._idle_since = None
            return False
        running, probe_ok = await self._count_running_sessions()
        # Fail-safe: if any online node failed probing, treat cluster as busy and never auto-restart.
        if not probe_ok or running > 0:
            self._idle_since = None
            return False
        if self._idle_since is None:
            self._idle_since = ts
            return False
        if (ts - self._idle_since) >= float(self.config.auto_update_idle_seconds):
            res = await self.apply_update(force=False)
            if not (res.ok and res.updated):
                self._idle_since = None
                backoff = max(300.0, float(self.config.auto_update_check_interval_seconds))
                self._auto_retry_after = ts + backoff
                return False
            self._auto_retry_after = 0.0
            return True
        return False

    async def _loop(self) -> None:
        while not self._stop_event.is_set():
            try:
                await asyncio.wait_for(self._stop_event.wait(), timeout=self.poll_interval_seconds)
                break
            except TimeoutError:
                pass
            try:
                await self.tick_auto_update()
            except Exception:
                continue

    def start(self) -> None:
        if self._task is not None and not self._task.done():
            return
        self._stop_event.clear()
        self._task = asyncio.create_task(self._loop(), name="gateway-auto-updater")

    async def stop(self) -> None:
        self._stop_event.set()
        if self._task is not None:
            try:
                await asyncio.wait_for(self._task, timeout=2.0)
            except Exception:
                self._task.cancel()
            self._task = None
