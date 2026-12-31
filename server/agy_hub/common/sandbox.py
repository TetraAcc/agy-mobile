"""Sandboxed root registry, path traversal prevention, sensitive-file blocklist, and binary sniffing."""

from __future__ import annotations

import contextlib
import hashlib
import io
import os
import re
import stat as stat_mod
import sys
import tempfile
import threading
import urllib.parse
from pathlib import Path
from typing import Iterator

if sys.platform == "win32":
    import msvcrt
else:
    import fcntl

from agy_hub.common.schemas import (
    FileContentResponse,
    FileEntry,
    FileRootItem,
    FileTreeResponse,
    WriteFileContentResponse,
)

SENSITIVE_PATTERNS: list[str] = [
    r"(?:^|[\\/])\.ssh(?:[\\/]|$)",
    r"(?:^|[\\/])\.gnupg(?:[\\/]|$)",
    r"(?:^|[\\/])\.aws(?:[\\/]|$)",
    r"(?:^|[\\/])\.git(?:[\\/]|$)",
    r"(?:^|[\\/])\.netrc$",
    r"(?:^|[\\/])\.git-credentials$",
    r"(?:^|[\\/])id_rsa(?:\.|$)",
    r"(?:^|[\\/])id_ed25519(?:\.|$)",
    r"(?:^|[\\/])id_ecdsa(?:\.|$)",
    r"(?:^|[\\/])known_hosts$",
    r"(?:^|[\\/])authorized_keys$",
    r"(?:^|[\\/])\.env(?:\.|$)",
    r"(?:^|[\\/])server_config\.json$",
    r"(?:^|[\\/])gateway_config\.json$",
    r"(?:^|[\\/])agent_config\.json$",
    r"(?:^|[\\/])sessions\.json$",
    r"(?:^|[\\/])hub\.db(?:-wal|-shm)?$",
    r"(?:^|[\\/])mail\.sqlite3(?:-wal|-shm)?$",
    r"(?:^|[\\/])etc[\\/](?:shadow|passwd)$",
    r"(?:^|[\\/])Windows[\\/]System32[\\/]config(?:[\\/]|$)",
    r"(?:^|[\\/])key\.properties$",
    r"\.(?:jks|keystore|pfx|p12|pem|key)$",
]

BINARY_EXTENSIONS: set[str] = {
    ".zip", ".tar", ".gz", ".tgz", ".bz2", ".xz", ".7z", ".rar",
    ".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".ico",
    ".pdf", ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx",
    ".exe", ".dll", ".so", ".dylib", ".bin", ".iso", ".apk", ".msi",
    ".pyc", ".wasm", ".class", ".o", ".a", ".lib", ".db", ".sqlite",
    ".mp3", ".wav", ".ogg", ".flac", ".mp4", ".mkv", ".avi", ".mov", ".webm",
}

_HIDDEN_LIST_IGNORE = {".env.example", ".gitignore"}
_SKIP_DIR_NAMES = {"node_modules", "build", ".dart_tool", "__pycache__", "venv", ".venv"}
_WRITE_LOCKS_GUARD = threading.Lock()
_WRITE_LOCKS: dict[str, tuple[threading.Lock, int]] = {}


@contextlib.contextmanager
def _write_lock_for(path_obj: Path) -> Iterator[None]:
    """Acquire a ref-counted in-process lock plus a cross-process advisory lock."""
    raw_resolved = str(path_obj.resolve())
    # Preserve case on POSIX filesystems; fold only on Windows.
    key = os.path.normcase(raw_resolved) if sys.platform == "win32" else raw_resolved
    with _WRITE_LOCKS_GUARD:
        entry = _WRITE_LOCKS.get(key)
        if entry is None:
            lock = threading.Lock()
            _WRITE_LOCKS[key] = (lock, 1)
        else:
            lock, ref_count = entry
            _WRITE_LOCKS[key] = (lock, ref_count + 1)

    lock_hash = hashlib.sha256(key.encode("utf-8")).hexdigest()[:24]
    lock_file_path = Path(tempfile.gettempdir()) / f"agy_edit_{lock_hash}.lock"
    lock_fd: int | None = None
    try:
        with lock:
            try:
                lock_fd = os.open(str(lock_file_path), os.O_CREAT | os.O_RDWR, 0o600)
                if sys.platform == "win32":
                    os.lseek(lock_fd, 0, os.SEEK_SET)
                    msvcrt.locking(lock_fd, msvcrt.LK_LOCK, 1)
                else:
                    fcntl.flock(lock_fd, fcntl.LOCK_EX)
            except OSError:
                if lock_fd is not None:
                    try:
                        os.close(lock_fd)
                    except OSError:
                        pass
                    lock_fd = None
            try:
                yield
            finally:
                if lock_fd is not None:
                    try:
                        if sys.platform == "win32":
                            os.lseek(lock_fd, 0, os.SEEK_SET)
                            msvcrt.locking(lock_fd, msvcrt.LK_UNLCK, 1)
                        else:
                            fcntl.flock(lock_fd, fcntl.LOCK_UN)
                    except OSError:
                        pass
                    try:
                        os.close(lock_fd)
                    except OSError:
                        pass
    finally:
        with _WRITE_LOCKS_GUARD:
            cur = _WRITE_LOCKS.get(key)
            if cur is not None:
                cur_lock, ref_count = cur
                if ref_count <= 1:
                    _WRITE_LOCKS.pop(key, None)
                else:
                    _WRITE_LOCKS[key] = (cur_lock, ref_count - 1)


class SandboxError(PermissionError):
    """Raised when a path escapes registered roots or hits sensitive files."""

    def __init__(self, message: str, status_code: int = 403) -> None:
        super().__init__(message)
        self.status_code = status_code


class BinaryFileError(ValueError):
    """Raised when trying to view a binary file as plain text."""

    def __init__(self, message: str = "Binary file cannot be rendered as text") -> None:
        super().__init__(message)
        self.status_code = 415


def is_sensitive_path(path_obj: Path) -> bool:
    """Return True if path matches any sensitive credential/config pattern."""
    raw = str(path_obj)
    # Strip Windows NTFS Alternate Data Streams (e.g. file.json::$DATA) and trailing dots/spaces
    cleaned_raw = re.sub(r":[^\\/]+$", "", raw).rstrip(". ")
    norm = os.path.normcase(cleaned_raw)
    for pattern in SENSITIVE_PATTERNS:
        if (
            re.search(pattern, raw, re.IGNORECASE)
            or re.search(pattern, cleaned_raw, re.IGNORECASE)
            or re.search(pattern, norm, re.IGNORECASE)
        ):
            return True
    return False


def is_binary_file(path_obj: Path) -> bool:
    """Detect binary file by extension and null-byte sniffing."""
    if path_obj.suffix.lower() in BINARY_EXTENSIONS:
        return True
    name_lower = path_obj.name.lower()
    if name_lower.endswith(".tar.gz"):
        return True
    try:
        with open(path_obj, "rb") as f:
            chunk = f.read(2048)
        if b"\x00" in chunk:
            return True
    except OSError:
        pass
    return False


_LINE_ANCHOR_RE = re.compile(r"#L\d+(?:-L?\d+)?$", re.IGNORECASE)


def strip_file_uri(raw_path: str) -> str:
    """Normalize and strip file:/// / file:// URI schemes and optional line anchors."""
    if "\x00" in raw_path:
        raise SandboxError("Null byte is not allowed in path")
    stripped = raw_path.strip()
    is_file_uri = stripped.lower().startswith("file://")
    if is_file_uri:
        stripped = stripped.split("#", 1)[0].split("?", 1)[0]
    cleaned = urllib.parse.unquote(stripped)
    if "\x00" in cleaned:
        raise SandboxError("Null byte is not allowed in path")
    if not is_file_uri:
        cleaned = _LINE_ANCHOR_RE.sub("", cleaned)
    if cleaned.lower().startswith("file:///"):
        rest = cleaned[8:]
        # Windows drive like file:///C:/foo -> C:/foo ; POSIX file:///home/user -> /home/user
        if len(rest) >= 2 and rest[1] == ":":
            result = rest
        else:
            result = "/" + rest
    elif cleaned.lower().startswith("file://localhost/"):
        rest = cleaned[17:]
        if len(rest) >= 2 and rest[1] == ":":
            result = rest
        else:
            result = "/" + rest
    elif cleaned.lower().startswith("file://"):
        rest = cleaned[7:]
        if len(rest) >= 2 and rest[1] == ":":
            result = rest
        else:
            result = rest
    elif len(cleaned) >= 3 and cleaned[0] == "/" and cleaned[2] == ":":
        result = cleaned[1:]
    else:
        result = cleaned
    if sys.platform == "win32":
        # Reject NTFS Alternate Data Streams (colon outside drive prefix)
        check_part = result[2:] if len(result) >= 2 and result[1] == ":" else result
        if ":" in check_part:
            raise SandboxError("Alternate data stream syntax is not allowed in path")
    return result


def _is_within_root(target: Path, root: Path) -> bool:
    norm_target = Path(os.path.normcase(str(target)))
    norm_root = Path(os.path.normcase(str(root)))
    try:
        return norm_target.is_relative_to(norm_root)
    except ValueError:
        return False


def read_text_file_from_path(
    target: Path,
    *,
    root_id: str,
    display_path: str,
    max_lines: int = 2000,
    max_bytes: int = 262144,
) -> FileContentResponse:
    """Read a validated text file with line/byte caps and binary detection."""
    if is_sensitive_path(target):
        raise SandboxError("Access to sensitive credentials or configuration is forbidden")
    if not target.exists() or not target.is_file():
        raise SandboxError("File does not exist", status_code=404)
    if is_binary_file(target):
        raise BinaryFileError("Binary file cannot be displayed as text; please download it instead")

    size = target.stat().st_size
    with open(target, "rb") as f:
        raw_head = f.read(max_bytes + 1)

    truncated_by_bytes = len(raw_head) > max_bytes
    raw_sample = raw_head[:max_bytes] if truncated_by_bytes else raw_head
    has_bom = raw_sample.startswith(b"\xef\xbb\xbf")
    lossy = False
    decode_bytes = raw_sample[3:] if has_bom else raw_sample

    try:
        decoded_text = decode_bytes.decode("utf-8", errors="strict")
    except UnicodeDecodeError:
        decoded_text = ""
        trimmed = False
        if truncated_by_bytes:
            for trim in range(1, 4):
                if len(decode_bytes) >= trim:
                    try:
                        decoded_text = decode_bytes[:-trim].decode("utf-8", errors="strict")
                        trimmed = True
                        break
                    except UnicodeDecodeError:
                        continue
        if not trimmed:
            lossy = True
            decoded_text = decode_bytes.decode("utf-8", errors="replace")

    newline_style = "crlf" if "\r\n" in decoded_text else "lf"
    all_lines = decoded_text.splitlines(keepends=True)
    truncated_by_lines = len(all_lines) > max_lines
    lines = all_lines[:max_lines] if truncated_by_lines else all_lines
    truncated = truncated_by_bytes or truncated_by_lines
    total_lines = len(lines)
    sha256_hex = "" if truncated else hashlib.sha256(raw_head).hexdigest()
    editable = not truncated and not lossy
    readonly_reason = "truncated" if truncated else ("lossy_encoding" if lossy else "")

    return FileContentResponse(
        root_id=root_id,
        path=display_path,
        name=target.name,
        content="".join(lines),
        total_lines=total_lines,
        truncated=truncated,
        size=size,
        mtime=target.stat().st_mtime,
        editable=editable,
        readonly_reason=readonly_reason,
        encoding="utf-8",
        newline=newline_style,
        bom=has_bom,
        sha256=sha256_hex,
    )


class RootRegistry:
    """Strict allowlist registry mapping root_id -> resolved directory Path."""

    def __init__(self, initial_roots: dict[str, str | Path] | None = None) -> None:
        self._roots: dict[str, tuple[str, Path, bool]] = {}
        self._client_paths: dict[str, str] = {}
        if initial_roots:
            for root_id, path in initial_roots.items():
                self.register_root(root_id, path, name=root_id, readonly=False)

    def register_root(
        self,
        root_id: str,
        path: str | Path,
        name: str | None = None,
        readonly: bool = False,
    ) -> Path:
        expanded = os.path.expanduser(str(path))
        abs_path = Path(os.path.abspath(expanded))
        resolved = abs_path.resolve()
        if is_sensitive_path(resolved) or is_sensitive_path(abs_path):
            raise SandboxError(f"Refusing to register sensitive root: {root_id}")
        self._roots[root_id] = (name or root_id, resolved, readonly)
        self._client_paths[root_id] = str(abs_path)
        return resolved

    def register_workspace(self, workspace_path: str | Path, *, readonly: bool = True) -> str | None:
        """Register an existing workspace path discovered from trusted local DB or user selection."""
        if not workspace_path:
            return None
        try:
            expanded = os.path.expanduser(str(workspace_path))
            abs_path = Path(os.path.abspath(expanded))
            resolved = abs_path.resolve()
            if not resolved.exists() or not resolved.is_dir():
                return None
            if is_sensitive_path(resolved) or is_sensitive_path(abs_path):
                return None
            norm = os.path.normcase(str(resolved))
            for rid, (existing_name, existing_path, existing_ro) in self._roots.items():
                if os.path.normcase(str(existing_path)) == norm:
                    if existing_ro and not readonly:
                        self._roots[rid] = (existing_name, existing_path, False)
                    return rid
            root_id = "ws_" + hashlib.sha1(norm.encode("utf-8")).hexdigest()[:12]
            display = abs_path.name or str(abs_path).rstrip("\\/") or resolved.name or str(resolved).rstrip("\\/")
            self._roots[root_id] = (display, resolved, readonly)
            self._client_paths[root_id] = str(abs_path)
            return root_id
        except Exception:
            return None

    def list_roots(self) -> list[FileRootItem]:
        return [
            FileRootItem(
                id=rid,
                name=name,
                path=self._client_paths.get(rid, str(path)),
                readonly=readonly,
            )
            for rid, (name, path, readonly) in self._roots.items()
        ]

    def get_root(self, root_id: str) -> tuple[str, Path, bool]:
        if root_id not in self._roots:
            raise SandboxError(f"Unknown root_id: {root_id}", status_code=404)
        return self._roots[root_id]

    def resolve_in_root(self, root_id: str, rel_path: str = "") -> Path:
        """Resolve rel_path strictly inside the specified root_id."""
        if root_id not in self._roots:
            raise SandboxError(f"Unknown root_id: {root_id}", status_code=403)
        _, root_path, _ = self._roots[root_id]

        cleaned = strip_file_uri(rel_path) if rel_path else ""
        if cleaned:
            # Disallow absolute paths or Windows drive prefixes inside rel_path
            if cleaned.startswith(("/", "\\")) or (len(cleaned) >= 2 and cleaned[1] == ":"):
                raise SandboxError("Absolute path is not allowed when root_id is specified")
            cleaned_rel = cleaned.replace("\\", "/")
            candidate = (root_path / Path(*[p for p in cleaned_rel.split("/") if p and p != "."])).resolve()
            # Also handle explicit '..' components if someone passed just '..'
            if ".." in cleaned_rel.split("/"):
                candidate = (root_path / cleaned_rel).resolve()
        else:
            candidate = root_path.resolve()

        if not _is_within_root(candidate, root_path):
            raise SandboxError("Path escapes allowed root directory")
        if is_sensitive_path(candidate):
            raise SandboxError("Access to sensitive credentials or configuration is forbidden")
        return candidate

    def resolve_media_path(self, raw_path: str, root_id: str | None = None) -> tuple[str, Path]:
        """Resolve a media path via (root_id, rel_path) or by matching an absolute/file:// path against registered roots."""
        if root_id:
            return root_id, self.resolve_in_root(root_id, raw_path)

        cleaned = strip_file_uri(raw_path)
        if not cleaned:
            raise SandboxError("Empty media path")

        candidate_input = Path(os.path.expanduser(cleaned))
        if not candidate_input.is_absolute():
            raise SandboxError("Relative media path requires root_id")

        candidate = candidate_input.resolve()
        # Match deepest registered root first
        sorted_roots = sorted(self._roots.items(), key=lambda kv: len(str(kv[1][1])), reverse=True)
        for rid, (_, root_path, _) in sorted_roots:
            if _is_within_root(candidate, root_path):
                if is_sensitive_path(candidate):
                    raise SandboxError("Access to sensitive credentials or configuration is forbidden")
                return rid, candidate

        raise SandboxError("Path is outside allowed roots")

    def list_directory(self, root_id: str, sub_path: str = "", limit: int = 200) -> FileTreeResponse:
        root_name, root_path, _ = self.get_root(root_id)
        target_dir = self.resolve_in_root(root_id, sub_path)
        if not target_dir.exists() or not target_dir.is_dir():
            return FileTreeResponse(
                root_id=root_id,
                root_name=root_name,
                current_path=sub_path.replace("\\", "/").strip("/"),
                items=[],
            )

        rel_base = os.path.relpath(target_dir, root_path)
        norm_rel_base = "" if rel_base == "." else rel_base.replace("\\", "/")

        items: list[FileEntry] = []
        with os.scandir(target_dir) as it:
            for entry in it:
                if entry.name.startswith(".") and entry.name not in _HIDDEN_LIST_IGNORE:
                    continue
                if entry.name in _SKIP_DIR_NAMES:
                    continue
                entry_path = Path(entry.path).resolve()
                if not _is_within_root(entry_path, root_path) or is_sensitive_path(entry_path):
                    continue
                try:
                    is_dir = entry.is_dir(follow_symlinks=False)
                    rel_item = f"{norm_rel_base}/{entry.name}" if norm_rel_base else entry.name
                    size = 0 if is_dir else entry.stat(follow_symlinks=False).st_size
                    items.append(FileEntry(name=entry.name, is_dir=is_dir, path=rel_item, size=size))
                except OSError:
                    continue

        items.sort(key=lambda x: (not x.is_dir, x.name.lower()))
        return FileTreeResponse(
            root_id=root_id,
            root_name=root_name,
            current_path=norm_rel_base,
            items=items[:limit],
        )

    def read_text_file(
        self,
        root_id: str,
        rel_path: str,
        max_lines: int = 2000,
        max_bytes: int = 262144,
    ) -> FileContentResponse:
        target = self.resolve_in_root(root_id, rel_path)
        _, root_path, _ = self.get_root(root_id)
        norm_rel = os.path.relpath(target, root_path).replace("\\", "/")
        return read_text_file_from_path(
            target,
            root_id=root_id,
            display_path=norm_rel,
            max_lines=max_lines,
            max_bytes=max_bytes,
        )

    def write_text_file(
        self,
        root_id: str,
        rel_path: str,
        content: str,
        expected_mtime: float | None = None,
        max_bytes: int = 1048576,
        expected_sha256: str | None = None,
        newline: str | None = None,
        bom: bool | None = None,
    ) -> WriteFileContentResponse:
        """Atomically overwrite an existing UTF-8 text file inside root_id after sandbox and version checks."""
        _, root_path, is_readonly = self.get_root(root_id)
        if is_readonly:
            raise SandboxError("Root directory is read-only", status_code=403)
        target = self.resolve_in_root(root_id, rel_path)
        norm_rel = os.path.relpath(target, root_path).replace("\\", "/")

        if root_id == "brain":
            rel_parts = set(Path(norm_rel).parts)
            if ".system_generated" in rel_parts or ".user_uploaded" in rel_parts:
                raise SandboxError("System transcript files are read-only", status_code=403)

        name_lower = target.name.lower()
        if "\x00" in content or target.suffix.lower() in BINARY_EXTENSIONS or name_lower.endswith(".tar.gz"):
            raise BinaryFileError("Binary file cannot be edited as text")

        if not target.exists() or not target.is_file():
            raise SandboxError("File does not exist", status_code=404)

        with _write_lock_for(target):
            stat_before = target.stat()
            existing_bytes: bytes | None = None
            if stat_before.st_size <= max_bytes * 2:
                existing_bytes = target.read_bytes()
                current_sha256 = hashlib.sha256(existing_bytes).hexdigest()
                if expected_sha256:
                    if current_sha256 != expected_sha256:
                        raise SandboxError("File has been modified on disk; reload before saving", status_code=409)
                elif expected_mtime is not None and abs(stat_before.st_mtime - expected_mtime) > 1e-4:
                    raise SandboxError("File has been modified on disk; reload before saving", status_code=409)
                try:
                    existing_text = existing_bytes.decode("utf-8", errors="strict")
                except UnicodeDecodeError as exc:
                    raise SandboxError("Non-UTF-8 file cannot be safely overwritten as UTF-8", status_code=409) from exc
            else:
                existing_text = None
                if expected_sha256 is not None:
                    raise SandboxError("File has been modified on disk; reload before saving", status_code=409)
                if expected_mtime is not None and abs(stat_before.st_mtime - expected_mtime) > 1e-4:
                    raise SandboxError("File has been modified on disk; reload before saving", status_code=409)

            has_crlf = existing_bytes is not None and b"\r\n" in existing_bytes
            has_bare_lf = existing_bytes is not None and b"\n" in existing_bytes.replace(b"\r\n", b"")
            is_mixed_newlines = has_crlf and has_bare_lf

            if (
                existing_bytes is not None
                and existing_text is not None
                and newline not in ("lf", "crlf")
                and bom is None
            ):
                existing_body = existing_text[1:] if existing_text.startswith("\ufeff") else existing_text
                if content.replace("\r\n", "\n") == existing_body.replace("\r\n", "\n"):
                    encoded = existing_bytes
                    normalized_content = existing_body
                elif is_mixed_newlines:
                    raise SandboxError(
                        "File uses mixed LF/CRLF line endings; specify newline='lf' or 'crlf' before saving",
                        status_code=409,
                    )
                else:
                    use_bom = existing_bytes.startswith(b"\xef\xbb\xbf")
                    normalized_content = content.replace("\r\n", "\n")
                    if has_crlf:
                        normalized_content = normalized_content.replace("\n", "\r\n")
                    encoded = normalized_content.encode("utf-8")
                    if use_bom:
                        encoded = b"\xef\xbb\xbf" + encoded
            else:
                use_bom = bom if bom is not None else (existing_bytes.startswith(b"\xef\xbb\xbf") if existing_bytes is not None else False)
                use_crlf = (
                    (newline == "crlf")
                    if newline in ("lf", "crlf")
                    else has_crlf
                )
                normalized_content = content.replace("\r\n", "\n")
                if use_crlf:
                    normalized_content = normalized_content.replace("\n", "\r\n")
                encoded = normalized_content.encode("utf-8")
                if use_bom:
                    encoded = b"\xef\xbb\xbf" + encoded

            if len(encoded) > max_bytes:
                raise SandboxError(f"File content exceeds max allowed size ({max_bytes} bytes)", status_code=413)

            tmp_path: str | None = None
            try:
                fd, tmp_path = tempfile.mkstemp(prefix=".agy_edit_", dir=str(target.parent))
                with os.fdopen(fd, "wb") as handle:
                    handle.write(encoded)
                    handle.flush()
                    try:
                        os.fsync(handle.fileno())
                    except OSError:
                        pass
                try:
                    os.chmod(tmp_path, stat_mod.S_IMODE(stat_before.st_mode))
                except OSError:
                    pass
                os.replace(tmp_path, target)
                tmp_path = None
            finally:
                if tmp_path and os.path.exists(tmp_path):
                    try:
                        os.unlink(tmp_path)
                    except OSError:
                        pass

            stat_after = target.stat()
        total_lines = sum(1 for _ in io.StringIO(normalized_content))
        new_sha256 = hashlib.sha256(encoded).hexdigest()
        return WriteFileContentResponse(
            ok=True,
            root_id=root_id,
            path=norm_rel,
            name=target.name,
            size=len(encoded),
            total_lines=total_lines,
            mtime=stat_after.st_mtime,
            sha256=new_sha256,
        )
