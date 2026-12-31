"""Gateway authentication service supporting HttpOnly Web cookies and Bearer native tokens."""

from __future__ import annotations

import secrets
import time

from fastapi import HTTPException, Request, Response, WebSocket, status

from agy_hub.common.schemas import TokenPair, UserPermissionGrant, UserProfile
from agy_hub.common.security import (
    dummy_verify_password,
    generate_refresh_token,
    hash_token,
    issue_access_token,
    verify_access_token,
    verify_password,
)
from agy_hub.gateway.config import GatewayConfig
from agy_hub.gateway.db import HubDatabase

ACCESS_COOKIE_NAME = "agy_access"
REFRESH_COOKIE_NAME = "agy_refresh"


def is_native_device_info(device_info: str | None) -> bool:
    """Return True when the session belongs to the native mobile/desktop Flutter client."""
    return "flutter-native" in (device_info or "").strip().lower()


class AuthService:
    def __init__(self, db: HubDatabase, config: GatewayConfig) -> None:
        self.db = db
        self.config = config

    def login(self, username: str, password: str, client_ip: str, device_info: str = "") -> tuple[UserProfile, TokenPair]:
        clean_user = username.strip().lower()
        throttle_key = f"{client_ip}:{clean_user}"
        remaining_lock = self.db.check_login_lock(throttle_key)
        if remaining_lock > 0:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=f"Too many failed login attempts. Try again in {int(remaining_lock) + 1}s.",
            )

        record = self.db.get_user_record_by_username(clean_user)
        if not record:
            dummy_verify_password(password)
            _, locked_until = self.db.record_login_failure(
                throttle_key,
                max_failures=self.config.max_login_failures,
                lockout_seconds=self.config.lockout_seconds,
            )
            if locked_until > 0:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many failed login attempts. Account temporarily locked.",
                )
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid username or password")

        profile: UserProfile = record["profile"]
        if not verify_password(password, record["password_hash"]):
            _, locked_until = self.db.record_login_failure(
                throttle_key,
                max_failures=self.config.max_login_failures,
                lockout_seconds=self.config.lockout_seconds,
            )
            if locked_until > 0:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many failed login attempts. Account temporarily locked.",
                )
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid username or password")

        if not profile.is_active:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Account is disabled")

        self.db.reset_login_failures(throttle_key)
        tokens = self._issue_token_pair(profile, device_info=device_info)
        return profile, tokens

    def issue_tokens_for_profile(self, profile: UserProfile, device_info: str = "") -> TokenPair:
        """Issue a fresh access + refresh token pair for an authenticated profile."""
        return self._issue_token_pair(profile, device_info=device_info)

    def _issue_token_pair(self, profile: UserProfile, device_info: str = "") -> TokenPair:
        access_token = issue_access_token(
            user_id=profile.id,
            username=profile.username,
            display_name=profile.display_name,
            role=profile.role,
            signing_secret=self.config.signing_secret,
            ttl_seconds=self.config.access_token_ttl_seconds,
        )
        raw_refresh = generate_refresh_token()
        session_id = secrets.token_hex(16)
        ttl = (
            self.config.native_refresh_token_ttl_seconds
            if is_native_device_info(device_info)
            else self.config.refresh_token_ttl_seconds
        )
        expires_at = time.time() + ttl
        self.db.create_refresh_session(
            session_id=session_id,
            user_id=profile.id,
            token_hash=hash_token(raw_refresh),
            device_info=device_info,
            expires_at=expires_at,
        )
        return TokenPair(
            access_token=access_token,
            refresh_token=raw_refresh,
            expires_in=self.config.access_token_ttl_seconds,
        )

    def refresh(self, raw_refresh_token: str | None, device_info: str = "") -> tuple[UserProfile, TokenPair]:
        if not raw_refresh_token:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing refresh token")
        token_hash = hash_token(raw_refresh_token)
        session = self.db.get_refresh_session_by_hash(token_hash)
        if not session:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid refresh token")

        profile = self.db.get_user_profile(session["user_id"])
        if not profile or not profile.is_active:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Account inactive or missing")

        is_native = is_native_device_info(session.get("device_info"))

        # Refresh token reuse detection scoped strictly to the token's own family_id,
        # with a 30s grace window for concurrent web refreshes or aborted hard reloads.
        # A revoked/logged-out token in one browser must NEVER collaterally revoke other
        # independent browser sessions of the same user.
        if session["revoked_at"] is not None:
            if not is_native:
                replaced_hash = str(session.get("replaced_by_token_hash") or "").strip()
                if not replaced_hash:
                    # Explicitly logged out or previously revoked without rotation: reject cleanly
                    # without cascading into other active browser sessions.
                    raise HTTPException(
                        status_code=status.HTTP_401_UNAUTHORIZED,
                        detail="Refresh token revoked",
                    )
                recovered = self._try_grace_recover_web_refresh(
                    session=session,
                    profile=profile,
                    device_info=device_info,
                )
                if recovered is not None:
                    return profile, recovered
                family_id = str(session.get("family_id") or "").strip() or str(session["id"])
                self.db.revoke_refresh_family(family_id)
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token reuse detected")
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token revoked")

        if session["expires_at"] <= time.time():
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token expired")

        if is_native:
            new_expires_at = time.time() + self.config.native_refresh_token_ttl_seconds
            if not self.db.touch_refresh_session(session["id"], new_expires_at):
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh session revoked")
            new_access = issue_access_token(
                user_id=profile.id,
                username=profile.username,
                display_name=profile.display_name,
                role=profile.role,
                signing_secret=self.config.signing_secret,
                ttl_seconds=self.config.access_token_ttl_seconds,
            )
            return profile, TokenPair(
                access_token=new_access,
                refresh_token=raw_refresh_token,
                expires_in=self.config.access_token_ttl_seconds,
            )

        new_raw_refresh = generate_refresh_token()
        new_session_id = secrets.token_hex(16)
        new_expires_at = time.time() + self.config.refresh_token_ttl_seconds
        rotated = self.db.rotate_refresh_session(
            old_session_id=session["id"],
            new_session_id=new_session_id,
            new_token_hash=hash_token(new_raw_refresh),
            new_expires_at=new_expires_at,
            device_info=device_info,
        )
        if not rotated:
            # Handle TOCTOU race: another tab/reload may have just rotated this token within the grace window.
            reloaded = self.db.get_refresh_session_by_hash(token_hash)
            if reloaded and reloaded.get("revoked_at") is not None:
                recovered = self._try_grace_recover_web_refresh(
                    session=reloaded,
                    profile=profile,
                    device_info=device_info,
                )
                if recovered is not None:
                    return profile, recovered
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh session rotation failed")

        new_access = issue_access_token(
            user_id=profile.id,
            username=profile.username,
            display_name=profile.display_name,
            role=profile.role,
            signing_secret=self.config.signing_secret,
            ttl_seconds=self.config.access_token_ttl_seconds,
        )
        return profile, TokenPair(
            access_token=new_access,
            refresh_token=new_raw_refresh,
            expires_in=self.config.access_token_ttl_seconds,
        )

    def _try_grace_recover_web_refresh(
        self,
        *,
        session: dict[str, Any],
        profile: UserProfile,
        device_info: str,
        grace_seconds: float = 30.0,
        max_chain_hops: int = 4,
    ) -> TokenPair | None:
        """Recover a legitimately raced or aborted web refresh within the grace window.

        Follows the short replacement chain (up to ``max_chain_hops``) while every hop
        was rotated within ``grace_seconds`` and reaches an active leaf session, then
        rotates that leaf session and returns a fresh refresh cookie so the browser is
        healed instead of getting stuck holding a revoked cookie.
        """
        now = time.time()
        revoked_at = session.get("revoked_at")
        if revoked_at is None:
            return None
        revoked_age = now - float(revoked_at)
        if not (0.0 <= revoked_age <= grace_seconds) or float(session["expires_at"]) <= now:
            return None

        cur: dict[str, Any] | None = session
        for _ in range(max_chain_hops):
            replaced_hash = str((cur or {}).get("replaced_by_token_hash") or "").strip()
            if not replaced_hash:
                return None
            nxt = self.db.get_refresh_session_by_hash(replaced_hash)
            if nxt is None or float(nxt["expires_at"]) <= now:
                return None
            if nxt.get("revoked_at") is None:
                # Active leaf successor found: rotate it to heal the browser's cookie jar.
                new_access = issue_access_token(
                    user_id=profile.id,
                    username=profile.username,
                    display_name=profile.display_name,
                    role=profile.role,
                    signing_secret=self.config.signing_secret,
                    ttl_seconds=self.config.access_token_ttl_seconds,
                )
                new_raw_refresh = generate_refresh_token()
                new_session_id = secrets.token_hex(16)
                new_expires_at = now + self.config.refresh_token_ttl_seconds
                rotated = self.db.rotate_refresh_session(
                    old_session_id=nxt["id"],
                    new_session_id=new_session_id,
                    new_token_hash=hash_token(new_raw_refresh),
                    new_expires_at=new_expires_at,
                    device_info=device_info,
                )
                return TokenPair(
                    access_token=new_access,
                    refresh_token=new_raw_refresh if rotated else "",
                    expires_in=self.config.access_token_ttl_seconds,
                )
            hop_age = now - float(nxt["revoked_at"])
            if not (0.0 <= hop_age <= grace_seconds):
                return None
            cur = nxt
        return None

    def logout(self, raw_refresh_token: str | None) -> None:
        if raw_refresh_token:
            self.db.revoke_refresh_session_by_hash(hash_token(raw_refresh_token))

    def authenticate_token(self, raw_token: str | None) -> UserProfile | None:
        if not raw_token:
            return None
        payload = verify_access_token(raw_token, self.config.signing_secret)
        if not payload:
            return None
        uid = payload.get("uid")
        if not isinstance(uid, int):
            return None
        profile = self.db.get_user_profile(uid)
        if not profile or not profile.is_active:
            return None
        return profile

    @staticmethod
    def _extract_bearer(auth_header: str | None) -> str | None:
        if not auth_header:
            return None
        parts = auth_header.strip().split(" ", 1)
        if len(parts) == 2 and parts[0].lower() == "bearer":
            return parts[1].strip()
        return None

    def authenticate_http(self, request: Request) -> UserProfile:
        token = self._extract_bearer(request.headers.get("Authorization")) or request.cookies.get(ACCESS_COOKIE_NAME)
        profile = self.authenticate_token(token)
        if not profile:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Unauthorized")
        return profile

    def check_ws_origin(self, websocket: WebSocket) -> bool:
        """Prevent Cross-Site WebSocket Hijacking (CSWSH) when authenticating via cookies."""
        if self._extract_bearer(websocket.headers.get("authorization")):
            return True
        origin = (websocket.headers.get("origin") or "").strip().rstrip("/")
        if not origin:
            return True
        if origin in self.config.allowed_origins:
            return True
        host = (
            websocket.headers.get("x-forwarded-host")
            or websocket.headers.get("host")
            or ""
        ).split(",")[0].strip().lower()
        if host and origin.lower() in (f"https://{host}", f"http://{host}"):
            return True
        return False

    def authenticate_ws(self, websocket: WebSocket) -> UserProfile | None:
        if not self.check_ws_origin(websocket):
            return None
        token = self._extract_bearer(websocket.headers.get("authorization")) or websocket.cookies.get(ACCESS_COOKIE_NAME)
        return self.authenticate_token(token)

    def check_node_access(
        self,
        user: UserProfile,
        node_id: str,
        require_write: bool = False,
        require_delete: bool = False,
    ) -> UserPermissionGrant:
        if node_id not in self.config.nodes:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Unknown node: {node_id}")
        grant = user.node_permissions.get(node_id)
        if not grant:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=f"Access denied to node '{node_id}'")
        if require_write and not grant.can_write:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=f"Write permission required on '{node_id}'")
        if require_delete and not grant.can_delete:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=f"Delete permission required on '{node_id}'")
        return grant

    @staticmethod
    def _is_https_request(request: Request) -> bool:
        if (request.url.scheme or "").lower() == "https":
            return True
        peer = request.client.host if request.client else ""
        if peer in ("127.0.0.1", "::1", "localhost"):
            xfp = (request.headers.get("x-forwarded-proto") or "").split(",", 1)[0].strip().lower()
            if xfp == "https":
                return True
        return False

    def set_auth_cookies(
        self,
        response: Response,
        tokens: TokenPair,
        *,
        request: Request | None = None,
    ) -> None:
        effective_secure = self.config.cookie_secure
        if effective_secure and request is not None and not self._is_https_request(request):
            # Direct LAN HTTP access cannot persist Secure cookies in browsers; keep Secure=True on HTTPS.
            effective_secure = False
        response.set_cookie(
            key=ACCESS_COOKIE_NAME,
            value=tokens.access_token,
            max_age=self.config.access_token_ttl_seconds,
            path="/",
            httponly=True,
            secure=effective_secure,
            samesite="lax",
        )
        if tokens.refresh_token:
            response.set_cookie(
                key=REFRESH_COOKIE_NAME,
                value=tokens.refresh_token,
                max_age=self.config.refresh_token_ttl_seconds,
                path="/api/v2/auth",
                httponly=True,
                secure=effective_secure,
                samesite="lax",
            )

    def clear_auth_cookies(self, response: Response) -> None:
        response.delete_cookie(key=ACCESS_COOKIE_NAME, path="/")
        response.delete_cookie(key=REFRESH_COOKIE_NAME, path="/api/v2/auth")
