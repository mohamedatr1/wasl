"""Short-TTL in-process cache for GET /api/v1/home.

Thread-safe dict + timestamp with a global version counter: mutation hooks
(admin banner/collection/product moderation, seller product create/patch)
call invalidate_home_cache() to bump the version, which instantly orphans
every cached entry. Payloads are deep-copied in/out so callers can't mutate
the cached object.
"""
import copy
import threading
import time

_lock = threading.Lock()
_store = {}  # key -> (expires_at_monotonic, payload)
_version = 0


def _now() -> float:
    return time.monotonic()


def get_home_cache(key: str):
    with _lock:
        entry = _store.get(key)
        if entry is None:
            return None
        expires_at, payload = entry
        if _now() >= expires_at:
            del _store[key]
            return None
        return copy.deepcopy(payload)


def set_home_cache(key: str, payload, ttl_seconds: int):
    if not ttl_seconds or ttl_seconds <= 0:
        return
    with _lock:
        _store[key] = (_now() + ttl_seconds, copy.deepcopy(payload))


def invalidate_home_cache():
    global _version
    with _lock:
        _version += 1
        _store.clear()


def home_cache_version() -> int:
    with _lock:
        return _version


def home_cache_key(base_url: str, query_params) -> str:
    qs = "&".join(f"{k}={v}" for k, v in sorted(query_params.items()))
    return f"{base_url}|{qs}|v{_version}"
