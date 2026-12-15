#!/usr/bin/env python3
"""Point DB demo-media URLs from .jpg to .webp (detail/ and thumbs/ paths).

Updates, through the backend's own models/session:
  ProductMedia.url, Banner.image_url, Collection.image_url,
  Category.image_url, Brand.logo_url, SellerProfile.logo_url/cover_url
Only values containing '/detail/' or '/thumbs/' and ending in .jpg/.jpeg
are rewritten (to the same path with .webp). originals//archive paths and
external URLs are untouched. Idempotent: a re-run reports 0 changes.

Safety (C-4, same guard family as seed_demo.py): refuses unless the
resolved app_env is not production/prod, DATABASE_URL is resolvable, and
its host is loopback — unless ALLOW_REMOTE_SEED=1. --dry-run reports the
rows that would change and writes nothing.

Usage (repo root, backend venv python):
  python -m scripts.update_media_urls_webp [--dry-run]
"""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
API_DIR = ROOT / "services" / "api"
if API_DIR.exists() and str(API_DIR) not in sys.path:
    sys.path.insert(0, str(API_DIR))
ASSETS = ROOT / "assets"

LOOPBACK_HOSTS = {"localhost", "127.0.0.1", "::1"}


def guard_error() -> str | None:
    settings = None
    try:
        from app.config import get_settings
        settings = get_settings()
    except Exception:
        settings = None
    env_app = os.environ.get("APP_ENV", "").strip()
    env_url = os.environ.get("DATABASE_URL", "").strip()
    app_env = (env_app or getattr(settings, "app_env", "") or "").strip().lower()
    url = env_url or (getattr(settings, "database_url", "") or "").strip()
    problems = []
    if app_env in ("production", "prod"):
        problems.append(f"resolved APP_ENV={app_env!r} indicates production")
    if not url:
        problems.append("DATABASE_URL is not resolvable")
    else:
        try:
            host = (urlparse(url).hostname or "").lower()
        except Exception:
            host = ""
        if host not in LOOPBACK_HOSTS and os.environ.get("ALLOW_REMOTE_SEED") != "1":
            problems.append(f"DATABASE_URL host {host or '(unparseable)'!r} is not loopback")
    return "; ".join(problems) if problems else None


def to_webp(url: str) -> str | None:
    if not url or not isinstance(url, str):
        return None
    if "/detail/" not in url and "/thumbs/" not in url:
        return None
    low = url.lower()
    if low.endswith(".jpg"):
        return url[:-4] + ".webp"
    if low.endswith(".jpeg"):
        return url[:-5] + ".webp"
    return None


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dry-run", action="store_true", help="report rows that would change, write nothing")
    args = ap.parse_args(argv)

    err = guard_error()
    if err:
        print(f"REFUSING media URL update: {err}.", file=sys.stderr)
        return 2

    try:
        from app.database import SessionLocal
        from app import models
    except Exception as exc:  # noqa: BLE001
        print(f"Backend not importable ({type(exc).__name__}: {exc}).", file=sys.stderr)
        return 2

    targets = [
        ("product_media", models.ProductMedia, "url"),
        ("banners", models.Banner, "image_url"),
        ("collections", models.Collection, "image_url"),
        ("categories", models.Category, "image_url"),
        ("brands", models.Brand, "logo_url"),
        ("seller_profiles.logo_url", models.SellerProfile, "logo_url"),
        ("seller_profiles.cover_url", models.SellerProfile, "cover_url"),
    ]

    db = SessionLocal()
    total_changed = 0
    missing_files = 0
    try:
        for label, cls, field in targets:
            rows = db.query(cls).all()
            changed = 0
            for row in rows:
                old = getattr(row, field, None)
                new = to_webp(old) if old else None
                if not new:
                    continue
                # sanity: the .webp file must exist under assets/
                marker = "/assets/"
                idx = new.find(marker)
                rel = new[idx + len(marker):] if idx >= 0 else new.lstrip("/")
                if not (ASSETS / rel).exists():
                    missing_files += 1
                if not args.dry_run:
                    setattr(row, field, new)
                changed += 1
                if changed <= 2 and args.dry_run:
                    print(f"  would update {label}: {old} -> {new}")
            print(f"{label}: {changed} row(s) {'would be ' if args.dry_run else ''}updated")
            total_changed += changed
        if args.dry_run:
            db.rollback()
            print(f"DRY RUN — nothing written. Total would change: {total_changed} (missing webp files: {missing_files})")
        else:
            db.commit()
            print(f"Done. Total rows updated: {total_changed} (missing webp files: {missing_files})")
        return 0
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


if __name__ == "__main__":
    sys.exit(main())
