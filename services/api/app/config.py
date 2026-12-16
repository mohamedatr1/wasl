import os
import secrets as _secrets
import warnings as _warnings
from functools import lru_cache
from pathlib import Path

from pydantic import model_validator
from pydantic_settings import BaseSettings

DEFAULT_JWT_SECRET = "wasl-dev-only-change-in-production-please-rotate"
VALID_APP_ENVS = {"development", "test", "staging", "production"}
_API_DIR = Path(__file__).resolve().parents[1]
_ENV_PATH = _API_DIR / ".env"


def _load_env_file(path: Path = _ENV_PATH):
    """Load KEY=VALUE lines from services/api/.env into os.environ (setdefault)."""
    try:
        if not path.is_file():
            return
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            key = key.strip()
            value = value.strip().strip('"').strip("'")
            if key:
                os.environ.setdefault(key, value)
    except Exception:
        pass


def _ensure_local_jwt_secret():
    """In non-production local runs, persist a generated JWT_SECRET to .env if none is set,
    so the server never silently uses the public default. Production fails closed instead."""
    current = os.environ.get("JWT_SECRET", "")
    if current and current != DEFAULT_JWT_SECRET:
        return
    if os.environ.get("APP_ENV", "development") == "production":
        return  # Settings validator will raise — fail closed, never auto-generate in prod
    generated = _secrets.token_urlsafe(48)
    os.environ["JWT_SECRET"] = generated
    try:
        env_text = _ENV_PATH.read_text(encoding="utf-8") if _ENV_PATH.is_file() else ""
        lines = [l for l in env_text.splitlines() if not l.strip().startswith("JWT_SECRET=")]
        lines.append(f"JWT_SECRET={generated}")
        _ENV_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")
    except Exception:
        pass  # env var still applies to this process


_load_env_file()
_ensure_local_jwt_secret()


class Settings(BaseSettings):
    app_env: str = "development"
    database_url: str = "postgresql+psycopg://vorio@127.0.0.1:5433/vorio"
    jwt_secret: str = DEFAULT_JWT_SECRET
    jwt_algorithm: str = "HS256"
    access_ttl_seconds: int = 900
    refresh_ttl_seconds: int = 2592000
    password_reset_ttl_seconds: int = 3600
    default_delivery_fee_minor: int = 50000
    currency: str = "DZD"
    cors_origins: str = "http://localhost:3000,http://127.0.0.1:3000,http://localhost:5173,http://127.0.0.1:5173,http://localhost:3100,http://127.0.0.1:3100,http://localhost:3200,http://127.0.0.1:3200"
    home_cache_ttl_seconds: int = 60
    # Sandbox payments: env kill-switch AND app_env != production AND platform setting (see services.sandbox_allowed).
    sandbox_payments_enabled_env: bool = True
    # Expose password-reset tokens in API responses (local dev/tests ONLY; default off).
    dev_expose_reset_token: bool = False
    trusted_proxy_count: int = 0
    stripe_live_mode: bool = False
    # Rate limiting: token buckets per IP (global + stricter /auth/*) and per auth account.
    # Uses shared Redis fixed-window counters when REDIS_URL is set, in-process otherwise.
    rate_limit_enabled: bool = True
    rate_limit_per_minute: int = 120
    auth_rate_limit_per_minute: int = 20
    # Stripe (card payments). Empty secret = card method returns 503, never fake success.
    stripe_secret_key: str = ""
    stripe_webhook_secret: str = ""
    stripe_success_url: str = ""
    stripe_cancel_url: str = ""
    # FCM push (HTTP v1 with a static access token; see app/push.py).
    fcm_access_token: str = ""
    fcm_project_id: str = ""
    fcm_service_account_path: str = ""
    # Transactional email (password reset). Empty SMTP_HOST = console provider (dev only).
    smtp_host: str = ""
    smtp_port: int = 587
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_from: str = "no-reply@wasl.dz"
    smtp_tls: bool = True
    # Shared rate limiting across instances (optional; empty = in-process).
    redis_url: str = ""
    # Protect GET /metrics with this token (X-Metrics-Token header) in production.
    metrics_token: str = ""
    sentry_dsn: str = ""
    # Sentry performance tracing sample rate (0 = errors only, 0.1 = 10% of requests).
    sentry_traces_sample_rate: float = 0.0
    # Media storage: "local" writes to UPLOAD_DIR and serves it at /uploads.
    # Object storage (e.g. "s3") plugs in via app/storage.py StorageBackend.
    storage_backend: str = "local"
    upload_dir: str = ""
    upload_max_bytes: int = 5 * 1024 * 1024
    # Directory served at /assets (seed demo images). Env override: DEMO_ASSETS_DIR.
    demo_assets_dir: str = ""
    # When set, relative media URLs are absolutized against this origin
    # (e.g. https://api.wasl.dz) instead of the request's own base_url.
    public_base_url: str = ""

    class Config:
        env_file = ".env"
        extra = "ignore"

    @model_validator(mode="after")
    def _fail_closed(self):
        if self.app_env not in VALID_APP_ENVS:
            raise ValueError(f"APP_ENV must be one of {sorted(VALID_APP_ENVS)}, got {self.app_env!r}")
        if self.app_env == "production":
            secret = self.jwt_secret or ""
            if not secret or secret == DEFAULT_JWT_SECRET or len(secret) < 32:
                raise ValueError("JWT_SECRET must be set to a strong (>=32 chars) non-default value when APP_ENV=production")
            if "localhost" in self.cors_origins or "127.0.0.1" in self.cors_origins:
                _warnings.warn("CORS_ORIGINS contains localhost origins in production", UserWarning)
            if not self.smtp_host:
                _warnings.warn("SMTP_HOST not set: password-reset emails will not be delivered", UserWarning)
            if not self.stripe_secret_key:
                _warnings.warn("STRIPE_SECRET_KEY not set: card payments disabled (COD only)", UserWarning)
            if not self.metrics_token:
                _warnings.warn("METRICS_TOKEN not set: /metrics is unauthenticated", UserWarning)
        return self


@lru_cache
def get_settings() -> Settings:
    _load_env_file()
    return Settings()


def get_demo_assets_dir() -> Path:
    """Resolve the /assets directory robustly.

    Priority: DEMO_ASSETS_DIR env var -> settings.demo_assets_dir ->
    <repo>/assets where repo is services/api/../../ (i.e. F:\\market-app\\assets
    in the standard layout: app/config.py -> parents[3] is the repo root).
    """
    env_dir = os.environ.get("DEMO_ASSETS_DIR") or get_settings().demo_assets_dir
    if env_dir:
        return Path(env_dir).expanduser().resolve()
    # __file__ = .../services/api/app/config.py
    # parents[0]=app, [1]=api, [2]=services, [3]=repo root (F:\market-app)
    return Path(__file__).resolve().parents[3] / "assets"
