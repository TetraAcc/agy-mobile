"""Gateway-to-Agent HMAC signature verification dependencies."""

from __future__ import annotations

from dataclasses import dataclass

from fastapi import HTTPException, Request, WebSocket, status

from agy_hub.common.security import NonceReplayCache, verify_internal_request

_GLOBAL_NONCE_CACHE = NonceReplayCache(max_entries=8192)


@dataclass(frozen=True)
class GatewayCaller:
    username: str
    can_write: bool
    can_delete: bool
    role: str = "member"


def _get_nonce_cache(app_state: object) -> NonceReplayCache:
    cache = getattr(app_state, "nonce_cache", None)
    if isinstance(cache, NonceReplayCache):
        return cache
    return _GLOBAL_NONCE_CACHE


async def require_gateway_signature(request: Request) -> GatewayCaller:
    secret: str = request.app.state.internal_secret
    sig_version = (request.headers.get("x-hub-sig-version") or "").strip()
    body_sha_hdr = (request.headers.get("x-hub-body-sha256") or "").strip().lower()
    body_bytes: bytes | None = None
    if sig_version == "2" and body_sha_hdr and body_sha_hdr != "stream":
        body_bytes = await request.body()
    ok, info = verify_internal_request(
        secret=secret,
        method=request.method,
        path=request.url.path,
        headers=request.headers,
        query=request.url.query,
        body_bytes=body_bytes,
        nonce_cache=_get_nonce_cache(request.app.state),
    )
    if not ok or not isinstance(info, dict):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=info if isinstance(info, str) else "Invalid internal signature",
        )
    perms = info.get("permissions", {})
    return GatewayCaller(
        username=str(info.get("user", "unknown")),
        can_write=bool(perms.get("can_write", False)),
        can_delete=bool(perms.get("can_delete", False)),
        role=str(perms.get("role", "member") or "member"),
    )


async def require_write_caller(request: Request) -> GatewayCaller:
    caller = await require_gateway_signature(request)
    if not caller.can_write:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Write permission required")
    return caller


async def require_delete_caller(request: Request) -> GatewayCaller:
    caller = await require_gateway_signature(request)
    if not caller.can_delete:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Delete permission required")
    return caller


def verify_ws_gateway_signature(websocket: WebSocket, internal_secret: str) -> GatewayCaller | None:
    app_state = getattr(websocket.app, "state", None)
    ok, info = verify_internal_request(
        secret=internal_secret,
        method="GET",
        path=websocket.url.path,
        headers=websocket.headers,
        query=websocket.url.query,
        nonce_cache=_get_nonce_cache(app_state),
    )
    if not ok or not isinstance(info, dict):
        return None
    perms = info.get("permissions", {})
    return GatewayCaller(
        username=str(info.get("user", "unknown")),
        can_write=bool(perms.get("can_write", False)),
        can_delete=bool(perms.get("can_delete", False)),
        role=str(perms.get("role", "member") or "member"),
    )
