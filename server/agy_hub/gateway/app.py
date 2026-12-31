"""FastAPI Edge Gateway application assembly."""

from __future__ import annotations

import asyncio
import gzip
import hashlib
import hmac
import json
import mimetypes
import os
import re
import secrets
import tempfile
import threading
import time
import urllib.parse
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any

import httpx
from fastapi import Body, Depends, FastAPI, HTTPException, Query, Request, Response, WebSocket, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse, RedirectResponse

from agy_hub import __version__
from agy_hub.common.extensions import GatewayExtensionsConfig
from agy_hub.common.schemas import (
    AdminNodeMutateResponse,
    AdminNodePairRequest,
    AdminNodeUpsertRequest,
    AdminPairCodeCreateRequest,
    AdminPairCodeResponse,
    AdminResetPasswordRequest,
    AppReleaseResponse,
    BootstrapAdminRequest,
    BootstrapStatusResponse,
    ChangeMyPasswordRequest,
    DownloadTicketRequest,
    DownloadTicketResponse,
    GatewayAutoUpdateConfigRequest,
    GatewayUpdateApplyRequest,
    GatewayUpdateApplyResponse,
    GatewayUpdateStatusResponse,
    LoginRequest,
    LoginResponse,
    NodeFileTransferRequest,
    NodeFileTransferResponse,
    NodePairBootstrapResponse,
    NodePairRedeemRequest,
    NodePowerStatusResponse,
    NodeRenameRequest,
    NodesResponse,
    RefreshRequest,
    UpdateMyProfileRequest,
    UserCreateRequest,
    UserPermissionGrant,
    UserPermissionsUpdateRequest,
    UserProfile,
    WidgetSummaryRequest,
    WidgetSummaryResponse,
)
from agy_hub.common.security import issue_file_ticket, sign_internal_request, verify_file_ticket, verify_password
from agy_hub.gateway.auth import REFRESH_COOKIE_NAME, AuthService
from agy_hub.gateway.widget import build_widget_summary
from agy_hub.gateway.config import (
    GatewayConfig,
    NodeConfig,
    normalize_discord_webhook_url,
    persist_gateway_extensions,
    persist_gateway_nodes,
    persist_gateway_notification_settings,
    resolve_web_dir,
)
from agy_hub.gateway.db import HubDatabase
from agy_hub.gateway.notifier import DiscordNotificationMonitor
from agy_hub.gateway.proxy import proxy_http_to_node, proxy_ws_to_node
from agy_hub.gateway.registry import NodeRegistryManager
from agy_hub.gateway.updater import GatewayUpdater, _parse_checksum_for_asset

_NO_CACHE_FILES = {
    "index.html",
    "flutter_bootstrap.js",
    "manifest.json",
    "version.json",
    "flutter_service_worker.js",
    "FontManifest.json",
    "AssetManifest.bin.json",
    "AssetManifest.bin",
    "favicon.png",
    "apple-touch-icon.png",
}
_NO_CACHE_CONTROL = "no-cache, no-store, must-revalidate, max-age=0"
_VERSIONED_FONT_RE = re.compile(r"^assets/fonts/v_[0-9a-f]{12}/MaterialIcons-Regular\.otf$")
_MATERIAL_FONT_REL = "assets/fonts/MaterialIcons-Regular.otf"
_SAFE_FONT_NAME_RE = re.compile(r"^[a-zA-Z0-9._-]+\.(?:ttf|otf)$")


_LOOPBACK_HOSTS = {"127.0.0.1", "::1", "localhost"}


def _resolve_client_ip(request: Request) -> str:
    """Resolve client IP, trusting Cloudflare/proxy headers only behind a local reverse proxy."""
    peer_ip = request.client.host if request.client else "unknown"
    if peer_ip in _LOOPBACK_HOSTS:
        cf_ip = request.headers.get("cf-connecting-ip", "").strip()
        if cf_ip:
            return cf_ip
        xff = request.headers.get("x-forwarded-for", "").strip()
        if xff:
            first_ip = xff.split(",", 1)[0].strip()
            if first_ip:
                return first_ip
    return peer_ip


class _StaticFileVersioner:
    """Computes and caches a short content digest for a static build/web file."""

    def __init__(self, web_dir: Path, rel_path: str) -> None:
        self._target = web_dir / rel_path
        self._cached_stat: tuple[int, int] | None = None
        self._cached_ver: str = ""

    def get_version(self) -> str:
        target = self._target
        try:
            st = target.stat()
        except OSError:
            self._cached_stat = None
            self._cached_ver = ""
            return ""
        sig = (st.st_size, st.st_mtime_ns)
        if sig == self._cached_stat and self._cached_ver:
            return self._cached_ver
        h = hashlib.sha256()
        with open(target, "rb") as f:
            while True:
                chunk = f.read(65536)
                if not chunk:
                    break
                h.update(chunk)
        self._cached_stat = sig
        self._cached_ver = h.hexdigest()[:12]
        return self._cached_ver


def create_gateway_app(
    config: GatewayConfig,
    db: HubDatabase | None = None,
    http_client: httpx.AsyncClient | None = None,
    ws_connector: Any = None,
    enable_monitor: bool = True,
    release_http_client: httpx.AsyncClient | None = None,
) -> FastAPI:
    owned_db = db is None
    hub_db = db or HubDatabase(config.db_path)
    owned_client = http_client is None
    client = http_client or httpx.AsyncClient(
        timeout=httpx.Timeout(connect=10.0, read=120.0, write=60.0, pool=10.0),
    )
    auth_service = AuthService(hub_db, config)
    registry = NodeRegistryManager(
        config.nodes,
        http_client=client,
        probe_interval_seconds=config.probe_interval_seconds,
    )
    notifier = DiscordNotificationMonitor(
        config=config,
        registry=registry,
        http_client=client,
    )

    server_dir = Path(__file__).resolve().parents[2]
    web_dir = resolve_web_dir(config.web_dir, server_dir)
    gateway_updater = GatewayUpdater(
        config=config,
        registry=registry,
        http_client=client,
        server_dir=server_dir,
        web_dir=web_dir,
        release_http_client=release_http_client,
    )

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        if enable_monitor:
            await registry.probe_all()
            registry.start()
            if notifier.is_enabled:
                notifier.start()
            gateway_updater.start()
        try:
            yield
        finally:
            await gateway_updater.stop()
            await notifier.stop()
            await registry.stop()
            if owned_client:
                await client.aclose()
            if owned_db:
                hub_db.close()

    app = FastAPI(title="AGY Remote Hub Gateway", version=__version__, lifespan=lifespan)

    @app.middleware("http")
    async def _security_headers_middleware(request: Request, call_next: Any) -> Response:
        resp = await call_next(request)
        resp.headers.setdefault("X-Content-Type-Options", "nosniff")
        resp.headers.setdefault("Referrer-Policy", "no-referrer")
        # Allow same-origin iframe previews for /api/v2/nodes/*/media & files/download while blocking clickjacking elsewhere.
        req_path = request.url.path
        if "/media" in req_path or "/files/download" in req_path:
            resp.headers.setdefault("X-Frame-Options", "SAMEORIGIN")
        else:
            resp.headers.setdefault("X-Frame-Options", "DENY")
        return resp

    if config.allowed_origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=config.allowed_origins,
            allow_credentials=True,
            allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
            allow_headers=["Authorization", "Content-Type"],
        )

    def get_current_user(request: Request) -> UserProfile:
        return auth_service.authenticate_http(request)

    def require_admin(user: UserProfile = Depends(get_current_user)) -> UserProfile:
        if user.role != "admin":
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Admin privilege required")
        return user

    @app.get("/api/v2/health")
    async def health() -> dict[str, Any]:
        return {"status": "healthy", "service": "gateway", "version": __version__}

    _release_cache: dict[str, Any] = {
        "ts": 0.0,
        "data": None,
        "apk_asset_id": 0,
        "windows_asset_id": 0,
        "apk_direct_url": "",
        "windows_direct_url": "",
    }
    _release_cache_ttl = 600.0
    _apk_sig_ttl_seconds = 43200
    _max_release_asset_bytes = 512 * 1024 * 1024
    _safe_host_re = re.compile(r"^[A-Za-z0-9.\-:\[\]]+$")
    _cache_base = (
        Path(tempfile.gettempdir()) / f"tetrasync_gw_cache_{secrets.token_hex(6)}"
        if hub_db.db_path == ":memory:"
        else Path(hub_db.db_path).resolve().parent
    )
    release_cache_dir = _cache_base / "release_cache"
    if release_cache_dir.is_dir():
        for _orphan_tmp in release_cache_dir.glob(".*.tmp"):
            try:
                _orphan_tmp.unlink(missing_ok=True)
            except OSError:
                pass
    _asset_download_locks: dict[tuple[str, int], asyncio.Lock] = {}

    def _sign_asset_download(kind: str, asset_id: int, exp: int) -> str:
        msg = f"{kind}:{asset_id}:{exp}".encode("utf-8")
        return hmac.new(config.signing_secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()

    def _verify_asset_download(kind: str, asset_id: int, exp: int, sig: str) -> bool:
        expected = _sign_asset_download(kind, asset_id, exp)
        return hmac.compare_digest(expected, sig.strip().lower())

    def _resolve_external_base_url(request: Request) -> str:
        fwd_host = (request.headers.get("x-forwarded-host") or request.headers.get("host") or "").split(",")[0].strip()
        fwd_proto = (request.headers.get("x-forwarded-proto") or "").split(",")[0].strip().lower()
        if fwd_host and _safe_host_re.match(fwd_host):
            scheme = fwd_proto if fwd_proto in ("http", "https") else (request.url.scheme or "https")
            return f"{scheme}://{fwd_host}".rstrip("/")
        pub = (config.public_base_url or "").strip().rstrip("/")
        if pub:
            return pub
        return str(request.base_url).rstrip("/")

    def _decorate_release_for_request(
        request: Request,
        info: AppReleaseResponse,
        apk_asset_id: int,
        windows_asset_id: int,
    ) -> AppReleaseResponse:
        updates: dict[str, Any] = {}
        base = _resolve_external_base_url(request)
        if apk_asset_id > 0:
            exp = int(time.time()) + _apk_sig_ttl_seconds
            sig = _sign_asset_download("apk", apk_asset_id, exp)
            updates["apk_url"] = f"{base}/api/v2/app/latest/apk?asset_id={apk_asset_id}&exp={exp}&sig={sig}"
        if windows_asset_id > 0:
            exp = int(time.time()) + _apk_sig_ttl_seconds
            sig = _sign_asset_download("win", windows_asset_id, exp)
            updates["windows_url"] = f"{base}/api/v2/app/latest/windows?asset_id={windows_asset_id}&exp={exp}&sig={sig}"
        return info.model_copy(update=updates) if updates else info

    @app.get("/api/v2/app/latest", response_model=AppReleaseResponse)
    async def get_latest_app_release(
        request: Request,
        force: bool = Query(default=False),
        _user: UserProfile = Depends(get_current_user),
    ) -> AppReleaseResponse:
        now = time.monotonic()
        gh_token = (os.environ.get("AGY_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN") or "").strip()
        cached_data = _release_cache.get("data")
        cached_apk_id = int(_release_cache.get("apk_asset_id") or 0)
        cached_win_id = int(_release_cache.get("windows_asset_id") or 0)
        if not force and isinstance(cached_data, AppReleaseResponse) and (now - float(_release_cache.get("ts", 0.0))) < _release_cache_ttl:
            return _decorate_release_for_request(request, cached_data, cached_apk_id, cached_win_id)

        repo = (config.github_repo or "TetraAcc/agy-mobile").strip().strip("/")
        api_url = f"https://api.github.com/repos/{repo}/releases/latest"
        headers = {
            "Accept": "application/vnd.github+json",
            "User-Agent": f"agy-remote-gateway/{__version__}",
        }
        if gh_token:
            headers["Authorization"] = f"Bearer {gh_token}"
        try:
            if release_http_client is not None:
                resp = await release_http_client.get(api_url, headers=headers, timeout=6.0)
            else:
                async with httpx.AsyncClient(timeout=6.0, follow_redirects=True) as gh_client:
                    resp = await gh_client.get(api_url, headers=headers)
            resp.raise_for_status()
            payload = resp.json()
            if not isinstance(payload, dict):
                raise ValueError("Invalid GitHub release JSON")

            tag_name = str(payload.get("tag_name") or "").strip()
            latest_ver = tag_name.lstrip("vV").strip()
            apk_url = ""
            apk_name = ""
            apk_size = 0
            apk_asset_id = 0
            apk_checksum_asset: tuple[int, str] | None = None
            windows_url = ""
            windows_name = ""
            windows_size = 0
            windows_asset_id = 0
            win_checksum_asset: tuple[int, str] | None = None
            generic_checksum_asset: tuple[int, str] | None = None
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
                    try:
                        asset_id_val = int(asset.get("id") or 0)
                    except (TypeError, ValueError):
                        asset_id_val = 0
                    if low.endswith(".apk") and not apk_url:
                        apk_name = name
                        apk_url = dl_url
                        try:
                            apk_size = int(asset.get("size") or 0)
                        except (TypeError, ValueError):
                            apk_size = 0
                        apk_asset_id = asset_id_val
                    elif low.endswith(".zip") and "windows" in low and not windows_url:
                        windows_name = name
                        windows_url = dl_url
                        try:
                            windows_size = int(asset.get("size") or 0)
                        except (TypeError, ValueError):
                            windows_size = 0
                        windows_asset_id = asset_id_val
                    elif low == "sha256sums-android.txt":
                        apk_checksum_asset = (asset_id_val, dl_url)
                    elif low == "sha256sums-windows.txt":
                        win_checksum_asset = (asset_id_val, dl_url)
                    elif low.startswith("sha256sums") and low.endswith(".txt") and generic_checksum_asset is None:
                        generic_checksum_asset = (asset_id_val, dl_url)

            async def _fetch_checksum_text(asset_ref: tuple[int, str] | None) -> str:
                if asset_ref is None:
                    return ""
                c_id, c_url = asset_ref
                if gh_token and c_id > 0:
                    fetch_url = f"https://api.github.com/repos/{repo}/releases/assets/{c_id}"
                    fetch_headers = {
                        "Accept": "application/octet-stream",
                        "Authorization": f"Bearer {gh_token}",
                        "User-Agent": f"agy-remote-gateway/{__version__}",
                    }
                else:
                    fetch_url = c_url
                    fetch_headers = {"User-Agent": f"agy-remote-gateway/{__version__}"}
                try:
                    if release_http_client is not None:
                        c_resp = await release_http_client.get(fetch_url, headers=fetch_headers, timeout=6.0, follow_redirects=True)
                    else:
                        async with httpx.AsyncClient(timeout=6.0, follow_redirects=True) as gh_client:
                            c_resp = await gh_client.get(fetch_url, headers=fetch_headers)
                    c_resp.raise_for_status()
                    return c_resp.text
                except Exception:
                    return ""

            apk_sha256 = ""
            if apk_name:
                apk_sum_text = await _fetch_checksum_text(apk_checksum_asset or generic_checksum_asset)
                if apk_sum_text:
                    apk_sha256 = _parse_checksum_for_asset(apk_sum_text, apk_name)

            windows_sha256 = ""
            if windows_name:
                win_sum_text = await _fetch_checksum_text(win_checksum_asset or generic_checksum_asset)
                if win_sum_text:
                    windows_sha256 = _parse_checksum_for_asset(win_sum_text, windows_name)

            release_notes = str(payload.get("body") or "").strip()
            if len(release_notes) > 2000:
                release_notes = release_notes[:2000] + "\n..."

            release_info = AppReleaseResponse(
                latest_version=latest_ver,
                tag_name=tag_name,
                release_name=str(payload.get("name") or tag_name).strip(),
                release_notes=release_notes,
                apk_url=apk_url,
                apk_name=apk_name,
                apk_size=apk_size,
                apk_sha256=apk_sha256,
                windows_url=windows_url,
                windows_name=windows_name,
                windows_size=windows_size,
                windows_sha256=windows_sha256,
                html_url=str(payload.get("html_url") or f"https://github.com/{repo}/releases").strip(),
                published_at=str(payload.get("published_at") or "").strip(),
                source="github",
                error="",
            )
            _release_cache["ts"] = now
            _release_cache["data"] = release_info
            _release_cache["apk_asset_id"] = apk_asset_id
            _release_cache["windows_asset_id"] = windows_asset_id
            _release_cache["apk_direct_url"] = apk_url
            _release_cache["windows_direct_url"] = windows_url
            return _decorate_release_for_request(request, release_info, apk_asset_id, windows_asset_id)
        except Exception:
            if isinstance(cached_data, AppReleaseResponse):
                return _decorate_release_for_request(request, cached_data, cached_apk_id, cached_win_id)
            return AppReleaseResponse(
                latest_version=__version__,
                tag_name=f"v{__version__}",
                release_name=f"v{__version__}",
                html_url=f"https://github.com/{repo}/releases",
                source="gateway_fallback",
                error="Failed to query latest release metadata",
            )

    def _resolve_cached_asset_meta(kind: str, asset_id: int) -> tuple[str, str]:
        media_type = "application/vnd.android.package-archive" if kind == "apk" else "application/zip"
        default_ext = "apk" if kind == "apk" else "zip"
        filename = f"release-{kind}-{asset_id}.{default_ext}"
        cached_data = _release_cache.get("data")
        if isinstance(cached_data, AppReleaseResponse):
            if kind == "apk" and int(_release_cache.get("apk_asset_id") or 0) == asset_id and cached_data.apk_name:
                filename = Path(cached_data.apk_name).name
            elif kind == "win" and int(_release_cache.get("windows_asset_id") or 0) == asset_id and cached_data.windows_name:
                filename = Path(cached_data.windows_name).name
        return filename, media_type

    async def _serve_cached_github_asset(kind: str, asset_id: int, exp: int, sig: str) -> Response:
        if int(time.time()) > exp:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Download link expired")
        if not _verify_asset_download(kind, asset_id, exp, sig):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid download signature")

        filename, media_type = _resolve_cached_asset_meta(kind, asset_id)
        cache_file = release_cache_dir / f"{kind}_{asset_id}.bin"
        if cache_file.is_file() and cache_file.stat().st_size > 0:
            return FileResponse(
                cache_file,
                media_type=media_type,
                filename=filename,
                headers={"Cache-Control": "private, max-age=3600", "X-Release-Cache": "HIT"},
            )

        lock_key = (kind, asset_id)
        lock = _asset_download_locks.setdefault(lock_key, asyncio.Lock())
        async with lock:
            if cache_file.is_file() and cache_file.stat().st_size > 0:
                return FileResponse(
                    cache_file,
                    media_type=media_type,
                    filename=filename,
                    headers={"Cache-Control": "private, max-age=3600", "X-Release-Cache": "HIT"},
                )

            gh_token = (os.environ.get("AGY_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN") or "").strip()
            repo = (config.github_repo or "TetraAcc/agy-mobile").strip().strip("/")
            asset_api_url = f"https://api.github.com/repos/{repo}/releases/assets/{asset_id}"
            ua = f"agy-remote-gateway/{__version__}"
            stream_timeout = httpx.Timeout(connect=15.0, read=120.0, write=60.0, pool=10.0)

            release_cache_dir.mkdir(parents=True, exist_ok=True)
            tmp_path = release_cache_dir / f".{kind}_{asset_id}.{secrets.token_hex(6)}.tmp"
            hasher = hashlib.sha256()
            written_bytes = 0
            try:
                async def _write_stream_to_tmp(s_resp: httpx.Response) -> None:
                    nonlocal written_bytes
                    handle = await asyncio.to_thread(open, tmp_path, "wb")
                    try:
                        async for chunk in s_resp.aiter_bytes(chunk_size=131072):
                            if not chunk:
                                continue
                            written_bytes += len(chunk)
                            if written_bytes > _max_release_asset_bytes:
                                raise HTTPException(
                                    status_code=status.HTTP_502_BAD_GATEWAY,
                                    detail="Release asset exceeds maximum cache size",
                                )
                            hasher.update(chunk)
                            await asyncio.to_thread(handle.write, chunk)
                    finally:
                        await asyncio.to_thread(handle.close)

                async def _fetch_with(dl_client: httpx.AsyncClient) -> None:
                    nonlocal written_bytes
                    stream_url = ""
                    stream_headers: dict[str, str] = {"User-Agent": ua}
                    if gh_token:
                        init_resp = await dl_client.get(
                            asset_api_url,
                            headers={
                                "Accept": "application/octet-stream",
                                "Authorization": f"Bearer {gh_token}",
                                "User-Agent": ua,
                            },
                            follow_redirects=False,
                            timeout=15.0,
                        )
                        location = str(init_resp.headers.get("location") or "").strip()
                        if init_resp.status_code in (301, 302, 303, 307, 308) and location:
                            # Never forward Authorization header to presigned CDN URLs
                            stream_url = location
                        elif init_resp.status_code == 200:
                            content = init_resp.content
                            if len(content) > _max_release_asset_bytes:
                                raise HTTPException(
                                    status_code=status.HTTP_502_BAD_GATEWAY,
                                    detail="Release asset exceeds maximum cache size",
                                )
                            written_bytes = len(content)
                            hasher.update(content)
                            await asyncio.to_thread(tmp_path.write_bytes, content)
                            return
                        else:
                            raise HTTPException(
                                status_code=status.HTTP_502_BAD_GATEWAY,
                                detail=f"Unexpected GitHub asset response: HTTP {init_resp.status_code}",
                            )
                    else:
                        direct_key = "apk_direct_url" if kind == "apk" else "windows_direct_url"
                        cached_id_key = "apk_asset_id" if kind == "apk" else "windows_asset_id"
                        cached_direct = str(_release_cache.get(direct_key) or "").strip()
                        if int(_release_cache.get(cached_id_key) or 0) == asset_id and cached_direct:
                            stream_url = cached_direct
                        else:
                            stream_url = asset_api_url
                            stream_headers["Accept"] = "application/octet-stream"

                    async with dl_client.stream(
                        "GET",
                        stream_url,
                        headers=stream_headers,
                        follow_redirects=True,
                        timeout=stream_timeout,
                    ) as s_resp:
                        s_resp.raise_for_status()
                        await _write_stream_to_tmp(s_resp)

                if release_http_client is not None:
                    await _fetch_with(release_http_client)
                else:
                    async with httpx.AsyncClient(timeout=stream_timeout, follow_redirects=True) as dl_client:
                        await _fetch_with(dl_client)

                if written_bytes <= 0 or not tmp_path.is_file():
                    raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail="Empty release asset downloaded")

                # Verify SHA256 against cached release metadata when available for this asset_id.
                cached_data = _release_cache.get("data")
                expected_sha = ""
                latest_id = int(_release_cache.get("apk_asset_id" if kind == "apk" else "windows_asset_id") or 0)
                if isinstance(cached_data, AppReleaseResponse) and latest_id == asset_id:
                    expected_sha = (cached_data.apk_sha256 if kind == "apk" else cached_data.windows_sha256).strip().lower()
                if len(expected_sha) == 64:
                    actual_sha = hasher.hexdigest().lower()
                    if not hmac.compare_digest(actual_sha, expected_sha):
                        raise HTTPException(
                            status_code=status.HTTP_502_BAD_GATEWAY,
                            detail="Downloaded release asset failed SHA256 verification",
                        )

                await asyncio.to_thread(os.replace, tmp_path, cache_file)
                # Only prune older cached binaries when caching the latest known asset_id to avoid thrashing.
                if latest_id == 0 or latest_id == asset_id:
                    def _prune_old_bins() -> None:
                        resolved_keep = cache_file.resolve()
                        for stale in release_cache_dir.glob(f"{kind}_*.bin"):
                            try:
                                if stale.resolve() != resolved_keep:
                                    stale.unlink(missing_ok=True)
                            except OSError:
                                pass

                    await asyncio.to_thread(_prune_old_bins)
            except HTTPException:
                tmp_path.unlink(missing_ok=True)
                raise
            except Exception:
                tmp_path.unlink(missing_ok=True)
                raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail="Failed to download release asset")
            finally:
                if len(_asset_download_locks) > 32:
                    for k_lk in list(_asset_download_locks.keys()):
                        if k_lk != lock_key and not _asset_download_locks[k_lk].locked():
                            _asset_download_locks.pop(k_lk, None)

        return FileResponse(
            cache_file,
            media_type=media_type,
            filename=filename,
            headers={"Cache-Control": "private, max-age=3600", "X-Release-Cache": "MISS"},
        )

    @app.get("/api/v2/app/latest/apk")
    async def download_latest_app_apk(
        asset_id: int = Query(..., gt=0),
        exp: int = Query(..., gt=0),
        sig: str = Query(..., min_length=16),
    ) -> Response:
        return await _serve_cached_github_asset("apk", asset_id, exp, sig)

    @app.get("/api/v2/app/latest/windows")
    async def download_latest_app_windows(
        asset_id: int = Query(..., gt=0),
        exp: int = Query(..., gt=0),
        sig: str = Query(..., min_length=16),
    ) -> Response:
        return await _serve_cached_github_asset("win", asset_id, exp, sig)

    @app.get("/api/v2/auth/bootstrap/status", response_model=BootstrapStatusResponse)
    async def bootstrap_status() -> BootstrapStatusResponse:
        count = await asyncio.to_thread(hub_db.count_users)
        return BootstrapStatusResponse(needs_bootstrap=(count == 0))

    @app.post("/api/v2/auth/bootstrap", response_model=LoginResponse, status_code=status.HTTP_201_CREATED)
    async def bootstrap_initial_admin(
        payload: BootstrapAdminRequest,
        request: Request,
        response: Response,
    ) -> LoginResponse:
        node_ids = list(config.nodes.keys())
        grants = [UserPermissionGrant(node_id=nid, can_write=True, can_delete=True) for nid in node_ids]
        default_node = node_ids[0] if node_ids else ""
        profile = await asyncio.to_thread(
            hub_db.bootstrap_initial_admin,
            username=payload.username,
            password=payload.password,
            display_name=payload.display_name,
            default_node=default_node,
            grants=grants,
        )
        if profile is None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Initial administrator already exists; onboarding bootstrap is disabled",
            )
        device_info = payload.device_info or request.headers.get("user-agent", "")
        tokens = await asyncio.to_thread(auth_service.issue_tokens_for_profile, profile, device_info)
        auth_service.set_auth_cookies(response, tokens, request=request)
        return LoginResponse(ok=True, user=profile, tokens=tokens)

    @app.post("/api/v2/auth/login", response_model=LoginResponse)
    async def login(payload: LoginRequest, request: Request, response: Response) -> LoginResponse:
        client_ip = _resolve_client_ip(request)
        profile, tokens = await asyncio.to_thread(
            auth_service.login,
            username=payload.username,
            password=payload.password,
            client_ip=client_ip,
            device_info=payload.device_info or request.headers.get("user-agent", ""),
        )
        auth_service.set_auth_cookies(response, tokens, request=request)
        return LoginResponse(ok=True, user=profile, tokens=tokens)

    @app.post("/api/v2/auth/refresh", response_model=LoginResponse)
    async def refresh(request: Request, response: Response, payload: RefreshRequest | None = None) -> LoginResponse:
        raw_refresh = (payload.refresh_token if payload else None) or request.cookies.get(REFRESH_COOKIE_NAME)
        profile, tokens = await asyncio.to_thread(
            auth_service.refresh,
            raw_refresh_token=raw_refresh,
            device_info="",
        )
        auth_service.set_auth_cookies(response, tokens, request=request)
        return LoginResponse(ok=True, user=profile, tokens=tokens)

    @app.post("/api/v2/auth/logout")
    async def logout(request: Request, response: Response, payload: RefreshRequest | None = None) -> dict[str, bool]:
        raw_refresh = (payload.refresh_token if payload else None) or request.cookies.get(REFRESH_COOKIE_NAME)
        await asyncio.to_thread(auth_service.logout, raw_refresh)
        auth_service.clear_auth_cookies(response)
        return {"ok": True}

    @app.get("/api/v2/auth/me", response_model=UserProfile)
    async def me(user: UserProfile = Depends(get_current_user)) -> UserProfile:
        return user

    @app.patch("/api/v2/auth/me/profile", response_model=UserProfile)
    async def update_my_profile(
        payload: UpdateMyProfileRequest,
        user: UserProfile = Depends(get_current_user),
    ) -> UserProfile:
        if payload.username is None and payload.display_name is None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Provide username or display_name to update",
            )
        try:
            updated = await asyncio.to_thread(
                hub_db.update_user_profile,
                user.id,
                username=payload.username,
                display_name=payload.display_name,
            )
        except ValueError as exc:
            msg = str(exc)
            code = status.HTTP_409_CONFLICT if "exists" in msg.lower() else status.HTTP_400_BAD_REQUEST
            raise HTTPException(status_code=code, detail=msg) from exc
        if updated is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        return updated

    @app.post("/api/v2/auth/me/password", response_model=LoginResponse)
    async def change_my_password(
        payload: ChangeMyPasswordRequest,
        request: Request,
        response: Response,
        user: UserProfile = Depends(get_current_user),
    ) -> LoginResponse:
        record = await asyncio.to_thread(hub_db.get_user_record_by_id, user.id)
        if not record:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        if not verify_password(payload.current_password, record["password_hash"]):
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Current password is incorrect")
        ok = await asyncio.to_thread(hub_db.update_password_by_id, user.id, payload.new_password)
        if not ok:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        profile: UserProfile = record["profile"]
        if payload.revoke_other_sessions:
            await asyncio.to_thread(hub_db.revoke_all_user_sessions, profile.username)
        device_info = payload.device_info or request.headers.get("user-agent", "")
        tokens = await asyncio.to_thread(auth_service.issue_tokens_for_profile, profile, device_info)
        auth_service.set_auth_cookies(response, tokens, request=request)
        return LoginResponse(ok=True, user=profile, tokens=tokens)

    @app.patch("/api/v2/nodes/{node_id}/name", response_model=AdminNodeMutateResponse)
    async def rename_node(
        node_id: str,
        payload: NodeRenameRequest,
        user: UserProfile = Depends(get_current_user),
    ) -> AdminNodeMutateResponse:
        clean_id = node_id.strip()
        existing = config.nodes.get(clean_id)
        if existing is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Node not found")
        grant = user.node_permissions.get(clean_id)
        is_admin = user.role == "admin"
        if not is_admin and (grant is None or not grant.can_write):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Write permission required to rename node '{clean_id}'",
            )
        new_name = payload.name.strip()
        if not new_name:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Node name must not be empty")
        node_cfg = NodeConfig(
            name=new_name,
            base_url=existing.base_url,
            is_local=existing.is_local,
            health_timeout_seconds=existing.health_timeout_seconds,
        )
        config.nodes[clean_id] = node_cfg
        registry.upsert_node(clean_id, node_cfg)
        persisted = persist_gateway_nodes(config)
        node_status = registry.get_node_status(
            clean_id,
            can_write=True if is_admin else bool(grant and grant.can_write),
            can_delete=True if is_admin else bool(grant and grant.can_delete),
        )
        return AdminNodeMutateResponse(
            ok=True,
            node_id=clean_id,
            persisted=persisted,
            node=node_status,
            message="节点名称已更新",
        )

    @app.get("/api/v2/nodes", response_model=NodesResponse)
    async def list_nodes(
        refresh: bool = False,
        user: UserProfile = Depends(get_current_user),
    ) -> NodesResponse:
        if enable_monitor:
            if refresh or not registry.has_initial_probe:
                await registry.probe_all()
            else:
                registry.trigger_background_probe()
        visible = registry.get_visible_nodes(user)
        return NodesResponse(nodes=visible, default_node=user.default_node)

    @app.get("/api/v2/widget/summary", response_model=WidgetSummaryResponse)
    async def get_widget_summary(user: UserProfile = Depends(get_current_user)) -> WidgetSummaryResponse:
        if enable_monitor:
            if not registry.has_initial_probe:
                await registry.probe_all()
            else:
                registry.trigger_background_probe()
        return await build_widget_summary(
            user=user,
            pinned_refs=[],
            config=config,
            registry=registry,
            http_client=client,
        )

    @app.post("/api/v2/widget/summary", response_model=WidgetSummaryResponse)
    async def post_widget_summary(
        payload: WidgetSummaryRequest = Body(default_factory=WidgetSummaryRequest),
        user: UserProfile = Depends(get_current_user),
    ) -> WidgetSummaryResponse:
        if enable_monitor:
            if not registry.has_initial_probe:
                await registry.probe_all()
            else:
                registry.trigger_background_probe()
        return await build_widget_summary(
            user=user,
            pinned_refs=payload.pinned_sessions,
            config=config,
            registry=registry,
            http_client=client,
        )

    def _build_notification_status_payload() -> dict[str, Any]:
        cmd_configured = bool(config.notify_command.strip())
        return {
            "discord_configured": bool(config.discord_webhook_url.strip()),
            "discord_webhook_enabled": bool(config.discord_webhook_enabled),
            "discord_webhook_masked": DiscordNotificationMonitor.mask_webhook_url(config.discord_webhook_url),
            "ntfy_configured": bool(config.ntfy_url.strip()),
            "ntfy_enabled": bool(config.ntfy_enabled),
            "ntfy_url_masked": DiscordNotificationMonitor.mask_webhook_url(config.ntfy_url),
            "ntfy_nodes": list(config.ntfy_nodes),
            "notify_command_configured": cmd_configured,
            "available_external_channels": ["qq", "discord"] if cmd_configured else [],
            "external_channels": list(config.notify_channels) if cmd_configured else [],
            "min_run_seconds": config.notify_min_run_seconds,
            "ask_question_delay_seconds": config.notify_ask_question_delay_seconds,
            "can_persist": bool((config.config_file_path or "").strip()),
        }

    @app.get("/api/v2/notifications/status")
    async def notification_status(_user: UserProfile = Depends(get_current_user)) -> dict[str, Any]:
        return _build_notification_status_payload()

    @app.put("/api/v2/notifications/config")
    async def update_notification_config(
        payload: dict[str, Any],
        _admin: UserProfile = Depends(require_admin),
    ) -> dict[str, Any]:
        updates: dict[str, Any] = {}

        if payload.get("clear_discord") is True:
            config.discord_webhook_url = ""
            updates["discord_webhook_url"] = ""
        elif "discord_webhook_url" in payload and payload["discord_webhook_url"] is not None:
            raw_discord = str(payload["discord_webhook_url"]).strip()
            try:
                normalized_discord = normalize_discord_webhook_url(raw_discord)
            except ValueError as exc:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
            config.discord_webhook_url = normalized_discord
            updates["discord_webhook_url"] = normalized_discord

        if payload.get("clear_ntfy") is True:
            config.ntfy_url = ""
            config.ntfy_token = ""
            updates["ntfy_url"] = ""
            updates["ntfy_token"] = ""
        else:
            if "ntfy_url" in payload and payload["ntfy_url"] is not None:
                raw_ntfy = str(payload["ntfy_url"]).strip().rstrip("/")
                if raw_ntfy and not (raw_ntfy.startswith("https://") or raw_ntfy.startswith("http://")):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="ntfy_url must start with https:// or http://",
                    )
                config.ntfy_url = raw_ntfy
                updates["ntfy_url"] = raw_ntfy
            if "ntfy_token" in payload and payload["ntfy_token"] is not None:
                token_val = str(payload["ntfy_token"]).strip()
                config.ntfy_token = token_val
                updates["ntfy_token"] = token_val

        if "ntfy_nodes" in payload and isinstance(payload["ntfy_nodes"], list):
            nodes_clean = [str(n).strip() for n in payload["ntfy_nodes"] if str(n).strip()]
            config.ntfy_nodes = nodes_clean
            updates["ntfy_nodes"] = nodes_clean

        if "external_channels" in payload and isinstance(payload["external_channels"], list):
            seen_ch: list[str] = []
            for raw_ch in payload["external_channels"]:
                c = str(raw_ch).strip().lower()
                if c in {"qq", "discord"} and c not in seen_ch:
                    seen_ch.append(c)
            config.notify_channels = seen_ch
            updates["notify_channels"] = seen_ch

        if "ntfy_enabled" in payload and isinstance(payload["ntfy_enabled"], bool):
            config.ntfy_enabled = payload["ntfy_enabled"]
            updates["ntfy_enabled"] = payload["ntfy_enabled"]

        if "discord_webhook_enabled" in payload and isinstance(payload["discord_webhook_enabled"], bool):
            config.discord_webhook_enabled = payload["discord_webhook_enabled"]
            updates["discord_webhook_enabled"] = payload["discord_webhook_enabled"]

        if "min_run_seconds" in payload and payload["min_run_seconds"] is not None:
            try:
                val = float(payload["min_run_seconds"])
            except (TypeError, ValueError) as exc:
                raise HTTPException(status_code=400, detail="min_run_seconds must be a number") from exc
            if not (0.0 <= val <= 3600.0):
                raise HTTPException(status_code=400, detail="min_run_seconds must be between 0 and 3600")
            config.notify_min_run_seconds = val
            updates["notify_min_run_seconds"] = val

        if "ask_question_delay_seconds" in payload and payload["ask_question_delay_seconds"] is not None:
            try:
                val = float(payload["ask_question_delay_seconds"])
            except (TypeError, ValueError) as exc:
                raise HTTPException(status_code=400, detail="ask_question_delay_seconds must be a number") from exc
            if not (1.0 <= val <= 600.0):
                raise HTTPException(status_code=400, detail="ask_question_delay_seconds must be between 1 and 600")
            config.notify_ask_question_delay_seconds = val
            updates["notify_ask_question_delay_seconds"] = val

        persisted = False
        if updates:
            try:
                persisted = await asyncio.to_thread(persist_gateway_notification_settings, config, updates)
            except OSError as exc:
                raise HTTPException(status_code=500, detail=f"Failed to persist gateway config: {exc}") from exc

        if enable_monitor and notifier.is_enabled:
            notifier.start()

        res = _build_notification_status_payload()
        res["ok"] = True
        res["persisted"] = persisted
        return res

    @app.post("/api/v2/notifications/test")
    async def send_test_notification(
        channel: str | None = Query(default=None),
        payload: dict[str, Any] | None = Body(default=None),
        _admin: UserProfile = Depends(require_admin),
    ) -> dict[str, Any]:
        target = channel or (str(payload.get("channel") or "").strip() if isinstance(payload, dict) else "")
        ok, message = await notifier.send_test_notification(channel=target or None)
        return {"ok": ok, "message": message}

    # Admin user & node governance endpoints
    _NODE_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,47}$")
    _pair_codes: dict[str, dict[str, Any]] = {}
    _pair_redeem_failures: dict[str, list[float]] = {}
    _pair_global_failures: list[float] = []

    def _register_paired_node(
        *,
        node_id: str,
        name: str,
        base_url: str,
        grant_username: str,
    ) -> tuple[str, str, str]:
        clean_id = node_id.strip()
        if not _NODE_ID_RE.match(clean_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid node_id format (use 1-48 chars: A-Z, a-z, 0-9, _ or -)",
            )
        existing = config.nodes.get(clean_id)
        if existing is not None and existing.is_local:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Cannot overwrite local gateway node via pairing",
            )
        node_cfg = NodeConfig(name=name.strip() or clean_id, base_url=base_url, is_local=False)
        config.nodes[clean_id] = node_cfg
        registry.upsert_node(clean_id, node_cfg)
        persist_gateway_nodes(config)
        if grant_username:
            hub_db.grant_node(grant_username, clean_id, can_write=True, can_delete=True)
        return clean_id, node_cfg.name, node_cfg.base_url

    @app.post("/api/v2/admin/nodes/pair", response_model=NodePairBootstrapResponse)
    async def admin_pair_node(
        payload: AdminNodePairRequest,
        request: Request,
        admin: UserProfile = Depends(require_admin),
    ) -> NodePairBootstrapResponse:
        grant_user = admin.username if payload.grant_to_self else ""
        clean_id, clean_name, norm_url = _register_paired_node(
            node_id=payload.node_id,
            name=payload.name,
            base_url=payload.base_url,
            grant_username=grant_user,
        )
        return NodePairBootstrapResponse(
            ok=True,
            node_id=clean_id,
            name=clean_name,
            base_url=norm_url,
            internal_secret=config.internal_secret,
            gateway_url=_resolve_external_base_url(request),
            message="节点已登记并生成密钥",
        )

    @app.post("/api/v2/admin/nodes/pair-code", response_model=AdminPairCodeResponse)
    async def admin_create_pair_code(
        payload: AdminPairCodeCreateRequest | None = None,
        admin: UserProfile = Depends(require_admin),
    ) -> AdminPairCodeResponse:
        now = time.time()
        for existing_code, info in list(_pair_codes.items()):
            if float(info.get("exp", 0.0)) <= now:
                _pair_codes.pop(existing_code, None)
        while len(_pair_codes) >= 20:
            oldest = next(iter(_pair_codes))
            _pair_codes.pop(oldest, None)

        ttl = int(payload.ttl_seconds) if payload is not None else 300
        code = f"{secrets.randbelow(900000) + 100000:06d}"
        exp = now + ttl
        _pair_codes[code] = {"exp": exp, "admin_username": admin.username}
        return AdminPairCodeResponse(code=code, expires_in=ttl, expires_at=exp)

    @app.post("/api/v2/pair/redeem", response_model=NodePairBootstrapResponse)
    async def redeem_node_pair_code(
        payload: NodePairRedeemRequest,
        request: Request,
    ) -> NodePairBootstrapResponse:
        client_ip = _resolve_client_ip(request)
        now = time.time()
        recent = [t for t in _pair_redeem_failures.get(client_ip, []) if now - t < 60.0]
        if len(recent) >= 10:
            _pair_redeem_failures[client_ip] = recent
            raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail="配对尝试过于频繁，请 1 分钟后再试")

        clean_code = payload.code.strip()
        entry = _pair_codes.get(clean_code)
        if not entry or float(entry.get("exp", 0.0)) <= now:
            _pair_codes.pop(clean_code, None)
            recent.append(now)
            _pair_redeem_failures[client_ip] = recent
            # Global brute-force circuit breaker: invalidate all active 6-digit codes after 5 global failures in 60s.
            _pair_global_failures[:] = [t for t in _pair_global_failures if now - t < 60.0]
            _pair_global_failures.append(now)
            if len(_pair_global_failures) >= 5 and _pair_codes:
                _pair_codes.clear()
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="配对码无效或已过期")

        _pair_codes.pop(clean_code, None)
        _pair_redeem_failures.pop(client_ip, None)
        admin_username = str(entry.get("admin_username") or "")
        clean_id, clean_name, norm_url = _register_paired_node(
            node_id=payload.node_id,
            name=payload.name,
            base_url=payload.base_url,
            grant_username=admin_username,
        )
        return NodePairBootstrapResponse(
            ok=True,
            node_id=clean_id,
            name=clean_name,
            base_url=norm_url,
            internal_secret=config.internal_secret,
            gateway_url=_resolve_external_base_url(request),
            message="一次性配对码兑换成功",
        )

    @app.get("/api/v2/admin/nodes", response_model=NodesResponse)
    async def admin_list_nodes(
        include_all: bool = Query(default=False),
        _admin: UserProfile = Depends(require_admin),
    ) -> NodesResponse:
        if enable_monitor:
            await registry.probe_all()
        nodes = registry.get_all_nodes() if include_all else registry.get_visible_nodes(_admin)
        return NodesResponse(nodes=nodes, default_node=_admin.default_node)

    @app.get("/api/v2/admin/gateway/update/status", response_model=GatewayUpdateStatusResponse)
    async def admin_gateway_update_status(
        force: bool = Query(default=False),
        _admin: UserProfile = Depends(require_admin),
    ) -> GatewayUpdateStatusResponse:
        return await gateway_updater.get_status(force=force)

    @app.post("/api/v2/admin/gateway/update/apply", response_model=GatewayUpdateApplyResponse)
    async def admin_gateway_update_apply(
        payload: GatewayUpdateApplyRequest | None = None,
        _admin: UserProfile = Depends(require_admin),
    ) -> GatewayUpdateApplyResponse:
        return await gateway_updater.apply_update(force=bool(payload.force) if payload else False)

    @app.put("/api/v2/admin/gateway/update/config", response_model=GatewayUpdateStatusResponse)
    async def admin_gateway_update_config(
        payload: GatewayAutoUpdateConfigRequest,
        _admin: UserProfile = Depends(require_admin),
    ) -> GatewayUpdateStatusResponse:
        return await gateway_updater.update_auto_config(payload)

    @app.get("/api/v2/admin/nodes/{node_id}/update/status")
    async def admin_node_update_status(
        node_id: str,
        request: Request,
        admin: UserProfile = Depends(require_admin),
    ) -> Response:
        if node_id not in config.nodes:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Unknown node: {node_id}")
        grant = UserPermissionGrant(node_id=node_id, can_write=True, can_delete=True)
        return await proxy_http_to_node(
            request=request,
            http_client=client,
            node_cfg=config.nodes[node_id],
            internal_secret=config.internal_secret,
            user=admin,
            perms=grant,
            upstream_path="/agent/update/status",
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.post("/api/v2/admin/nodes/{node_id}/update/apply")
    async def admin_node_update_apply(
        node_id: str,
        request: Request,
        admin: UserProfile = Depends(require_admin),
    ) -> Response:
        if node_id not in config.nodes:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Unknown node: {node_id}")
        grant = UserPermissionGrant(node_id=node_id, can_write=True, can_delete=True)
        return await proxy_http_to_node(
            request=request,
            http_client=client,
            node_cfg=config.nodes[node_id],
            internal_secret=config.internal_secret,
            user=admin,
            perms=grant,
            upstream_path="/agent/update/apply",
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.put("/api/v2/admin/nodes/{node_id}", response_model=AdminNodeMutateResponse)
    async def admin_upsert_node(
        node_id: str,
        payload: AdminNodeUpsertRequest,
        _admin: UserProfile = Depends(require_admin),
    ) -> AdminNodeMutateResponse:
        clean_id = node_id.strip()
        if not _NODE_ID_RE.match(clean_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid node_id format (use 1-48 chars: A-Z, a-z, 0-9, _ or -)",
            )
        existing = config.nodes.get(clean_id)
        if existing is not None and existing.is_local and not payload.is_local:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Cannot clear is_local flag on local gateway node",
            )
        if (
            (existing is None or not existing.is_local)
            and payload.is_local
            and any(n.is_local for nid, n in list(config.nodes.items()) if nid != clean_id)
        ):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="A local gateway node already exists",
            )

        node_kwargs: dict[str, Any] = {
            "name": payload.name.strip(),
            "base_url": payload.base_url,
            "is_local": payload.is_local,
        }
        if payload.health_timeout_seconds is not None:
            node_kwargs["health_timeout_seconds"] = payload.health_timeout_seconds
        node_cfg = NodeConfig(**node_kwargs)

        config.nodes[clean_id] = node_cfg
        registry.upsert_node(clean_id, node_cfg)
        persisted = persist_gateway_nodes(config)

        if payload.grant_to_self and clean_id not in _admin.node_permissions:
            hub_db.grant_node(_admin.username, clean_id, can_write=True, can_delete=True)

        await registry.probe_node(clean_id)
        node_status = registry.get_node_status(clean_id, can_write=True, can_delete=True)
        return AdminNodeMutateResponse(
            ok=True,
            node_id=clean_id,
            persisted=persisted,
            node=node_status,
            message="节点已更新并完成探测",
        )

    @app.delete("/api/v2/admin/nodes/{node_id}", response_model=AdminNodeMutateResponse)
    async def admin_delete_node(
        node_id: str,
        _admin: UserProfile = Depends(require_admin),
    ) -> AdminNodeMutateResponse:
        clean_id = node_id.strip()
        node_cfg = config.nodes.get(clean_id)
        if node_cfg is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Node not found")
        if node_cfg.is_local:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot delete local gateway node")

        config.nodes.pop(clean_id, None)
        registry.remove_node(clean_id)
        persisted = persist_gateway_nodes(config)
        revoked = hub_db.revoke_node_for_all_users(clean_id)
        return AdminNodeMutateResponse(
            ok=True,
            node_id=clean_id,
            persisted=persisted,
            message=f"节点已移除（同步清理 {revoked} 条授权）",
        )

    @app.get("/api/v2/admin/users")
    async def admin_list_users(_admin: UserProfile = Depends(require_admin)) -> dict[str, Any]:
        return {"users": [u.model_dump() for u in hub_db.list_users()]}

    @app.post("/api/v2/admin/users", response_model=UserProfile, status_code=status.HTTP_201_CREATED)
    async def admin_create_user(
        payload: UserCreateRequest,
        _admin: UserProfile = Depends(require_admin),
    ) -> UserProfile:
        existing = await asyncio.to_thread(hub_db.get_user_profile_by_username, payload.username)
        if existing:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Username already exists")
        return await asyncio.to_thread(
            hub_db.create_user,
            username=payload.username,
            password=payload.password,
            display_name=payload.display_name,
            role=payload.role,
            default_node=payload.default_node,
            grants=payload.nodes,
        )

    @app.put("/api/v2/admin/users/{username}/permissions", response_model=UserProfile)
    async def admin_update_permissions(
        username: str,
        payload: UserPermissionsUpdateRequest,
        _admin: UserProfile = Depends(require_admin),
    ) -> UserProfile:
        updated = hub_db.set_user_permissions(username, payload.nodes, default_node=payload.default_node)
        if not updated:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        return updated

    @app.post("/api/v2/admin/users/{username}/revoke-sessions")
    async def admin_revoke_sessions(
        username: str,
        _admin: UserProfile = Depends(require_admin),
    ) -> dict[str, Any]:
        if not hub_db.get_user_profile_by_username(username):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        count = hub_db.revoke_all_user_sessions(username)
        return {"ok": True, "revoked_count": count}

    @app.post("/api/v2/admin/users/{username}/password")
    async def admin_reset_user_password(
        username: str,
        payload: AdminResetPasswordRequest,
        _admin: UserProfile = Depends(require_admin),
    ) -> dict[str, Any]:
        if not await asyncio.to_thread(hub_db.get_user_profile_by_username, username):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        ok = await asyncio.to_thread(hub_db.update_password, username, payload.password)
        if not ok:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
        count = 0
        if payload.revoke_sessions:
            count = await asyncio.to_thread(hub_db.revoke_all_user_sessions, username)
        return {"ok": True, "revoked_count": count}

    def _merge_assistant_plugins_query(request: Request) -> str:
        params = urllib.parse.parse_qsl(request.url.query, keep_blank_values=True)
        filtered = [(k, v) for k, v in params if k != "plugins"]
        filtered.append(("plugins", ",".join(config.extensions.assistant.enabled_plugins)))
        return urllib.parse.urlencode(filtered)

    def _ensure_assistant_access(user: UserProfile) -> None:
        asst = config.extensions.assistant
        if not asst.is_enabled:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Personal assistant extension is disabled",
            )
        if not asst.allows_user(username=user.username, role=user.role):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Access denied for personal assistant extension",
            )

    def _resolve_assistant_node_id(user: UserProfile) -> str:
        preferred = (config.extensions.assistant.node_id or config.assistant_node).strip()
        if preferred and preferred in config.nodes:
            return preferred
        for nid, ncfg in config.nodes.items():
            if ncfg.is_local:
                return nid
        visible = registry.get_visible_nodes(user)
        for node in visible:
            if node.online:
                return node.id
        if config.nodes:
            return next(iter(config.nodes.keys()))
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No nodes configured")

    def _serialize_admin_extensions() -> dict[str, Any]:
        ext = config.extensions
        asst = ext.assistant
        cal = ext.widget_calendar
        return {
            "assistant": {
                "enabled": asst.enabled,
                "effective_enabled": asst.is_enabled,
                "node_id": asst.node_id,
                "allowed_roles": list(asst.allowed_roles),
                "allowed_users": list(asst.allowed_users),
                "enabled_plugins": list(asst.enabled_plugins),
            },
            "widget_calendar": cal.model_dump(mode="json"),
        }

    @app.get("/api/v2/extensions")
    async def get_user_extensions(user: UserProfile = Depends(get_current_user)) -> dict[str, Any]:
        """Return user-scoped pluggable extension capabilities (never exposes secrets or paths)."""
        asst = config.extensions.assistant
        cal = config.extensions.widget_calendar
        asst_allowed = asst.allows_user(username=user.username, role=user.role)
        cal_profile = cal.resolve_profile(username=user.username, role=user.role)
        return {
            "extensions": {
                "assistant": {
                    "enabled": asst_allowed,
                    "plugins": list(asst.enabled_plugins) if asst_allowed else [],
                    "can_manage_settings": bool(asst_allowed and user.role == "admin"),
                },
                "widget_calendar": {
                    "enabled": cal_profile is not None,
                },
            }
        }

    @app.get("/api/v2/admin/extensions")
    async def admin_get_extensions(_user: UserProfile = Depends(require_admin)) -> dict[str, Any]:
        return {"ok": True, "extensions": _serialize_admin_extensions()}

    @app.put("/api/v2/admin/extensions")
    async def admin_update_extensions(
        payload: dict[str, Any] = Body(...),
        _user: UserProfile = Depends(require_admin),
    ) -> dict[str, Any]:
        if not isinstance(payload, dict):
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid extensions payload")
        raw_ext = payload.get("extensions") if isinstance(payload.get("extensions"), dict) else payload
        current = config.extensions.model_dump(mode="json")

        for section in ("assistant", "widget_calendar"):
            if section in raw_ext and isinstance(raw_ext[section], dict):
                merged_section = dict(current.get(section) or {})
                for k, v in raw_ext[section].items():
                    merged_section[k] = v
                current[section] = merged_section

        try:
            updated = GatewayExtensionsConfig.model_validate(current)
        except Exception as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        config.extensions = updated
        config.assistant_node = updated.assistant.node_id
        persisted = await asyncio.to_thread(persist_gateway_extensions, config)
        return {
            "ok": True,
            "persisted": persisted,
            "extensions": _serialize_admin_extensions(),
        }

    @app.get("/api/v2/assistant/overview")
    async def assistant_overview(request: Request) -> Any:
        user = auth_service.authenticate_http(request)
        _ensure_assistant_access(user)
        node_id = _resolve_assistant_node_id(user)
        perms = auth_service.check_node_access(user, node_id, require_write=False, require_delete=False)
        return await proxy_http_to_node(
            request=request,
            node_cfg=config.nodes[node_id],
            upstream_path="/agent/assistant/overview",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=client,
            override_query=_merge_assistant_plugins_query(request),
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.post("/api/v2/assistant/action")
    async def assistant_action(request: Request) -> Any:
        user = auth_service.authenticate_http(request)
        _ensure_assistant_access(user)
        node_id = _resolve_assistant_node_id(user)
        perms = auth_service.check_node_access(user, node_id, require_write=True, require_delete=False)
        return await proxy_http_to_node(
            request=request,
            node_cfg=config.nodes[node_id],
            upstream_path="/agent/assistant/action",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=client,
            override_query=_merge_assistant_plugins_query(request),
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.get("/api/v2/assistant/settings")
    async def assistant_settings_get(request: Request) -> Any:
        user = auth_service.authenticate_http(request)
        _ensure_assistant_access(user)
        if user.role != "admin":
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="仅管理员可访问个人助理插件设置")
        node_id = _resolve_assistant_node_id(user)
        perms = auth_service.check_node_access(user, node_id, require_write=False, require_delete=False)
        return await proxy_http_to_node(
            request=request,
            node_cfg=config.nodes[node_id],
            upstream_path="/agent/assistant/settings",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=client,
            override_query=_merge_assistant_plugins_query(request),
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.put("/api/v2/assistant/settings")
    async def assistant_settings_update(request: Request) -> Any:
        user = auth_service.authenticate_http(request)
        _ensure_assistant_access(user)
        if user.role != "admin":
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="仅管理员可修改个人助理插件设置")
        node_id = _resolve_assistant_node_id(user)
        perms = auth_service.check_node_access(user, node_id, require_write=True, require_delete=False)
        return await proxy_http_to_node(
            request=request,
            node_cfg=config.nodes[node_id],
            upstream_path="/agent/assistant/settings",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=client,
            override_query=_merge_assistant_plugins_query(request),
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.post("/api/v2/nodes/{node_id}/files/ticket", response_model=DownloadTicketResponse)
    async def issue_node_file_ticket(
        node_id: str,
        payload: DownloadTicketRequest,
        user: UserProfile = Depends(get_current_user),
    ) -> DownloadTicketResponse:
        auth_service.check_node_access(user, node_id, require_write=False, require_delete=False)
        ticket = issue_file_ticket(
            secret=config.signing_secret,
            node_id=node_id,
            root_id=payload.root_id,
            rel_path=payload.path,
            username=user.username,
            ttl_seconds=600,
        )
        filename = Path(payload.path).name or "download"
        return DownloadTicketResponse(ticket=ticket, expires_in=600, filename=filename)

    @app.post("/api/v2/files/transfer", response_model=NodeFileTransferResponse)
    async def transfer_file_between_nodes(
        payload: NodeFileTransferRequest,
        user: UserProfile = Depends(get_current_user),
    ) -> NodeFileTransferResponse:
        src_perms = auth_service.check_node_access(
            user,
            payload.source_node_id,
            require_write=False,
            require_delete=False,
        )
        dst_perms = auth_service.check_node_access(
            user,
            payload.target_node_id,
            require_write=True,
            require_delete=False,
        )
        src_cfg = config.nodes[payload.source_node_id]
        dst_cfg = config.nodes[payload.target_node_id]
        src_filename = Path(payload.source_path.replace("\\", "/")).name or "transfer.bin"

        src_perm_json = json.dumps(
            {"can_write": src_perms.can_write, "can_delete": src_perms.can_delete},
            separators=(",", ":"),
            sort_keys=True,
        )
        dst_perm_json = json.dumps(
            {"can_write": dst_perms.can_write, "can_delete": dst_perms.can_delete},
            separators=(",", ":"),
            sort_keys=True,
        )
        src_headers = sign_internal_request(
            secret=config.internal_secret,
            method="GET",
            path="/agent/files/download",
            user=user.username,
            permissions=src_perm_json,
        )
        dst_headers = sign_internal_request(
            secret=config.internal_secret,
            method="POST",
            path="/agent/files/receive-transfer",
            user=user.username,
            permissions=dst_perm_json,
        )
        src_query = urllib.parse.urlencode(
            {"root_id": payload.source_root_id, "path": payload.source_path}
        )
        dst_query = urllib.parse.urlencode(
            {
                "root_id": payload.target_root_id,
                "sub_path": payload.target_dir,
                "filename": src_filename,
                "overwrite": "true" if payload.overwrite else "false",
            }
        )
        src_url = f"{src_cfg.base_url}/agent/files/download?{src_query}"
        dst_url = f"{dst_cfg.base_url}/agent/files/receive-transfer?{dst_query}"

        t0 = time.monotonic()
        try:
            async with client.stream(
                "GET",
                src_url,
                headers=src_headers,
                timeout=httpx.Timeout(300.0, connect=10.0),
            ) as src_resp:
                if src_resp.status_code != 200:
                    err_body = (await src_resp.aread()).decode("utf-8", errors="replace")
                    raise HTTPException(
                        status_code=src_resp.status_code,
                        detail=err_body or f"Source node error ({src_resp.status_code})",
                    )
                dst_resp = await client.post(
                    dst_url,
                    headers=dst_headers,
                    content=src_resp.aiter_bytes(chunk_size=65536),
                    timeout=httpx.Timeout(300.0, connect=10.0),
                )
        except HTTPException:
            raise
        except httpx.RequestError as exc:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=f"Node transfer connection failed: {exc}",
            ) from exc

        if dst_resp.status_code != 200:
            raise HTTPException(
                status_code=dst_resp.status_code,
                detail=(dst_resp.text or f"Target node error ({dst_resp.status_code})")[:512],
            )
        try:
            dst_data = dst_resp.json()
            if not isinstance(dst_data, dict):
                dst_data = {}
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Target node returned invalid JSON response",
            ) from exc
        elapsed_ms = int((time.monotonic() - t0) * 1000)
        return NodeFileTransferResponse(
            ok=True,
            source_node_id=payload.source_node_id,
            target_node_id=payload.target_node_id,
            target_root_id=dst_data.get("root_id", payload.target_root_id),
            target_path=dst_data.get("path", ""),
            filename=dst_data.get("name", src_filename),
            size=int(dst_data.get("size", 0)),
            elapsed_ms=elapsed_ms,
        )

    def _normalize_proxy_subpath(raw_subpath: str) -> str:
        if "\\" in raw_subpath or "\x00" in raw_subpath or any(ord(c) < 32 for c in raw_subpath):
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid proxy subpath")
        stripped = raw_subpath.strip("/")
        if not stripped:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Empty proxy subpath")
        parts = stripped.split("/")
        for seg in parts:
            if not seg or seg in (".", ".."):
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid path segment in subpath")
        return "/".join(parts)

    @app.api_route(
        "/api/v2/nodes/{node_id}/{subpath:path}",
        methods=["GET", "POST", "PUT", "DELETE"],
    )
    async def proxy_node_http(node_id: str, subpath: str, request: Request) -> Any:
        clean_subpath = _normalize_proxy_subpath(subpath)
        override_query: str | None = None

        ticket_param = request.query_params.get("ticket")
        if request.method == "GET" and clean_subpath in ("files/download", "media") and ticket_param:
            ticket_data = verify_file_ticket(config.signing_secret, ticket_param)
            if not ticket_data or ticket_data.get("node_id") != node_id:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired file ticket")
            user = await asyncio.to_thread(
                hub_db.get_user_profile_by_username,
                str(ticket_data.get("username", "")),
            )
            if not user or not user.is_active:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="User inactive or missing")
            perms = auth_service.check_node_access(user, node_id)
            override_query = urllib.parse.urlencode(
                {
                    "root_id": ticket_data["root_id"],
                    "path": ticket_data["rel_path"],
                }
            )
        else:
            user = await asyncio.to_thread(auth_service.authenticate_http, request)
            if clean_subpath == "assistant" or clean_subpath.startswith("assistant/"):
                if clean_subpath == "assistant/settings" or clean_subpath.startswith("assistant/settings/"):
                    if user.role != "admin":
                        raise HTTPException(
                            status_code=status.HTTP_403_FORBIDDEN,
                            detail="Admin privilege required for assistant settings",
                        )
                _ensure_assistant_access(user)
                perms = auth_service.check_node_access(
                    user,
                    node_id,
                    require_write=(request.method != "GET"),
                )
                override_query = _merge_assistant_plugins_query(request)
            elif clean_subpath in ("update/status", "update/apply"):
                perms = auth_service.check_node_access(
                    user,
                    node_id,
                    require_write=(clean_subpath == "update/apply"),
                )
                if clean_subpath == "update/apply" and config.nodes[node_id].is_local and user.role != "admin":
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="Admin privilege required to update gateway host node",
                    )
            elif clean_subpath in (
                "engine/restart",
                "account/oauth/relay",
                "account/oauth/start",
                "account/oauth/complete",
            ):
                perms = auth_service.check_node_access(
                    user,
                    node_id,
                    require_write=True,
                )
            elif clean_subpath in ("power/status", "power/schedule", "power/cancel", "power/execute"):
                require_write = request.method != "GET"
                perms = auth_service.check_node_access(
                    user,
                    node_id,
                    require_write=require_write,
                )
                if config.nodes[node_id].is_local:
                    if request.method == "GET":
                        return NodePowerStatusResponse(
                            supported=False,
                            enabled=False,
                            state="off",
                            message="网关宿主机不支持远程关机/睡眠",
                        ).model_dump(mode="json")
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="Gateway host node does not allow remote power control",
                    )
            else:
                require_delete = request.method == "DELETE"
                require_write = request.method in ("POST", "PUT", "PATCH")
                perms = auth_service.check_node_access(
                    user,
                    node_id,
                    require_write=require_write,
                    require_delete=require_delete,
                )

        node_cfg = config.nodes[node_id]
        upstream_path = f"/agent/{clean_subpath}"
        return await proxy_http_to_node(
            request=request,
            node_cfg=node_cfg,
            upstream_path=upstream_path,
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            http_client=client,
            override_query=override_query,
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.websocket("/ws/v2/nodes/{node_id}/events")
    async def proxy_node_ws(node_id: str, websocket: WebSocket) -> None:
        user = auth_service.authenticate_ws(websocket)
        if not user:
            await websocket.close(code=4401, reason="Unauthorized")
            return
        try:
            perms = auth_service.check_node_access(user, node_id)
        except HTTPException as exc:
            code = 4404 if exc.status_code == 404 else 4403
            await websocket.close(code=code, reason=str(exc.detail))
            return

        node_cfg = config.nodes[node_id]
        await proxy_ws_to_node(
            client_ws=websocket,
            node_cfg=node_cfg,
            upstream_path="/agent/ws/events",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            ws_connector=ws_connector,
            node_id=node_id,
            on_session_subscription_change=notifier.on_ws_subscription_change,
            upstream_query=websocket.url.query,
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    @app.websocket("/ws/v2/nodes/{node_id}/terminal")
    async def proxy_node_terminal_ws(node_id: str, websocket: WebSocket) -> None:
        user = auth_service.authenticate_ws(websocket)
        if not user:
            await websocket.close(code=4401, reason="Unauthorized")
            return
        raw_elevated = (websocket.query_params.get("elevated") or "").strip().lower()
        if raw_elevated in ("1", "true", "yes") and user.role != "admin":
            await websocket.close(code=4403, reason="Admin privilege required for elevated terminal")
            return
        try:
            perms = auth_service.check_node_access(user, node_id, require_write=True)
        except HTTPException as exc:
            code = 4404 if exc.status_code == 404 else 4403
            await websocket.close(code=code, reason=str(exc.detail))
            return

        node_cfg = config.nodes[node_id]
        await proxy_ws_to_node(
            client_ws=websocket,
            node_cfg=node_cfg,
            upstream_path="/agent/ws/terminal",
            user=user,
            perms=perms,
            internal_secret=config.internal_secret,
            ws_connector=ws_connector,
            node_id=node_id,
            upstream_query=websocket.url.query,
            use_v2_signature=registry.supports_v2_signature(node_id),
        )

    # Self-hosted optional UI fonts (persisted outside build/web so web deploys keep them)
    font_search_dirs: list[Path] = [
        (server_dir.parent / "fonts").resolve(),
        (server_dir / "fonts").resolve(),
    ]
    if web_dir:
        font_search_dirs.append((web_dir / "fonts").resolve())

    @app.get("/static-fonts/manifest.json")
    async def serve_static_font_manifest() -> Response:
        available: set[str] = set()
        for root in font_search_dirs:
            if not root.is_dir():
                continue
            try:
                for entry in root.iterdir():
                    if entry.is_file() and _SAFE_FONT_NAME_RE.fullmatch(entry.name):
                        available.add(entry.name)
            except OSError:
                continue
        return JSONResponse(
            content={"files": sorted(available)},
            headers={"Cache-Control": "public, max-age=300"},
        )

    _font_gzip_cache: dict[Path, tuple[int, int, bytes]] = {}

    @app.get("/static-fonts/{filename}")
    async def serve_static_font(filename: str, request: Request) -> Response:
        if not _SAFE_FONT_NAME_RE.fullmatch(filename):
            return JSONResponse(status_code=404, content={"detail": "Font not found"})
        for root in font_search_dirs:
            candidate = (root / filename).resolve()
            if candidate.is_relative_to(root) and candidate.is_file():
                media_type = "font/otf" if filename.lower().endswith(".otf") else "font/ttf"
                headers = {"Cache-Control": "public, max-age=31536000, immutable"}
                accept_enc = request.headers.get("accept-encoding", "").lower()
                if "br" in accept_enc:
                    br_sidecar = Path(f"{candidate}.br")
                    if br_sidecar.is_file():
                        try:
                            if br_sidecar.stat().st_mtime_ns >= candidate.stat().st_mtime_ns:
                                headers["Content-Encoding"] = "br"
                                headers["Vary"] = "Accept-Encoding"
                                return FileResponse(br_sidecar, media_type=media_type, headers=headers)
                        except OSError:
                            pass
                if "gzip" in accept_enc and candidate.stat().st_size <= 8 * 1024 * 1024:
                    st = candidate.stat()
                    cached = _font_gzip_cache.get(candidate)
                    if cached and cached[0] == st.st_mtime_ns and cached[1] == st.st_size:
                        gz = cached[2]
                    else:
                        gz = gzip.compress(candidate.read_bytes(), compresslevel=6)
                        if len(_font_gzip_cache) >= 16:
                            _font_gzip_cache.clear()
                        _font_gzip_cache[candidate] = (st.st_mtime_ns, st.st_size, gz)
                    headers["Content-Encoding"] = "gzip"
                    headers["Vary"] = "Accept-Encoding"
                    return Response(content=gz, media_type=media_type, headers=headers)
                resp = FileResponse(candidate, media_type=media_type)
                resp.headers.update(headers)
                return resp
        return JSONResponse(status_code=404, content={"detail": "Font not found"})

    # Static frontend serving & SPA fallback (never intercept /api/* or /ws/*)
    if web_dir:
        main_js_versioner = _StaticFileVersioner(web_dir, "main.dart.js")
        material_font_versioner = _StaticFileVersioner(web_dir, _MATERIAL_FONT_REL)
        _compressible_exts = {".js", ".mjs", ".css", ".html", ".json", ".svg", ".wasm"}
        _gzip_cache: dict[Path, tuple[int, int, bytes]] = {}

        def _get_gzipped_static(path: Path) -> bytes | None:
            try:
                st = path.stat()
            except OSError:
                return None
            if st.st_size < 1024 or st.st_size > 25 * 1024 * 1024:
                return None
            cached = _gzip_cache.get(path)
            if cached is not None and cached[0] == st.st_mtime_ns and cached[1] == st.st_size:
                return cached[2]
            raw = path.read_bytes()
            gz = gzip.compress(raw, compresslevel=6)
            if len(_gzip_cache) >= 32:
                _gzip_cache.clear()
            _gzip_cache[path] = (st.st_mtime_ns, st.st_size, gz)
            return gz

        def _prewarm_static_gzip() -> None:
            for rel_name in (
                "main.dart.js",
                "canvaskit/chromium/canvaskit.wasm",
                "canvaskit/chromium/canvaskit.js",
                "canvaskit/canvaskit.wasm",
                "canvaskit/canvaskit.js",
            ):
                p = web_dir / rel_name
                if p.is_file():
                    try:
                        _get_gzipped_static(p)
                    except OSError:
                        pass

        threading.Thread(target=_prewarm_static_gzip, daemon=True, name="agy-gzip-prewarm").start()

        _bootstrap_ck_cache: dict[str, tuple[int, int, str | None, bool]] = {}

        def _read_canvaskit_preload_info() -> tuple[str | None, bool]:
            boot_path = web_dir / "flutter_bootstrap.js"
            if not boot_path.is_file():
                return None, True
            try:
                st = boot_path.stat()
            except OSError:
                return None, True
            cached = _bootstrap_ck_cache.get("boot")
            if cached and cached[0] == st.st_mtime_ns and cached[1] == st.st_size:
                return cached[2], cached[3]
            try:
                boot_text = boot_path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                return None, True
            rev_match = re.search(r'"engineRevision"\s*:\s*"([0-9a-f]{16,64})"', boot_text)
            engine_rev = rev_match.group(1) if rev_match else None
            use_local = bool(re.search(r'"useLocalCanvasKit"\s*:\s*true', boot_text))
            _bootstrap_ck_cache["boot"] = (st.st_mtime_ns, st.st_size, engine_rev, use_local)
            return engine_rev, use_local

        @app.get("/{full_path:path}")
        async def serve_spa(full_path: str, request: Request) -> Response:
            if full_path.startswith("api/") or full_path == "api" or full_path.startswith("ws/") or full_path == "ws":
                return JSONResponse(status_code=404, content={"detail": "Not found"})

            if any(k.lower() == "token" for k in request.query_params.keys()):
                return JSONResponse(
                    status_code=403,
                    content={"detail": "Legacy token query links are disabled."},
                    headers={"Cache-Control": _NO_CACHE_CONTROL},
                )

            rel = full_path.lstrip("/")
            is_versioned_font = False
            if not rel:
                target = web_dir / "index.html"
            elif _VERSIONED_FONT_RE.fullmatch(rel):
                font_candidate = (web_dir / _MATERIAL_FONT_REL).resolve()
                if font_candidate.is_relative_to(web_dir) and font_candidate.is_file():
                    target = font_candidate
                    is_versioned_font = True
                else:
                    return JSONResponse(status_code=404, content={"detail": "Static asset not found"})
            else:
                candidate = (web_dir / rel).resolve()
                if candidate.is_relative_to(web_dir) and candidate.is_file():
                    target = candidate
                else:
                    # Fallback to index.html for SPA routes unless requesting a file extension asset
                    if "." in Path(rel).name:
                        return JSONResponse(status_code=404, content={"detail": "Static asset not found"})
                    target = web_dir / "index.html"

            accept_enc = request.headers.get("accept-encoding", "").lower()

            if target.name == "index.html":
                text = target.read_text(encoding="utf-8", errors="replace")
                ver = main_js_versioner.get_version()
                main_href = f"main.dart.js?v={ver}" if ver else "main.dart.js"
                preload_lines = [
                    '  <link rel="preload" href="flutter_bootstrap.js" as="script">',
                    f'  <link rel="preload" href="{main_href}" as="script">',
                ]
                engine_rev, use_local_ck = _read_canvaskit_preload_info()
                has_local_ck = (web_dir / "canvaskit/chromium/canvaskit.wasm").is_file() or (
                    web_dir / "canvaskit/canvaskit.wasm"
                ).is_file()
                if not use_local_ck and engine_rev and has_local_ck:
                    gstatic_base = f"https://www.gstatic.com/flutter-canvaskit/{engine_rev}"
                    local_ver = engine_rev[:12]
                    ck_cfg = (
                        f'  <script>window.__tsCanvasKitConfig='
                        f'{{"gstaticBase":"{gstatic_base}","localBase":"canvaskit",'
                        f'"localVersion":"{local_ver}","mainJsPath":"{main_href}",'
                        f'"headerTimeoutMs":2500,"timeoutMs":6000}};</script>'
                    )
                    preload_lines.append(ck_cfg)
                elif not use_local_ck and engine_rev:
                    ck_base = f"https://www.gstatic.com/flutter-canvaskit/{engine_rev}/chromium"
                    preload_lines.append(
                        f'  <link rel="preload" href="{ck_base}/canvaskit.wasm" as="fetch" crossorigin>'
                    )
                    preload_lines.append(
                        f'  <link rel="modulepreload" href="{ck_base}/canvaskit.js" crossorigin>'
                    )
                else:
                    if (web_dir / "canvaskit/chromium/canvaskit.wasm").is_file():
                        preload_lines.append(
                            '  <link rel="preload" href="canvaskit/chromium/canvaskit.wasm" as="fetch" crossorigin>'
                        )
                    if (web_dir / "canvaskit/chromium/canvaskit.js").is_file():
                        # Dynamic ES import() uses CORS mode; modulepreload matches credentials mode.
                        preload_lines.append(
                            '  <link rel="modulepreload" href="canvaskit/chromium/canvaskit.js">'
                        )
                preload_tags = "\n".join(preload_lines) + "\n"
                if "</head>" in text and main_href not in text:
                    text = text.replace("</head>", f"{preload_tags}</head>", 1)
                raw_bytes = text.encode("utf-8")
                if "gzip" in accept_enc:
                    return Response(
                        content=gzip.compress(raw_bytes, compresslevel=6),
                        media_type="text/html; charset=utf-8",
                        headers={
                            "Content-Encoding": "gzip",
                            "Vary": "Accept-Encoding",
                            "Cache-Control": _NO_CACHE_CONTROL,
                        },
                    )
                return Response(
                    content=raw_bytes,
                    media_type="text/html; charset=utf-8",
                    headers={"Cache-Control": _NO_CACHE_CONTROL},
                )

            if target.name == "flutter_bootstrap.js":
                text = target.read_text(encoding="utf-8", errors="replace")
                ver = main_js_versioner.get_version()
                if ver and '"mainJsPath":"main.dart.js"' in text:
                    text = text.replace('"mainJsPath":"main.dart.js"', f'"mainJsPath":"main.dart.js?v={ver}"')
                if "_flutter.loader.load();" in text:
                    text = text.replace(
                        "_flutter.loader.load();",
                        "(window.__tsBootFlutter?window.__tsBootFlutter():_flutter.loader.load());",
                    )
                raw_bytes = text.encode("utf-8")
                if "gzip" in accept_enc:
                    return Response(
                        content=gzip.compress(raw_bytes, compresslevel=6),
                        media_type="application/javascript",
                        headers={
                            "Content-Encoding": "gzip",
                            "Vary": "Accept-Encoding",
                            "Cache-Control": _NO_CACHE_CONTROL,
                        },
                    )
                return Response(
                    content=raw_bytes,
                    media_type="application/javascript",
                    headers={"Cache-Control": _NO_CACHE_CONTROL},
                )

            if rel == "assets/FontManifest.json":
                text = target.read_text(encoding="utf-8", errors="replace")
                font_ver = material_font_versioner.get_version()
                if font_ver and "fonts/MaterialIcons-Regular.otf" in text:
                    text = text.replace(
                        "fonts/MaterialIcons-Regular.otf",
                        f"fonts/v_{font_ver}/MaterialIcons-Regular.otf",
                    )
                return Response(
                    content=text,
                    media_type="application/json",
                    headers={"Cache-Control": _NO_CACHE_CONTROL},
                )

            if is_versioned_font:
                cache_ctrl = "public, max-age=31536000, immutable"
            elif target.name in _NO_CACHE_FILES or rel == _MATERIAL_FONT_REL:
                cache_ctrl = _NO_CACHE_CONTROL
            elif target.name == "main.dart.js":
                has_version = bool(request.query_params.get("v", "").strip())
                cache_ctrl = "public, max-age=31536000, immutable" if has_version else _NO_CACHE_CONTROL
            elif rel.startswith("canvaskit/"):
                has_version = bool(request.query_params.get("v", "").strip())
                cache_ctrl = "public, max-age=31536000, immutable" if has_version else "public, max-age=604800"
            else:
                cache_ctrl = "public, max-age=86400"

            accept_enc = request.headers.get("accept-encoding", "").lower()
            if target.suffix.lower() in _compressible_exts:
                guessed_type, _ = mimetypes.guess_type(target.name)
                if target.suffix.lower() == ".wasm":
                    guessed_type = "application/wasm"
                elif target.suffix.lower() == ".js":
                    guessed_type = "application/javascript"
                media_type = guessed_type or "application/octet-stream"
                if "br" in accept_enc:
                    br_sidecar = Path(f"{target}.br")
                    if br_sidecar.is_file():
                        try:
                            if br_sidecar.stat().st_mtime_ns >= target.stat().st_mtime_ns:
                                return FileResponse(
                                    br_sidecar,
                                    media_type=media_type,
                                    headers={
                                        "Content-Encoding": "br",
                                        "Vary": "Accept-Encoding",
                                        "Cache-Control": cache_ctrl,
                                    },
                                )
                        except OSError:
                            pass
                if "gzip" in accept_enc:
                    gz_bytes = _get_gzipped_static(target)
                    if gz_bytes is not None:
                        return Response(
                            content=gz_bytes,
                            media_type=media_type,
                            headers={
                                "Content-Encoding": "gzip",
                                "Vary": "Accept-Encoding",
                                "Cache-Control": cache_ctrl,
                            },
                        )

            resp = FileResponse(target)
            resp.headers["Cache-Control"] = cache_ctrl
            return resp

    return app
