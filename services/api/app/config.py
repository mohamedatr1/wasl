import os
from functools import lru_cache
from pathlib import Path
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    app_env: str = "development"
    database_url: str = "postgresql+psycopg://vorio@127.0.0.1:5433/vorio"
    jwt_secret: str = "vorio-dev-only-change-in-production-please-rotate"
    jwt_algorithm: str = "HS256"
    access_ttl_seconds: int = 900
    refresh_ttl_seconds: int = 2592000
    password_reset_ttl_seconds: int = 3600
    default_delivery_fee_minor: int = 50000
    currency: str = "DZD"
    cors_origins: str = "*"
    # Directory served at /assets (seed demo images). Env override: DEMO_ASSETS_DIR.
    demo_assets_dir: str = ""
    # When set, relative media URLs are absolutized against this origin
    # (e.g. https://api.vorio.dz) instead of the request's own base_url.
    public_base_url: str = ""

    class Config:
        env_file = ".env"
        extra = "ignore"


@lru_cache
def get_settings() -> Settings:
    return Settings()


def get_demo_assets_dir() -> Path:
    """Resolve the /assets directory robustly.

    Priority: DEMO_ASSETS_DIR env var → settings.demo_assets_dir →
    <repo>/assets where repo is services/api/../../ (i.e. F:\\market-app\\assets
    in the standard layout: app/config.py → parents[3] is the repo root).
    """
    env_dir = os.environ.get("DEMO_ASSETS_DIR") or get_settings().demo_assets_dir
    if env_dir:
        return Path(env_dir).expanduser().resolve()
    # __file__ = .../services/api/app/config.py
    # parents[0]=app, [1]=api, [2]=services, [3]=repo root (F:\market-app)
    return Path(__file__).resolve().parents[3] / "assets"
