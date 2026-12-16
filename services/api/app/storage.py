"""Pluggable media storage abstraction.

LocalStorage writes files under UPLOAD_DIR and serves them from /uploads.
To move to object storage later, implement StorageBackend (e.g. S3Storage)
and return it from get_storage() based on settings.storage_backend — callers
only ever deal with the site-relative public URL returned by save_image().
"""
from __future__ import annotations

import re
import uuid
from abc import ABC, abstractmethod
from pathlib import Path

from app.config import get_settings

_ALLOWED_SUBDIR = re.compile(r"^[a-z0-9_-]{1,32}$")

IMAGE_SIGNATURES = (
    # (content_type, extension, matcher)
    ("image/jpeg", ".jpg", lambda b: b[:3] == b"\xff\xd8\xff"),
    ("image/png", ".png", lambda b: b[:8] == b"\x89PNG\r\n\x1a\n"),
    ("image/webp", ".webp", lambda b: len(b) >= 12 and b[:4] == b"RIFF" and b[8:12] == b"WEBP"),
    ("image/gif", ".gif", lambda b: b[:6] in (b"GIF87a", b"GIF89a")),
)


def sniff_image(data: bytes) -> str | None:
    """Return the safe extension for a supported image payload, else None."""
    for _ct, ext, matcher in IMAGE_SIGNATURES:
        try:
            if matcher(data):
                return ext
        except Exception:
            continue
    return None


def content_type_for_ext(ext: str) -> str:
    for ct, e, _m in IMAGE_SIGNATURES:
        if e == ext:
            return ct
    return "application/octet-stream"


class StorageBackend(ABC):
    """Minimal interface every storage backend implements."""

    @abstractmethod
    def save_image(self, data: bytes, ext: str, kind: str = "product") -> str:
        """Persist bytes and return the site-relative public URL (e.g. /uploads/product/x.png)."""

    @abstractmethod
    def delete(self, public_url: str) -> bool:
        """Delete a previously stored object by its public URL. Best-effort."""

    @abstractmethod
    def local_path(self, public_url: str) -> Path | None:
        """Return the on-disk path when the backend is local (used for static mount)."""


class LocalStorage(StorageBackend):
    def __init__(self, root: Path, url_prefix: str = "/uploads"):
        self.root = Path(root).resolve()
        self.url_prefix = url_prefix.rstrip("/")

    def _safe_subdir(self, kind: str) -> str:
        if not kind or not _ALLOWED_SUBDIR.match(kind):
            return "misc"
        return kind

    def save_image(self, data: bytes, ext: str, kind: str = "product") -> str:
        subdir = self._safe_subdir(kind)
        target_dir = self.root / subdir
        target_dir.mkdir(parents=True, exist_ok=True)
        name = f"{uuid.uuid4().hex}{ext}"
        # Write atomically so partially-written files are never served.
        tmp = target_dir / f".{name}.tmp"
        tmp.write_bytes(data)
        tmp.replace(target_dir / name)
        return f"{self.url_prefix}/{subdir}/{name}"

    def _resolve_public(self, public_url: str) -> Path | None:
        if not public_url or not public_url.startswith(self.url_prefix + "/"):
            return None
        rel = public_url[len(self.url_prefix) + 1 :]
        candidate = (self.root / rel).resolve()
        try:
            candidate.relative_to(self.root)
        except Exception:
            return None
        return candidate

    def delete(self, public_url: str) -> bool:
        path = self._resolve_public(public_url)
        if path is None or not path.is_file():
            return False
        try:
            path.unlink()
            return True
        except OSError:
            return False

    def local_path(self, public_url: str) -> Path | None:
        return self._resolve_public(public_url)


def get_upload_dir() -> Path:
    env_dir = get_settings().upload_dir
    if env_dir:
        return Path(env_dir).expanduser().resolve()
    # default: services/api/uploads (services/api/app/storage.py -> parents[1] = services/api)
    return Path(__file__).resolve().parents[1] / "uploads"


_storage: StorageBackend | None = None
_storage_key: tuple[str, str] | None = None


def get_storage() -> StorageBackend:
    """Return the configured storage backend (cached per (backend, root))."""
    global _storage, _storage_key
    settings = get_settings()
    backend = (getattr(settings, "storage_backend", "local") or "local").lower()
    if backend != "local":
        raise RuntimeError(
            f"STORAGE_BACKEND={backend!r} is not configured; only 'local' is implemented. "
            "Add an S3Storage backend in app/storage.py and return it here."
        )
    root = str(get_upload_dir())
    key = (backend, root)
    if _storage is None or _storage_key != key:
        _storage = LocalStorage(Path(root))
        _storage_key = key
    return _storage


def reset_storage_cache() -> None:
    """Test helper: forces get_storage() to re-read settings on next call."""
    global _storage, _storage_key
    _storage = None
    _storage_key = None
