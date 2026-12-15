"""Ops hardening: email delivery, Redis-backed limiter, /metrics, prod config warnings."""
import smtplib
import types

import pytest

from app import emailer as emailer_module
from app.config import Settings
from app.rate_limit import RedisRateLimiter


class _FakeSMTP:
    instances = []

    def __init__(self, host, port, timeout=None):
        self.host = host
        self.port = port
        self.sent = []
        self.logged_in = None
        _FakeSMTP.instances.append(self)

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def starttls(self, context=None):
        self.tls = True

    def login(self, user, password):
        self.logged_in = (user, password)

    def send_message(self, msg):
        self.sent.append(msg)


def _smtp_settings():
    return types.SimpleNamespace(
        smtp_host="smtp.example.com", smtp_port=587, smtp_user="u@example.com",
        smtp_password="secret", smtp_from="no-reply@wasl.dz", smtp_tls=True,
    )


def test_smtp_provider_sends_without_raising(monkeypatch):
    _FakeSMTP.instances.clear()
    monkeypatch.setattr(smtplib, "SMTP", _FakeSMTP)
    provider = emailer_module.SmtpEmailProvider(_smtp_settings())
    ok = provider.send("buyer@example.com", "Reset your WASL password", "code: abc123")
    assert ok is True
    assert len(_FakeSMTP.instances) == 1
    msg = _FakeSMTP.instances[0].sent[0]
    assert msg["To"] == "buyer@example.com"
    assert "abc123" in msg.get_payload()


def test_smtp_failure_returns_false_not_raise(monkeypatch):
    def boom(*a, **k):
        raise OSError("network down")
    monkeypatch.setattr(smtplib, "SMTP", boom)
    provider = emailer_module.SmtpEmailProvider(_smtp_settings())
    assert provider.send("buyer@example.com", "s", "b") is False


def test_console_provider_never_delivers_or_raises():
    provider = emailer_module.ConsoleEmailProvider()
    assert provider.send("buyer@example.com", "Reset your WASL password", "secret-token-body") is False


def test_password_reset_delivers_via_provider(client, monkeypatch):
    from conftest import register_user
    sent = []

    class Capture:
        def send(self, to, subject, body):
            sent.append((to, subject, body))
            return True

    monkeypatch.setattr(emailer_module, "get_email_provider", lambda: Capture())
    user = register_user(client, "resetmail")
    r = client.post("/api/v1/auth/password-reset/request", json={"email": user["email"]})
    assert r.status_code == 200
    assert sent and sent[0][0] == user["email"]
    # token from the dev flag must also be inside the delivered body
    assert r.json().get("reset_token") in sent[0][2]


class _FakeRedis:
    def __init__(self):
        self.data = {}

    def incr(self, key):
        self.data[key] = self.data.get(key, 0) + 1
        return self.data[key]

    def expire(self, key, ttl):
        return True


def test_redis_limiter_counts_and_denies():
    limiter = RedisRateLimiter(_FakeRedis(), global_limit=2, auth_limit=2)
    assert limiter.check("ip:1.2.3.4", 2)[0] is True
    assert limiter.check("ip:1.2.3.4", 2)[0] is True
    allowed, retry = limiter.check("ip:1.2.3.4", 2)
    assert allowed is False and retry >= 1
    # different key unaffected
    assert limiter.check("ip:9.9.9.9", 2)[0] is True


def test_redis_limiter_falls_back_when_down():
    class Boom:
        def incr(self, k):
            raise ConnectionError("down")
        def expire(self, k, t):
            return True

    limiter = RedisRateLimiter(Boom(), global_limit=5, auth_limit=5)
    assert limiter.check("ip:x", 5)[0] is True  # in-process fallback allows


def test_metrics_endpoint_and_token(client, monkeypatch):
    import app.main as main_module
    client.get("/health")
    r = client.get("/metrics")
    assert r.status_code == 200
    assert "wasl_http_requests_total" in r.text
    assert "wasl_uptime_seconds" in r.text
    monkeypatch.setattr(main_module.settings, "metrics_token", "s3cret")
    assert client.get("/metrics").status_code == 401
    assert client.get("/metrics", headers={"X-Metrics-Token": "s3cret"}).status_code == 200


def test_production_config_warns_on_missing_ops_settings():
    with pytest.warns(UserWarning):
        Settings(
            _env_file=None,
            app_env="production",
            jwt_secret="x" * 48,
            cors_origins="http://localhost:3000",
            smtp_host="",
            stripe_secret_key="",
            metrics_token="",
        )
