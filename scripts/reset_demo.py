#!/usr/bin/env python3
"""Remove VORIO demo seed data (dev only).

Safety rules (all enforced, no override flag for production):
  * Requires the explicit flag --confirm-dev-reset.
  * Resolved app_env (env or backend app.config settings) must not be
    production/prod.
  * DATABASE_URL must be resolvable and its host must be loopback
    (localhost/127.0.0.1/::1) unless ALLOW_REMOTE_SEED=1 is explicitly set.
  * Refuses when DATABASE_URL looks like production (contains 'prod'/'production'
    and does not point at localhost/127.0.0.1) — this heuristic wins even
    over ALLOW_REMOTE_SEED=1.
Deletes only rows belonging to the demo seed (catalog slugs/SKUs, demo
emails, demo order numbers, demo coupons/banners/collections, all seeded
delivery zones). Never drops tables.

Usage (repo root):
  python -m scripts.reset_demo --confirm-dev-reset [--dry-run]
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
API_DIR = ROOT / "services" / "api"
if API_DIR.exists() and str(API_DIR) not in sys.path:
    sys.path.insert(0, str(API_DIR))
DATA_DIR = ROOT / "scripts" / "data"

DEMO_EMAILS = ["customer@vorio.dz", "customer2@vorio.dz", "customer3@vorio.dz", "customer4@vorio.dz",
               "customer5@vorio.dz", "seller@vorio.dz", "seller2@vorio.dz", "seller3@vorio.dz",
               "seller4@vorio.dz", "seller5@vorio.dz", "seller6@vorio.dz", "seller7@vorio.dz",
               "seller8@vorio.dz", "seller9@vorio.dz", "seller10@vorio.dz", "admin@vorio.dz",
               "super_admin@vorio.dz"]


LOOPBACK_HOSTS = {"localhost", "127.0.0.1", "::1"}


def looks_production(url: str) -> bool:
    u = url.lower()
    if ("prod" in u) and ("127.0.0.1" not in u and "localhost" not in u):
        return True
    return False


def reset_guard_error(settings) -> str | None:
    """Return a refusal reason, or None when the reset is allowed (C-4).

    Effective config resolves env-first (APP_ENV/DATABASE_URL), then the
    backend settings object (app.config.get_settings()). ALL must hold:
    app_env not production/prod; DATABASE_URL present and not
    production-looking; host loopback unless ALLOW_REMOTE_SEED=1.
    """
    env_app = os.environ.get("APP_ENV", "").strip()
    env_url = os.environ.get("DATABASE_URL", "").strip()
    app_env = (env_app or getattr(settings, "app_env", "") or "").strip().lower()
    url = env_url or (getattr(settings, "database_url", "") or "").strip()
    problems = []
    if app_env in ("production", "prod"):
        problems.append(f"resolved APP_ENV={app_env!r} indicates production")
    if not url:
        problems.append("DATABASE_URL is not resolvable (env DATABASE_URL unset and "
                        "backend settings unavailable)")
    else:
        if looks_production(url):
            problems.append("DATABASE_URL looks like production (contains 'prod' hint on a non-loopback host)")
        try:
            host = (urlparse(url).hostname or "").lower()
        except Exception:
            host = ""
        if host not in LOOPBACK_HOSTS and os.environ.get("ALLOW_REMOTE_SEED") != "1":
            problems.append(f"DATABASE_URL host {host or '(unparseable)'!r} is not loopback "
                            "(localhost/127.0.0.1/::1); refusing to reset demo data on a networked DB — "
                            "set ALLOW_REMOTE_SEED=1 only for an intentional exception")
    return "; ".join(problems) if problems else None


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--confirm-dev-reset", action="store_true", required=True,
                    help="required acknowledgement that this is a DEV reset")
    ap.add_argument("--dry-run", action="store_true", help="print what would be deleted, delete nothing")
    args = ap.parse_args(argv)

    try:
        from sqlalchemy import delete, select
        from app.config import get_settings
        from app.database import SessionLocal
        from app import models
    except Exception as exc:  # noqa: BLE001
        print(f"Backend not importable ({type(exc).__name__}: {exc}); nothing deleted.", file=sys.stderr)
        return 2

    settings = get_settings()
    guard_error = reset_guard_error(settings)
    if guard_error:
        print(f"REFUSING dev reset: {guard_error}.", file=sys.stderr)
        return 2

    catalog = json.loads((DATA_DIR / "catalog.json").read_text(encoding="utf-8"))
    locations = json.loads((DATA_DIR / "algeria_locations.json").read_text(encoding="utf-8"))
    product_slugs = [p["slug"] for p in catalog["products"]]
    variant_skus = [v["sku"] for p in catalog["products"] for v in p["variants"]]
    seller_slugs = [s["slug"] for s in catalog["sellers"]]
    category_slugs = [c["slug"] for c in catalog["categories"]]
    collection_slugs = [c["slug"] for c in catalog["collections"]]
    coupon_codes = [c["code"] for c in catalog["coupons"]]

    def slugify(text):
        import re
        return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-") or "brand"
    brand_slugs = sorted({slugify(p["brand"]) for p in catalog["products"]})
    wilaya_codes = [w["code"] for w in locations["wilayas"]]

    db = SessionLocal()
    deleted = {}
    try:
        def run(label, stmt):
            if args.dry_run:
                counted = stmt  # callable returning count
                deleted[label] = counted()
                return
            result = db.execute(stmt)
            deleted[label] = result.rowcount if result.rowcount is not None and result.rowcount >= 0 else 0

        def count(cls, *conds):
            return lambda: db.scalar(select(cls).where(*conds).with_only_columns(cls.id)) or \
                sum(1 for _ in db.scalars(select(cls).where(*conds)).all())

        demo_users = db.scalars(select(models.User).where(models.User.email.in_(DEMO_EMAILS))).all()
        user_ids = [u.id for u in demo_users]
        demo_products = db.scalars(select(models.Product).where(models.Product.slug.in_(product_slugs))).all()
        product_ids = [p.id for p in demo_products]
        demo_orders = db.scalars(select(models.Order).where(models.Order.order_number.like("VORDEMO%"))).all()
        order_ids = [o.id for o in demo_orders]
        demo_reviews = db.scalars(select(models.Review).where(models.Review.product_id.in_(product_ids))).all() if product_ids else []
        review_ids = [r.id for r in demo_reviews]
        demo_shipments = db.scalars(select(models.Shipment).where(models.Shipment.order_id.in_(order_ids))).all() if order_ids else []
        shipment_ids = [s.id for s in demo_shipments]

        # FK-safe order: children first. (count() is used only for --dry-run)
        # audit_logs.actor_id references users, so the seed audit row must go first
        from sqlalchemy import or_ as _or
        audit_cond = _or(models.AuditLog.actor_id.in_(user_ids or [-1]), models.AuditLog.action == "demo_seed.completed")
        steps = [
            ("audit_logs", models.AuditLog, audit_cond),
            ("review_reports", models.ReviewReport, models.ReviewReport.review_id.in_(review_ids) if review_ids else models.ReviewReport.id == -1),
            ("review_helpful", models.ReviewHelpful, models.ReviewHelpful.review_id.in_(review_ids) if review_ids else models.ReviewHelpful.id == -1),
            ("reviews", models.Review, models.Review.id.in_(review_ids) if review_ids else models.Review.id == -1),
            ("refunds", models.Refund, models.Refund.order_id.in_(order_ids or [-1])),
            ("payments", models.Payment, models.Payment.order_id.in_(order_ids or [-1])),
            ("return_requests", models.ReturnRequest, models.ReturnRequest.order_id.in_(order_ids or [-1])),
            ("shipment_events", models.ShipmentEvent, models.ShipmentEvent.shipment_id.in_(shipment_ids) if shipment_ids else models.ShipmentEvent.id == -1),
            ("shipments", models.Shipment, models.Shipment.id.in_(shipment_ids) if shipment_ids else models.Shipment.id == -1),
            ("order_items", models.OrderItem, models.OrderItem.order_id.in_(order_ids) if order_ids else models.OrderItem.id == -1),
            ("orders", models.Order, models.Order.id.in_(order_ids) if order_ids else models.Order.id == -1),
            ("inventory_movements", models.InventoryMovement, models.InventoryMovement.variant_id.in_(
                [v.id for v in db.scalars(select(models.ProductVariant).where(models.ProductVariant.sku.in_(variant_skus))).all()] or [-1])),
            ("collection_items", models.CollectionItem, models.CollectionItem.collection_id.in_(
                [c.id for c in db.scalars(select(models.Collection).where(models.Collection.slug.in_(collection_slugs))).all()] or [-1])),
            ("product_media", models.ProductMedia, models.ProductMedia.product_id.in_(product_ids or [-1])),
            ("cart_items", models.CartItem, models.CartItem.user_id.in_(user_ids or [-1]) if hasattr(models.CartItem, "user_id") else models.CartItem.id == -1),
            ("carts", models.Cart, models.Cart.user_id.in_(user_ids or [-1])),
            ("product_variants", models.ProductVariant, models.ProductVariant.sku.in_(variant_skus)),
            ("products", models.Product, models.Product.id.in_(product_ids or [-1])),
            ("collections", models.Collection, models.Collection.slug.in_(collection_slugs)),
            ("coupons", models.Coupon, models.Coupon.code.in_(coupon_codes)),
            ("banners_demo", models.Banner, models.Banner.link_url.like("%placement=%")),
            ("wishlist_items", models.WishlistItem, models.WishlistItem.user_id.in_(user_ids or [-1])),
            ("price_alerts", models.PriceAlert, models.PriceAlert.user_id.in_(user_ids or [-1])),
            ("stock_alerts", models.StockAlert, models.StockAlert.user_id.in_(user_ids or [-1])),
            ("notifications", models.Notification, models.Notification.user_id.in_(user_ids or [-1])),
            ("notification_preferences", models.NotificationPreference, models.NotificationPreference.user_id.in_(user_ids or [-1])),
            ("addresses", models.Address, models.Address.user_id.in_(user_ids or [-1])),
            ("seller_profiles", models.SellerProfile, models.SellerProfile.slug.in_(seller_slugs)),
            ("password_reset_tokens", models.PasswordResetToken, models.PasswordResetToken.user_id.in_(user_ids or [-1])),
            ("refresh_sessions", models.RefreshSession, models.RefreshSession.user_id.in_(user_ids or [-1])),
            ("users", models.User, models.User.id.in_(user_ids or [-1])),
            # children before parents: categories.parent_id is a self-FK
            ("categories_children", models.Category, (models.Category.slug.in_(category_slugs)) & (models.Category.parent_id.is_not(None))),
            ("categories_top", models.Category, (models.Category.slug.in_(category_slugs)) & (models.Category.parent_id.is_(None))),
            ("brands", models.Brand, models.Brand.slug.in_(brand_slugs)),
            ("delivery_zones", models.DeliveryZone, models.DeliveryZone.wilaya_code.in_(wilaya_codes)),
        ]
        for label, cls, cond in steps:
            if args.dry_run:
                n = len(db.scalars(select(cls).where(cond)).all())
                deleted[label] = n
            else:
                result = db.execute(delete(cls).where(cond))
                deleted[label] = result.rowcount if result.rowcount is not None and result.rowcount >= 0 else 0
        if args.dry_run:
            db.rollback()
            print("DRY RUN — nothing deleted. Would delete:")
        else:
            db.commit()
            print("Dev demo reset complete. Deleted:")
        for k, v in deleted.items():
            print(f"  {k}: {v}")
        return 0
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


if __name__ == "__main__":
    sys.exit(main())
