"""Token-bucket rate limiting with optional shared Redis counters.

In-process buckets are keyed per IP (global limit), per IP on /api/v1/auth/*
and per account on login/register/password-reset, with the stricter auth
limit. Memory is bounded: idle full buckets are pruned and the bucket map is
capped. When REDIS_URL is set, build_limiter() returns RedisRateLimiter
(shared fixed-window counters across workers) with this in-process limiter as
fallback on Redis errors.
"""
import json
import logging
import math
import time

logger = logging.getLogger("wasl")


class TokenBucket:
    __slots__ = ("tokens", "updated")

    def __init__(self, capacity: float, now: float):
        self.tokens = float(capacity)
        self.updated = now


class RateLimiter:
    def __init__(self, global_limit: int = 120, auth_limit: int = 20, max_buckets: int = 10000):
        self.global_limit = max(1, int(global_limit))
        self.auth_limit = max(1, int(auth_limit))
        self.max_buckets = max_buckets
        self.buckets = {}  # key -> (TokenBucket, capacity)
        self._calls = 0

    def check(self, key: str, limit: int, now: float = None):
        """Consume one token. Returns (allowed, retry_after_seconds)."""
        now = time.monotonic() if now is None else now
        capacity = float(limit)
        entry = self.buckets.get(key)
        if entry is None:
            entry = (TokenBucket(capacity, now), capacity)
            self.buckets[key] = entry
        bucket, _ = entry
        refill = (now - bucket.updated) * (capacity / 60.0)
        if refill > 0:
            bucket.tokens = min(capacity, bucket.tokens + refill)
            bucket.updated = now
        if bucket.tokens >= 1.0:
            bucket.tokens -= 1.0
            self._maybe_cleanup(now)
            return True, 0
        deficit = 1.0 - bucket.tokens
        retry_after = max(1, math.ceil(deficit / (capacity / 60.0)))
        self._maybe_cleanup(now)
        return False, retry_after

    def cleanup(self, now: float = None, idle_seconds: float = 120):
        """Drop idle, fully-refilled buckets; hard-cap map size (bounded memory)."""
        now = time.monotonic() if now is None else now
        for key in list(self.buckets.keys()):
            bucket, capacity = self.buckets[key]
            refilled = min(capacity, bucket.tokens + (now - bucket.updated) * (capacity / 60.0))
            if refilled >= capacity and (now - bucket.updated) > idle_seconds:
                del self.buckets[key]
        if len(self.buckets) > self.max_buckets:
            # evict oldest-updated buckets until back under the cap
            ordered = sorted(self.buckets.items(), key=lambda kv: kv[1][0].updated)
            for key, _ in ordered[: len(self.buckets) - self.max_buckets]:
                del self.buckets[key]

    def _maybe_cleanup(self, now):
        self._calls += 1
        if self._calls % 500 == 0 or len(self.buckets) > self.max_buckets:
            self.cleanup(now)


class RedisRateLimiter:
    """Shared fixed-window limiter backed by Redis (multi-instance deploys).

    Counter key includes the current minute window; batches reset each minute
    (max burst 2x at window edges — same practical profile as the in-process
    token bucket). Falls back to the in-process limiter if Redis errors.
    """

    def __init__(self, client, global_limit: int = 120, auth_limit: int = 20):
        self.client = client
        self.global_limit = max(1, int(global_limit))
        self.auth_limit = max(1, int(auth_limit))
        self.fallback = RateLimiter(global_limit=global_limit, auth_limit=auth_limit)

    def check(self, key: str, limit: int, now: float = None):
        try:
            ts = int(time.time())
            rkey = f"wasl:rl:{key}:{ts // 60}"
            count = int(self.client.incr(rkey))
            if count == 1:
                self.client.expire(rkey, 70)
            if count <= int(limit):
                return True, 0
            return False, max(1, 60 - (ts % 60))
        except Exception:
            logger.warning("redis rate limiter unavailable, falling back to in-process", extra={"context": {}})
            return self.fallback.check(key, limit, now=now)


def build_limiter(settings):
    """Pick Redis-backed limiter when REDIS_URL is set (and reachable), else in-process."""
    redis_url = getattr(settings, "redis_url", "") or ""
    if redis_url:
        try:
            import redis as _redis
            client = _redis.Redis.from_url(redis_url, socket_connect_timeout=2, decode_responses=True)
            client.ping()
            logger.info("rate limiter: redis backend", extra={"context": {}})
            return RedisRateLimiter(client, settings.rate_limit_per_minute, settings.auth_rate_limit_per_minute)
        except Exception as exc:
            logger.warning("redis rate limiter unavailable at startup, using in-process", extra={"context": {"error": str(exc)}})
    return RateLimiter(global_limit=settings.rate_limit_per_minute, auth_limit=settings.auth_rate_limit_per_minute)


def _client_ip(scope, headers: dict, trusted_proxy_count: int = 0) -> str:
    # Only trust X-Forwarded-For behind a known number of proxies (take the hop
    # from the right); otherwise any client could spoof its IP by header.
    if trusted_proxy_count and trusted_proxy_count > 0:
        fwd = headers.get("x-forwarded-for")
        if fwd:
            hops = [h.strip() for h in fwd.split(",") if h.strip()]
            if hops:
                idx = max(0, len(hops) - int(trusted_proxy_count))
                return hops[idx]
    client = scope.get("client")
    return client[0] if client else "unknown"


async def _read_login_email(receive):
    """Drain a (small) login request body, return (messages, email|None)."""
    messages = []
    total = 0
    while True:
        msg = await receive()
        messages.append(msg)
        body = msg.get("body") or b""
        total += len(body)
        if total > 65536 or not msg.get("more_body"):
            break
    email = None
    try:
        data = b"".join(m.get("body") or b"" for m in messages)
        parsed = json.loads(data.decode("utf-8")) if data else {}
        if isinstance(parsed, dict) and parsed.get("email"):
            email = str(parsed["email"]).strip().lower()
    except Exception:
        email = None
    return messages, email


class RateLimitMiddleware:
    """Pure ASGI middleware: global per-IP + stricter auth per-IP/per-account."""

    def __init__(self, app, global_limit: int = 120, auth_limit: int = 20, limiter: RateLimiter = None, trusted_proxy_count: int = 0):
        self.app = app
        self.limiter = limiter or RateLimiter(global_limit=global_limit, auth_limit=auth_limit)
        self.trusted_proxy_count = int(trusted_proxy_count or 0)

    async def __call__(self, scope, receive, send):
        if scope.get("type") != "http":
            await self.app(scope, receive, send)
            return
        method = scope.get("method", "GET")
        path = scope.get("path", "")
        headers = {k.decode("latin-1").lower(): v.decode("latin-1") for k, v in scope.get("headers", [])}
        ip = _client_ip(scope, headers, self.trusted_proxy_count)

        wrapped_receive = receive
        login_email = None
        if method == "POST" and path in ("/api/v1/auth/login", "/api/v1/auth/register", "/api/v1/auth/password-reset/request"):
            messages, login_email = await _read_login_email(receive)
            remaining = list(messages)

            async def receive2():
                if remaining:
                    return remaining.pop(0)
                return await receive()

            wrapped_receive = receive2

        checks = [(f"ip:{ip}", self.limiter.global_limit)]
        if path.startswith("/api/v1/auth/"):
            checks.append((f"auth-ip:{ip}", self.limiter.auth_limit))
            if method == "POST" and login_email:
                if path == "/api/v1/auth/login":
                    checks.append((f"login-acct:{login_email}", self.limiter.auth_limit))
                elif path == "/api/v1/auth/register":
                    checks.append((f"register-acct:{login_email}", self.limiter.auth_limit))
                elif path == "/api/v1/auth/password-reset/request":
                    checks.append((f"reset-acct:{login_email}", self.limiter.auth_limit))

        for key, limit in checks:
            allowed, retry_after = self.limiter.check(key, limit)
            if not allowed:
                body = json.dumps({"error": {"code": "rate_limited", "message": "Too many requests — please retry later", "details": {"retry_after_seconds": retry_after}}}).encode()
                await send({
                    "type": "http.response.start",
                    "status": 429,
                    "headers": [
                        (b"content-type", b"application/json"),
                        (b"content-length", str(len(body)).encode()),
                        (b"retry-after", str(retry_after).encode()),
                    ],
                })
                await send({"type": "http.response.body", "body": body})
                return

        await self.app(scope, wrapped_receive, send)


class BodySizeLimitMiddleware:
    """Reject Content-Length > limit with 413 before the body is read downstream.
    (The Stripe webhook route additionally caps its own payload at 256KB.)"""

    def __init__(self, app, max_bytes: int = 1024 * 1024, upload_max_bytes: int = None, upload_prefix: str = "/api/v1/uploads/"):
        self.app = app
        self.max_bytes = int(max_bytes)
        self.upload_max_bytes = int(upload_max_bytes) if upload_max_bytes else None
        self.upload_prefix = upload_prefix

    async def __call__(self, scope, receive, send):
        if scope.get("type") == "http":
            headers = {k.decode("latin-1").lower(): v.decode("latin-1") for k, v in scope.get("headers", [])}
            clen = headers.get("content-length")
            limit = self.max_bytes
            if self.upload_max_bytes and str(scope.get("path", "")).startswith(self.upload_prefix):
                limit = self.upload_max_bytes
            if clen is not None:
                try:
                    if int(clen) > limit:
                        body = json.dumps({"error": {"code": "payload_too_large", "message": f"Request body exceeds {limit} bytes"}}).encode()
                        await send({"type": "http.response.start", "status": 413, "headers": [(b"content-type", b"application/json"), (b"content-length", str(len(body)).encode())]})
                        await send({"type": "http.response.body", "body": body})
                        return
                except (TypeError, ValueError):
                    pass
        await self.app(scope, receive, send)
