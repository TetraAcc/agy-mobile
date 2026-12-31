"""Unified HTTP and WebSocket transparent reverse proxy from Gateway to Node Agents."""

from __future__ import annotations

import asyncio
import hashlib
import json
import logging
import re
from typing import Any, AsyncIterator, Callable
from urllib.parse import parse_qs

import httpx
import websockets
from fastapi import Request, WebSocket, WebSocketDisconnect
from fastapi.responses import JSONResponse, StreamingResponse

from agy_hub.common.schemas import UserPermissionGrant, UserProfile
from agy_hub.common.security import sign_internal_request
from agy_hub.gateway.config import NodeConfig

logger = logging.getLogger(__name__)

_STREAM_UPLOAD_RE = re.compile(r"^/agent/sessions/[^/]+/uploads$")
_MAX_WS_EARLY_FRAMES = 64
_MAX_WS_EARLY_BYTES = 512 * 1024
_MAX_BUFFERED_PROXY_BODY_BYTES = 16 * 1024 * 1024

_FORWARD_REQ_HEADERS = {"content-type", "accept", "range", "if-none-match", "if-modified-since"}
_SKIP_RESP_HEADERS = {
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
    "content-encoding",
}


def _to_ws_url(base_url: str, upstream_path: str) -> str:
    if base_url.startswith("https://"):
        ws_base = "wss://" + base_url[8:]
    elif base_url.startswith("http://"):
        ws_base = "ws://" + base_url[7:]
    else:
        ws_base = f"ws://{base_url}"
    return f"{ws_base}{upstream_path}"


async def proxy_http_to_node(
    request: Request,
    node_cfg: NodeConfig,
    upstream_path: str,
    user: UserProfile,
    perms: UserPermissionGrant,
    internal_secret: str,
    http_client: httpx.AsyncClient,
    override_query: str | None = None,
    use_v2_signature: bool = True,
) -> Any:
    """Proxy an authorized HTTP request to a Node Agent with HMAC internal signatures."""
    query_str = request.url.query if override_query is None else override_query
    target_url = f"{node_cfg.base_url}{upstream_path}"
    if query_str:
        target_url = f"{target_url}?{query_str}"

    perm_json = json.dumps(
        {"can_write": perms.can_write, "can_delete": perms.can_delete, "role": user.role},
        separators=(",", ":"),
        sort_keys=True,
    )

    is_stream_upload = (
        upstream_path == "/agent/files/receive-transfer"
        or bool(_STREAM_UPLOAD_RE.match(upstream_path))
    )
    if is_stream_upload:
        req_content: Any = request.stream()
        body_sha256 = "stream"
        req_timeout: httpx.Timeout | None = httpx.Timeout(connect=10.0, read=600.0, write=600.0, pool=15.0)
        max_attempts = 1
    else:
        body = await request.body()
        if len(body) > _MAX_BUFFERED_PROXY_BODY_BYTES:
            return JSONResponse(status_code=413, content={"detail": "Request payload too large"})
        req_content = body if body else None
        body_sha256 = hashlib.sha256(body).hexdigest()
        req_timeout = None
        max_attempts = 2 if request.method == "GET" else 1

    async def _send_upstream(sig_v2: bool) -> tuple[httpx.Response | None, Exception | None]:
        resp: httpx.Response | None = None
        err: Exception | None = None
        for attempt in range(max_attempts):
            sign_kwargs: dict[str, Any] = {
                "secret": internal_secret,
                "method": request.method,
                "path": upstream_path,
                "user": user.username,
                "permissions": perm_json,
            }
            if sig_v2:
                sign_kwargs["query"] = query_str
                sign_kwargs["body_sha256"] = body_sha256
            signed_headers = sign_internal_request(**sign_kwargs)
            fwd_headers = dict(signed_headers)
            for k, v in request.headers.items():
                kl = k.lower()
                if kl in _FORWARD_REQ_HEADERS or (is_stream_upload and kl == "content-length"):
                    fwd_headers[k] = v
            try:
                build_kwargs: dict[str, Any] = {
                    "method": request.method,
                    "url": target_url,
                    "headers": fwd_headers,
                    "content": req_content,
                }
                if req_timeout is not None:
                    build_kwargs["timeout"] = req_timeout
                upstream_req = http_client.build_request(**build_kwargs)
                resp = await http_client.send(upstream_req, stream=True)
                break
            except (httpx.RemoteProtocolError, httpx.ConnectTimeout) as exc:
                err = exc
                if attempt + 1 < max_attempts:
                    continue
            except httpx.HTTPError as exc:
                err = exc
                break
        return resp, err

    upstream_resp, last_exc = await _send_upstream(use_v2_signature)

    # Graceful rolling-upgrade fallback: if a buffered request signed with v2 hits an older
    # Node Agent that rejects v2 signatures with 401, retry once with v1 before failing.
    if (
        upstream_resp is not None
        and upstream_resp.status_code == 401
        and use_v2_signature
        and not is_stream_upload
    ):
        try:
            await upstream_resp.aclose()
        except Exception:
            pass
        upstream_resp, last_exc = await _send_upstream(False)

    if upstream_resp is None:
        logger.warning(
            "Upstream HTTP proxy error to %s: [%s] %s",
            target_url,
            type(last_exc).__name__,
            last_exc,
        )
        return JSONResponse(status_code=502, content={"detail": f"Node unavailable: {last_exc}"})

    # Never forward upstream Agent 401 (internal HMAC auth failure) as a client 401,
    # otherwise the frontend misinterprets it as an expired user JWT and loops refresh/logout.
    if upstream_resp.status_code == 401:
        detail = "Invalid internal request signature"
        try:
            raw_err = await upstream_resp.aread()
            parsed_err = json.loads(raw_err.decode("utf-8", errors="replace"))
            if isinstance(parsed_err, dict) and parsed_err.get("detail"):
                detail = str(parsed_err["detail"])
        except Exception:
            pass
        finally:
            try:
                await upstream_resp.aclose()
            except Exception:
                pass
        logger.warning("Upstream Agent rejected internal auth on %s: %s", target_url, detail)
        return JSONResponse(
            status_code=502,
            content={"detail": f"Node internal authentication failed: {detail}"},
        )

    has_content_encoding = any(k.lower() == "content-encoding" for k in upstream_resp.headers.keys())
    resp_headers = {
        k: v
        for k, v in upstream_resp.headers.items()
        if k.lower() not in _SKIP_RESP_HEADERS and not (has_content_encoding and k.lower() == "content-length")
    }
    async def _iter_and_close() -> AsyncIterator[bytes]:
        try:
            async for chunk in upstream_resp.aiter_bytes():
                yield chunk
        finally:
            await upstream_resp.aclose()

    return StreamingResponse(
        _iter_and_close(),
        status_code=upstream_resp.status_code,
        headers=resp_headers,
    )


async def proxy_ws_to_node(
    client_ws: WebSocket,
    node_cfg: NodeConfig,
    upstream_path: str,
    user: UserProfile,
    perms: UserPermissionGrant,
    internal_secret: str,
    ws_connector: Any = None,
    node_id: str = "",
    on_session_subscription_change: Callable[[str, str, bool], None] | None = None,
    upstream_query: str = "",
    use_v2_signature: bool = True,
) -> None:
    """Bridge a single authenticated client WebSocket to the target Node Agent."""
    upstream_url = _to_ws_url(node_cfg.base_url, upstream_path)
    if upstream_query:
        upstream_url = f"{upstream_url}?{upstream_query}"
    perm_json = json.dumps(
        {"can_write": perms.can_write, "can_delete": perms.can_delete, "role": user.role},
        separators=(",", ":"),
        sort_keys=True,
    )
    ws_sign_kwargs: dict[str, Any] = {
        "secret": internal_secret,
        "method": "GET",
        "path": upstream_path,
        "user": user.username,
        "permissions": perm_json,
    }
    if use_v2_signature:
        ws_sign_kwargs["query"] = upstream_query
        ws_sign_kwargs["body_sha256"] = "stream"
    signed_headers = sign_internal_request(**ws_sign_kwargs)

    # Accept the client WebSocket immediately so client->gateway handshake overlaps
    # with gateway->agent upstream connection, shaving a full round-trip latency.
    await client_ws.accept()
    subscribed_sids: set[str] = set()

    if on_session_subscription_change is not None and node_id and upstream_query:
        init_sid = (parse_qs(upstream_query).get("session_id") or [""])[0].strip()
        if init_sid:
            subscribed_sids.add(init_sid)
            try:
                on_session_subscription_change(node_id, init_sid, True)
            except Exception:
                pass

    def _track_client_command(raw_text: str) -> None:
        if on_session_subscription_change is None or not node_id:
            return
        try:
            payload = json.loads(raw_text)
        except Exception:
            return
        if not isinstance(payload, dict):
            return
        cmd_type = str(payload.get("type") or "").strip().lower()
        sid = str(payload.get("session_id") or "").strip()
        if not sid:
            return
        if cmd_type == "subscribe":
            if sid not in subscribed_sids:
                subscribed_sids.add(sid)
                try:
                    on_session_subscription_change(node_id, sid, True)
                except Exception:
                    pass
        elif cmd_type == "unsubscribe":
            if sid in subscribed_sids:
                subscribed_sids.discard(sid)
                try:
                    on_session_subscription_change(node_id, sid, False)
                except Exception:
                    pass

    upstream_ctx: Any = None
    upstream_ws: Any = None
    upstream_failed = False
    upstream_flushed = False
    early_frames: list[str | bytes] = []
    early_bytes = 0

    async def _connect_upstream() -> None:
        nonlocal upstream_ctx, upstream_ws, upstream_failed
        try:
            if ws_connector is None:
                upstream_ctx = websockets.connect(
                    upstream_url,
                    additional_headers=signed_headers,
                    open_timeout=10.0,
                    ping_interval=25.0,
                    ping_timeout=30.0,
                )
            else:
                upstream_ctx = ws_connector(upstream_url, additional_headers=signed_headers)
            upstream_ws = await upstream_ctx.__aenter__()
        except Exception as exc:
            upstream_failed = True
            upstream_ctx = None
            logger.warning("Upstream WS connection failed to %s: [%s] %s", upstream_url, type(exc).__name__, exc)

    async def client_to_upstream() -> None:
        nonlocal early_bytes
        try:
            while True:
                msg = await client_ws.receive()
                msg_type = msg.get("type")
                if msg_type == "websocket.disconnect":
                    break
                if "text" in msg and msg["text"] is not None:
                    text_payload = msg["text"]
                    _track_client_command(text_payload)
                    if not upstream_flushed or upstream_ws is None:
                        frame_len = len(text_payload.encode("utf-8", errors="ignore"))
                        if len(early_frames) >= _MAX_WS_EARLY_FRAMES or (early_bytes + frame_len) > _MAX_WS_EARLY_BYTES:
                            await client_ws.close(code=4429, reason="Too many buffered frames")
                            break
                        early_frames.append(text_payload)
                        early_bytes += frame_len
                    else:
                        await upstream_ws.send(text_payload)
                elif "bytes" in msg and msg["bytes"] is not None:
                    byte_payload = msg["bytes"]
                    if not upstream_flushed or upstream_ws is None:
                        if len(early_frames) >= _MAX_WS_EARLY_FRAMES or (early_bytes + len(byte_payload)) > _MAX_WS_EARLY_BYTES:
                            await client_ws.close(code=4429, reason="Too many buffered frames")
                            break
                        early_frames.append(byte_payload)
                        early_bytes += len(byte_payload)
                    else:
                        await upstream_ws.send(byte_payload)
        except WebSocketDisconnect:
            pass
        except Exception as exc:
            logger.debug("WS client_to_upstream ended: %s", exc)

    async def upstream_to_client() -> None:
        assert upstream_ws is not None
        try:
            async for payload in upstream_ws:
                if isinstance(payload, bytes):
                    await client_ws.send_bytes(payload)
                else:
                    await client_ws.send_text(str(payload))
        except Exception as exc:
            logger.debug("WS upstream_to_client ended: %s", exc)

    t_connect = asyncio.create_task(_connect_upstream())
    t_up = asyncio.create_task(client_to_upstream())
    t_down: asyncio.Task[None] | None = None
    try:
        done_init, _ = await asyncio.wait({t_connect, t_up}, return_when=asyncio.FIRST_COMPLETED)
        if t_up in done_init and t_connect not in done_init:
            t_connect.cancel()
            await asyncio.gather(t_connect, return_exceptions=True)
            return

        if upstream_failed or upstream_ws is None:
            t_up.cancel()
            await asyncio.gather(t_up, return_exceptions=True)
            try:
                await client_ws.close(code=4502, reason="Node unreachable")
            except Exception:
                pass
            return

        if t_up in done_init:
            # Client already disconnected right as upstream finished connecting.
            return

        while early_frames:
            await upstream_ws.send(early_frames.pop(0))
        upstream_flushed = True

        t_down = asyncio.create_task(upstream_to_client())
        done, pending = await asyncio.wait({t_up, t_down}, return_when=asyncio.FIRST_COMPLETED)
        for task in pending:
            task.cancel()
        await asyncio.gather(*pending, return_exceptions=True)
        for task in done:
            _ = task.exception() if not task.cancelled() else None
    finally:
        for task in (t_connect, t_up, t_down):
            if task is not None and not task.done():
                task.cancel()
        await asyncio.gather(*(t for t in (t_connect, t_up, t_down) if t is not None), return_exceptions=True)
        if on_session_subscription_change is not None and node_id:
            for sid in list(subscribed_sids):
                try:
                    on_session_subscription_change(node_id, sid, False)
                except Exception:
                    pass
        subscribed_sids.clear()
        if upstream_ctx is not None:
            try:
                await upstream_ctx.__aexit__(None, None, None)
            except Exception:
                pass
        try:
            await client_ws.close()
        except Exception:
            pass
