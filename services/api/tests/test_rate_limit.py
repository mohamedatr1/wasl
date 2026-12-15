from fastapi import FastAPI
from fastapi.testclient import TestClient as TC

from app.config import get_settings
from app.rate_limit import RateLimitMiddleware, RateLimiter


def _mini_client(global_limit=120, auth_limit=20):
    app2 = FastAPI()

    @app2.get("/ping")
    def ping():
        return {"ok": True}

    @app2.post("/api/v1/auth/login")
    def login(body: dict = None):
        return {"ok": True}

    @app2.post("/api/v1/auth/register")
    def register(body: dict = None):
        return {"ok": True}

    app2.add_middleware(RateLimitMiddleware, global_limit=global_limit, auth_limit=auth_limit)
    return TC(app2, raise_server_exceptions=False)


def test_global_limit_429_envelope_and_retry_after():
    c = _mini_client(global_limit=3, auth_limit=20)
    for _ in range(3):
        assert c.get("/ping").status_code == 200
    r = c.get("/ping")
    assert r.status_code == 429
    assert r.json()["error"]["code"] == "rate_limited"
    assert int(r.headers["retry-after"]) >= 1


def test_auth_stricter_limit_per_ip_and_per_account():
    c = _mini_client(global_limit=120, auth_limit=2)
    for _ in range(2):
        assert c.post("/api/v1/auth/login", json={"email": "a@vorio.test", "password": "x"}).status_code == 200
    r = c.post("/api/v1/auth/login", json={"email": "a@vorio.test", "password": "x"})
    assert r.status_code == 429 and r.json()["error"]["code"] == "rate_limited"
    # auth-path limit is stricter than global: 3rd auth call blocked while global budget remains
    r = c.post("/api/v1/auth/register", json={})
    assert r.status_code == 429


def test_token_bucket_refill_and_cleanup_bounds_memory():
    lim = RateLimiter(global_limit=2, auth_limit=2)
    now = 1000.0
    assert lim.check("k1", 2, now=now)[0] is True
    assert lim.check("k1", 2, now=now)[0] is True
    ok, retry = lim.check("k1", 2, now=now)
    assert ok is False and retry >= 1
    # after 61s the bucket has refilled fully (2/min)
    assert lim.check("k1", 2, now=now + 61)[0] is True
    # per-account keys are independent
    assert lim.check("login-acct:a@x", 2, now=now)[0] is True
    assert lim.check("login-acct:b@x", 2, now=now)[0] is True
    # cleanup prunes idle full buckets
    for i in range(50):
        lim.check(f"bulk-{i}", 5, now=now)
    lim.cleanup(now=now + 10000)
    assert len(lim.buckets) < 50


def test_main_suite_runs_with_rate_limit_disabled_via_env():
    assert get_settings().rate_limit_enabled is False
