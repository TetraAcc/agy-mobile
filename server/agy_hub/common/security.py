"""Cryptographic helpers: scrypt password hashing, HMAC tokens, internal request signing, and file tickets."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
import time
from collections.abc import Mapping
from typing import Any

_SCRYPT_N = 16384
_SCRYPT_R = 8
_SCRYPT_P = 1
_SCRYPT_DKLEN = 32
_SCRYPT_SALT_BYTES = 16

_WEAK_SECRET_MARKERS = (
    "change_me",
    "your_secure",
    "replace_with",
    "placeholder",
    "example_secret",
    "secret_here",
    "88db71c100c87ff17fb082f95572e1fc",
)


class SecretValidationError(ValueError):
    """Raised when a required cryptographic secret is missing, short, or a placeholder."""


def validate_secret(secret: str, name: str = "secret") -> str:
    """Validate that a configured secret meets minimum length and is not a placeholder."""
    if not isinstance(secret, str):
        raise SecretValidationError(f"{name} must be a string")
    cleaned = secret.strip()
    if len(cleaned) < 24:
        raise SecretValidationError(f"{name} must be at least 24 characters long")
    lower = cleaned.lower()
    for marker in _WEAK_SECRET_MARKERS:
        if marker in lower:
            raise SecretValidationError(f"{name} appears to contain a placeholder or leaked default value")
    return cleaned


def _b64url_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64url_decode(data: str) -> bytes:
    padding = "=" * (-len(data) % 4)
    return base64.urlsafe_b64decode(data + padding)


def hash_password(password: str) -> str:
    """Hash a user password using per-user salted scrypt."""
    if not password:
        raise ValueError("Password must not be empty")
    salt = secrets.token_bytes(_SCRYPT_SALT_BYTES)
    dk = hashlib.scrypt(
        password.encode("utf-8"),
        salt=salt,
        n=_SCRYPT_N,
        r=_SCRYPT_R,
        p=_SCRYPT_P,
        dklen=_SCRYPT_DKLEN,
    )
    salt_b64 = base64.b64encode(salt).decode("ascii")
    dk_b64 = base64.b64encode(dk).decode("ascii")
    return f"scrypt${_SCRYPT_N}${_SCRYPT_R}${_SCRYPT_P}${salt_b64}${dk_b64}"


def verify_password(password: str, stored: str) -> bool:
    """Verify a password against a stored scrypt hash in constant time.

    Rejects plain-text or unsalted SHA256 formats outright.
    """
    if not password or not stored or not stored.startswith("scrypt$"):
        return False
    parts = stored.split("$")
    if len(parts) != 6:
        return False
    _, n_str, r_str, p_str, salt_b64, dk_b64 = parts
    try:
        n = int(n_str)
        r = int(r_str)
        p = int(p_str)
        salt = base64.b64decode(salt_b64, validate=True)
        expected_dk = base64.b64decode(dk_b64, validate=True)
        if n <= 1 or r <= 0 or p <= 0 or not salt or not expected_dk:
            return False
        derived = hashlib.scrypt(
            password.encode("utf-8"),
            salt=salt,
            n=n,
            r=r,
            p=p,
            dklen=len(expected_dk),
        )
        return hmac.compare_digest(derived, expected_dk)
    except Exception:
        return False


def dummy_verify_password(password: str) -> None:
    """Perform constant-cost scrypt work when a username does not exist."""
    hashlib.scrypt(
        password.encode("utf-8"),
        salt=b"agy_hub_dummy_salt",
        n=_SCRYPT_N,
        r=_SCRYPT_R,
        p=_SCRYPT_P,
        dklen=_SCRYPT_DKLEN,
    )


def generate_refresh_token() -> str:
    """Generate a high-entropy opaque refresh token."""
    return secrets.token_urlsafe(48)


def hash_token(raw_token: str) -> str:
    """Hash a high-entropy random token (refresh token) for DB storage."""
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def _sign_payload(payload: dict[str, Any], secret: str) -> str:
    payload_bytes = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    payload_b64 = _b64url_encode(payload_bytes)
    sig = hmac.new(secret.encode("utf-8"), payload_b64.encode("ascii"), hashlib.sha256).digest()
    return f"{payload_b64}.{_b64url_encode(sig)}"


def _verify_payload(token: str, secret: str) -> dict[str, Any] | None:
    if not token or token.count(".") != 1:
        return None
    payload_b64, sig_b64 = token.split(".", 1)
    try:
        expected_sig = hmac.new(secret.encode("utf-8"), payload_b64.encode("ascii"), hashlib.sha256).digest()
        provided_sig = _b64url_decode(sig_b64)
        if not hmac.compare_digest(expected_sig, provided_sig):
            return None
        payload = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
        if not isinstance(payload, dict):
            return None
        exp = payload.get("exp")
        if not isinstance(exp, (int, float)) or exp <= time.time():
            return None
        return payload
    except Exception:
        return None


def issue_access_token(
    user_id: int,
    username: str,
    display_name: str,
    role: str,
    signing_secret: str,
    ttl_seconds: int = 1800,
) -> str:
    """Issue a signed short-lived stateless access token."""
    now = int(time.time())
    payload = {
        "typ": "access",
        "uid": user_id,
        "sub": username,
        "name": display_name,
        "role": role,
        "iat": now,
        "exp": now + ttl_seconds,
        "jti": secrets.token_hex(8),
    }
    return _sign_payload(payload, signing_secret)


def verify_access_token(token: str, signing_secret: str) -> dict[str, Any] | None:
    """Verify access token signature, type, and expiration."""
    payload = _verify_payload(token, signing_secret)
    if not payload or payload.get("typ") != "access":
        return None
    return payload


import threading
from collections import OrderedDict


class NonceReplayCache:
    """Thread-safe bounded TTL cache for anti-replay HMAC nonce verification."""

    def __init__(self, max_entries: int = 8192) -> None:
        self._max_entries = max(128, int(max_entries))
        self._lock = threading.Lock()
        self._seen: OrderedDict[str, float] = OrderedDict()

    def check_and_record(self, nonce: str, ttl_seconds: float) -> bool:
        """Return True if nonce is fresh and recorded; False if replayed."""
        now = time.monotonic()
        expire_at = now + max(1.0, float(ttl_seconds))
        with self._lock:
            while self._seen:
                oldest_key, oldest_exp = next(iter(self._seen.items()))
                if oldest_exp <= now:
                    self._seen.pop(oldest_key, None)
                else:
                    break
            existing = self._seen.get(nonce)
            if existing is not None and existing > now:
                return False
            self._seen[nonce] = expire_at
            self._seen.move_to_end(nonce)
            while len(self._seen) > self._max_entries:
                self._seen.popitem(last=False)
            return True


def _canonical_internal_string(
    method: str,
    path: str,
    ts: str,
    nonce: str,
    user: str,
    permissions: str,
    *,
    query: str | None = None,
    body_sha256: str | None = None,
) -> bytes:
    if query is None and body_sha256 is None:
        return f"{method.upper()}\n{path}\n{ts}\n{nonce}\n{user}\n{permissions}".encode("utf-8")
    return (
        f"v2\n{method.upper()}\n{path}\n{query or ''}\n{body_sha256 or ''}\n"
        f"{ts}\n{nonce}\n{user}\n{permissions}"
    ).encode("utf-8")


def sign_internal_request(
    secret: str,
    method: str,
    path: str,
    user: str,
    permissions: str,
    timestamp: int | None = None,
    nonce: str | None = None,
    query: str | None = None,
    body_sha256: str | None = None,
) -> dict[str, str]:
    """Build HMAC-signed headers for Gateway -> Node Agent internal calls."""
    ts_str = str(int(time.time()) if timestamp is None else int(timestamp))
    nonce_str = nonce or secrets.token_hex(12)
    use_v2 = query is not None or body_sha256 is not None
    msg = _canonical_internal_string(
        method,
        path,
        ts_str,
        nonce_str,
        user,
        permissions,
        query=query if use_v2 else None,
        body_sha256=body_sha256 if use_v2 else None,
    )
    sig = hmac.new(secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()
    headers = {
        "X-Hub-Timestamp": ts_str,
        "X-Hub-Nonce": nonce_str,
        "X-Hub-User": user,
        "X-Hub-Permissions": permissions,
        "X-Hub-Signature": sig,
    }
    if use_v2:
        headers["X-Hub-Sig-Version"] = "2"
        if body_sha256 is not None:
            headers["X-Hub-Body-SHA256"] = body_sha256
    return headers


def verify_internal_request(
    secret: str,
    method: str,
    path: str,
    headers: Mapping[str, str],
    max_skew_seconds: int = 60,
    *,
    query: str = "",
    body_bytes: bytes | None = None,
    nonce_cache: NonceReplayCache | None = None,
) -> tuple[bool, dict[str, Any] | str]:
    """Verify Gateway -> Node Agent HMAC headers, anti-replay nonce, and optional v2 query/body digest."""
    lowered = {k.lower(): v for k, v in headers.items()}
    ts_str = lowered.get("x-hub-timestamp", "")
    nonce = lowered.get("x-hub-nonce", "")
    user = lowered.get("x-hub-user", "")
    permissions = lowered.get("x-hub-permissions", "")
    provided_sig = lowered.get("x-hub-signature", "")
    sig_version = lowered.get("x-hub-sig-version", "").strip()
    header_body_sha = lowered.get("x-hub-body-sha256", "").strip().lower()

    if not ts_str or not nonce or not user or not provided_sig:
        return False, "Missing internal signature headers"

    try:
        ts_val = int(ts_str)
    except ValueError:
        return False, "Invalid timestamp header"

    if abs(time.time() - ts_val) > max_skew_seconds:
        return False, "Internal request timestamp expired"

    if sig_version == "2":
        if header_body_sha and header_body_sha != "stream" and body_bytes is not None:
            actual_body_sha = hashlib.sha256(body_bytes).hexdigest()
            if not hmac.compare_digest(actual_body_sha, header_body_sha):
                return False, "Request body digest mismatch"
        msg = _canonical_internal_string(
            method,
            path,
            ts_str,
            nonce,
            user,
            permissions,
            query=query,
            body_sha256=header_body_sha,
        )
    else:
        msg = _canonical_internal_string(method, path, ts_str, nonce, user, permissions)

    expected_sig = hmac.new(secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected_sig, provided_sig.lower()):
        return False, "Invalid internal request signature"

    if nonce_cache is not None:
        if not nonce_cache.check_and_record(nonce, ttl_seconds=max_skew_seconds * 2 + 10):
            return False, "Internal request nonce replayed"

    try:
        perm_obj = json.loads(permissions) if permissions else {}
        if not isinstance(perm_obj, dict):
            perm_obj = {}
    except Exception:
        perm_obj = {}

    return True, {
        "user": user,
        "permissions": perm_obj,
        "timestamp": ts_val,
        "nonce": nonce,
    }


def issue_file_ticket(
    secret: str,
    node_id: str,
    root_id: str,
    rel_path: str,
    username: str,
    ttl_seconds: int = 60,
) -> str:
    """Issue a short-lived single-file download/media ticket."""
    now = int(time.time())
    payload = {
        "typ": "file_ticket",
        "node_id": node_id,
        "root_id": root_id,
        "rel_path": rel_path,
        "username": username,
        "iat": now,
        "exp": now + ttl_seconds,
        "nonce": secrets.token_hex(8),
    }
    return _sign_payload(payload, secret)


def verify_file_ticket(secret: str, ticket: str) -> dict[str, Any] | None:
    """Verify a short-lived single-file ticket."""
    payload = _verify_payload(ticket, secret)
    if not payload or payload.get("typ") != "file_ticket":
        return None
    return payload
