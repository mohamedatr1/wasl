#!/usr/bin/env python3
"""VORIO deterministic, idempotent demo seed.

Run from repo root:
  python -m scripts.seed_demo --dry-run   # validate catalog, no DB writes
  python -m scripts.seed_demo             # seed migrated DB (alembic upgrade head first)
  python scripts/seed_demo.py --dry-run   # same, direct file execution

Contract: imports the backend lane's models (services/api/app/models.py,
app.database.SessionLocal, app.security.hash_password). The seed is adapted
to the ACTUAL backend schema (see docs/DATABASE_DESIGN.md "backend diffs"):
e.g. User.full_name, Category.names, Product.title/description/attributes,
ProductVariant.stock_quantity, Coupon.discount_type/discount_bps,
CollectionItem, Banner without a placement column.

Idempotency: every row is upserted by a natural key (email, slug, sku, code,
order_number, collection+product, user+product...). Password hashes and
stock quantities are only initialised on creation, so re-running the seed
does not reset stock already moved by demo orders. Safety guard (C-4):
refuses to run unless the resolved app_env is not production/prod, a
DATABASE_URL is resolvable, and its host is loopback — unless
ALLOW_REMOTE_SEED=1 is explicitly set. --dry-run is always allowed
(no writes). Demo credentials are dev-only; see docs/DEMO_GUIDE.md.

Money: catalog prices are DZD amounts; DB stores integer centimes (x100).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
API_DIR = ROOT / "services" / "api"
if API_DIR.exists() and str(API_DIR) not in sys.path:
    sys.path.insert(0, str(API_DIR))
DATA_DIR = ROOT / "scripts" / "data"
IMAGE_BASE = os.environ.get("VORIO_SEED_IMAGE_BASE_URL", "/assets/demo-images").rstrip("/")

DESC_TAIL = {
    "en": "Sold by {store} on VORIO marketplace. Delivery available across Algeria; cash on delivery available. See product attributes for specifications and warranty details.",
    "fr": "Vendu par {store} sur la marketplace VORIO. Livraison disponible partout en Algérie ; paiement à la livraison disponible. Voir les attributs du produit pour les spécifications et la garantie.",
    "ar": "يُباع بواسطة {store} في سوق VORIO. التوصيل متوفر عبر الجزائر؛ الدفع عند الاستلام متوفر. راجع خصائص المنتج للمواصفات وتفاصيل الضمان.",
}

CUSTOMERS = [
    # email, full_name, password, locale, phone, wilaya_code, label
    ("customer@vorio.dz", "Amine Benali", "Customer123!", "fr", "+213550100001", "16", "منزل"),
    ("customer2@vorio.dz", "Sara Mansouri", "Customer123!", "fr", "+213550100002", "31", "المنزل"),
    ("customer3@vorio.dz", "Yasmine Khelifi", "Customer123!", "ar", "+213550100003", "25", "البيت"),
    ("customer4@vorio.dz", "Karim Haddad", "Customer123!", "en", "+213550100004", "19", "Home"),
    ("customer5@vorio.dz", "Lina Merad", "Customer123!", "fr", "+213550100005", "23", "Maison"),
]
EXTRA_ADDRESSES = [  # email, wilaya_code, label, commune
    ("customer@vorio.dz", "09", "الأهل", "Boufarik"),
    ("customer5@vorio.dz", "16", "المكتب", "Hydra"),
]

# order_number suffix, buyer email, [(product_slug, variant_index0, qty)], status,
# coupon code or None, delivery_method, days_ago
ORDER_SPECS = [
    (1, "customer@vorio.dz", [("nova-x5-pro-smartphone", 0, 1)], "delivered", "WELCOME10", "standard", 9),
    (2, "customer2@vorio.dz", [("comfort-3seat-sofa", 0, 1)], "shipped", None, "standard", 3),
    (3, "customer3@vorio.dz", [("oud-royal-perfume-100ml", 1, 1), ("vitamin-c-serum", 0, 1)], "confirmed", None, "standard", 1),
    (4, "customer4@vorio.dz", [("nonslip-yoga-mat", 0, 2), ("pro-football-size5", 0, 1)], "processing", None, "standard", 1),
    (5, "customer5@vorio.dz", [("classics-literature-box-set", 0, 1)], "pending_payment", None, "standard", 0),
    (6, "customer@vorio.dz", [("street-runner-sneakers", 1, 1)], "delivered", "FREESHIP", "express", 14),
    (7, "customer2@vorio.dz", [("sonaris-buds-air", 0, 1)], "cancelled", None, "standard", 5),
]
REVIEWS = [  # order suffix, rating, body, helpful_by_email
    (1, 5, "Excellent téléphone, livraison rapide à Alger. Merci VORIO !", "customer2@vorio.dz"),
    (6, 4, "Chaussures confortables, fidèles à la photo. Livraison un peu lente.", "customer4@vorio.dz"),
]


def parse_dt(value):
    if value is None:
        return None
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def slugify(text: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return slug or "brand"


def load_json(name: str):
    return json.loads((DATA_DIR / name).read_text(encoding="utf-8"))


def dry_run() -> int:
    catalog = load_json("catalog.json")
    locations = load_json("algeria_locations.json")
    products = catalog["products"]
    variants = sum(len(p["variants"]) for p in products)
    manifest_path = ROOT / "assets" / "demo-images" / "manifest.json"
    manifest_ok = "manifest missing (run scripts/fetch_demo_images.py)"
    if manifest_path.exists():
        m = json.loads(manifest_path.read_text(encoding="utf-8"))
        ok = sum(1 for e in m.get("entries", {}).values() if e.get("status") in ("downloaded", "exists"))
        manifest_ok = f"{ok}/{len(m.get('entries', {}))} images downloaded"
    print("VORIO seed DRY RUN (no DB writes)")
    print(f"  products={len(products)} variants={variants} sellers={len(catalog['sellers'])}")
    print(f"  top_categories={sum(1 for c in catalog['categories'] if not c.get('parent_slug'))} categories_total={len(catalog['categories'])}")
    print(f"  collections={len(catalog['collections'])} banners={len(catalog['banners'])} coupons={[c['code'] for c in catalog['coupons']]}")
    print(f"  wilayas={len(locations['wilayas'])} customers={len(CUSTOMERS)+2} orders={len(ORDER_SPECS)} reviews={len(REVIEWS)}")
    print(f"  images: {manifest_ok}")
    from collections import Counter
    print("  by_category:", dict(Counter(p["category_slug"] for p in products)))
    print("  by_status:", dict(Counter(p["status"] for p in products)))
    return 0


LOOPBACK_HOSTS = {"localhost", "127.0.0.1", "::1"}


def _resolve_guard_config():
    """Effective (app_env, database_url) from env first, then backend settings.

    Imports app.config.get_settings() when available (sys.path already
    includes services/api). Falls back to env-only parsing if the backend
    config cannot be imported (e.g. mid-refactor) so the guard still works.
    """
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
    return app_env, url


def seed_guard_error() -> str | None:
    """Return a refusal reason, or None when seeding is allowed (C-4).

    Allowed only when ALL hold: resolved app_env is not production/prod;
    DATABASE_URL is present; its host is loopback unless
    ALLOW_REMOTE_SEED=1 is explicitly set in the environment.
    """
    app_env, url = _resolve_guard_config()
    problems = []
    if app_env in ("production", "prod"):
        problems.append(f"resolved APP_ENV={app_env!r} indicates production")
    if not url:
        problems.append("DATABASE_URL is not resolvable (env DATABASE_URL unset and "
                        "backend settings unavailable) — set DATABASE_URL or run via the backend venv/.env")
    else:
        try:
            host = (urlparse(url).hostname or "").lower()
        except Exception:
            host = ""
        if host not in LOOPBACK_HOSTS and os.environ.get("ALLOW_REMOTE_SEED") != "1":
            problems.append(f"DATABASE_URL host {host or '(unparseable)'!r} is not loopback "
                            "(localhost/127.0.0.1/::1); demo seeding refuses networked DBs — "
                            "set ALLOW_REMOTE_SEED=1 only for an intentional exception")
    return "; ".join(problems) if problems else None


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dry-run", action="store_true", help="validate catalog/data only, no DB access")
    ap.add_argument("--create-tables-dev-only", action="store_true",
                    help="create tables via Base.metadata.create_all (ONLY if alembic migrations do not exist yet)")
    ap.add_argument("--skip-orders", action="store_true", help="seed catalog/accounts/coupons only, skip sample orders+reviews")
    args = ap.parse_args(argv)

    if args.dry_run:
        return dry_run()

    # C-4 guard (dry-run above is always allowed; it performs no writes).
    guard_error = seed_guard_error()
    if guard_error:
        print(f"REFUSING to seed demo data: {guard_error}.", file=sys.stderr)
        return 2

    try:
        from sqlalchemy import select
        from app.database import Base, SessionLocal, engine
        from app import models
        from app.security import hash_password
    except Exception as exc:  # noqa: BLE001
        print(f"Backend not importable ({type(exc).__name__}: {exc}).\n"
              "Expected services/api with app.models / app.database / app.security.hash_password.\n"
              "Run with --dry-run to validate the catalog without the backend.", file=sys.stderr)
        return 2

    catalog = load_json("catalog.json")
    locations = load_json("algeria_locations.json")
    wilaya_by_code = {w["code"]: w for w in locations["wilayas"]}
    coupon_by_code = {c["code"]: c for c in catalog["coupons"]}
    counts = {"created": {}, "updated": {}}

    def bump(kind, table):
        counts[kind][table] = counts[kind].get(table, 0) + 1

    def upsert(db, cls, lookup, values, set_on_create_only=()):
        obj = db.scalar(select(cls).where(*[getattr(cls, k) == v for k, v in lookup.items()]))
        if obj is None:
            payload = dict(lookup)
            payload.update(values)
            obj = cls(**payload)
            db.add(obj)
            db.flush()
            bump("created", cls.__tablename__)
            return obj, True
        changed = False
        for k, v in values.items():
            if k in set_on_create_only:
                continue
            if getattr(obj, k, None) != v:
                setattr(obj, k, v)
                changed = True
        if changed:
            bump("updated", cls.__tablename__)
        return obj, False

    db = SessionLocal()
    try:
        # --- schema guard -------------------------------------------------
        from sqlalchemy import inspect
        existing = set(inspect(engine).get_table_names())
        needed = {"users", "seller_profiles", "categories", "products", "product_variants"}
        if not needed.issubset(existing):
            if args.create_tables_dev_only:
                print("WARNING: --create-tables-dev-only: creating tables with metadata.create_all (dev only).")
                Base.metadata.create_all(engine)
            else:
                print(f"Database tables missing ({sorted(needed - existing)}). Run migrations first:\n"
                      "  cd services/api && alembic upgrade head\n"
                      "or, only if no migrations exist yet: --create-tables-dev-only", file=sys.stderr)
                return 2

        now = datetime.now(timezone.utc)

        # --- delivery zones (from the maintained wilayas dataset) --------
        for w in locations["wilayas"]:
            fee = w["fee_dzd"] * 100
            upsert(db, models.DeliveryZone, {"wilaya_code": w["code"]},
                   {"wilaya_name": w["names"]["fr"], "fee_minor": fee,
                    "express_fee_minor": int(round(fee * 1.8)), "estimated_days": w["estimated_days"], "is_active": True})
        db.commit()

        # --- users ---------------------------------------------------------
        users = {}
        def make_user(email, full_name, password, role, locale, phone):
            u, created = upsert(db, models.User, {"email": email},
                                 {"full_name": full_name, "role": role, "locale": locale, "phone": phone,
                                  "password_hash": hash_password(password), "is_active": True},
                                 set_on_create_only=("password_hash",))
            users[email] = u
            return u
        for email, name, pw, locale, phone, _wc, _label in CUSTOMERS:
            make_user(email, name, pw, "customer", locale, phone)
        admin = make_user("admin@vorio.dz", "VORIO Admin", "Admin123!", "admin", "fr", "+213550900001")
        make_user("super_admin@vorio.dz", "VORIO Super Admin", "Super123!", "super_admin", "fr", "+213550900002")
        db.commit()

        # --- addresses -----------------------------------------------------
        addr_by_user_code = {}
        def make_address(email, wilaya_code, label, commune=None):
            u = users[email]
            w = wilaya_by_code[wilaya_code]
            comm = commune or w["communes"][0]
            a, _ = upsert(db, models.Address, {"user_id": u.id, "label": label},
                          {"full_name": u.full_name, "phone": u.phone, "wilaya": w["names"]["fr"],
                           "wilaya_code": wilaya_code, "commune": comm,
                           "address_line": f"{comm}, {w['names']['fr']} (demo address)"})
            addr_by_user_code[(email, wilaya_code)] = a
            return a
        for email, _n, _pw, _loc, _ph, wc, label in CUSTOMERS:
            make_address(email, wc, label)
        for email, wc, label, commune in EXTRA_ADDRESSES:
            make_address(email, wc, label, commune)
        # mark first address of each customer default
        for email, _n, _pw, _loc, _ph, wc, _label in CUSTOMERS:
            a = addr_by_user_code[(email, wc)]
            if not a.is_default:
                a.is_default = True
        db.commit()

        # --- sellers ---------------------------------------------------------
        sellers = {}
        for s in catalog["sellers"]:
            su = users.get(s["email"]) or make_user(s["email"], s["store_name"], "Seller123!", "seller", "fr", None)
            sp, _ = upsert(db, models.SellerProfile, {"slug": s["slug"]},
                           {"user_id": su.id, "store_name": s["store_name"], "description": s["description"],
                            "logo_url": None, "cover_url": None, "status": s["status"],
                            "commission_bps": s["commission_bps"], "wilaya": s["wilaya"]})
            sellers[s["slug"]] = sp
        db.commit()

        # --- categories (parents first: catalog order guarantees it) -------
        cat_ids = {}
        for c in catalog["categories"]:
            lookup = {"slug": c["slug"]}
            values = {"names": c["names"], "sort_order": c["sort_order"], "is_active": c["is_active"], "image_url": None}
            if c.get("parent_slug"):
                values["parent_id"] = cat_ids[c["parent_slug"]]
            obj, _ = upsert(db, models.Category, lookup, values)
            cat_ids[c["slug"]] = obj.id
        db.commit()

        # --- brands ----------------------------------------------------------
        brand_ids = {}
        for bname in sorted({p["brand"] for p in catalog["products"]}):
            bslug = slugify(bname)
            obj, _ = upsert(db, models.Brand, {"slug": bslug}, {"name": bname, "logo_url": None, "is_active": True})
            brand_ids[bname] = obj.id
        db.commit()

        # --- products + variants + media + initial stock movements ----------
        product_objs, variant_objs = {}, {}
        for p in catalog["products"]:
            seller = sellers[p["seller_slug"]]
            description = {lang: f"{p['feature'][lang]} {DESC_TAIL[lang].format(store=seller.store_name)}"
                           for lang in ("en", "fr", "ar")}
            sales = int(hashlib.md5(p["slug"].encode()).hexdigest(), 16) % 180
            attrs = dict(p["attributes"])
            attrs.update({"subcategory": p["subcategory_slug"], "tags": p["tags"], "demo": True})
            prod, _ = upsert(db, models.Product, {"slug": p["slug"]},
                             {"seller_id": seller.id, "category_id": cat_ids[p["subcategory_slug"]],
                              "brand_id": brand_ids[p["brand"]], "title": p["title"], "description": description,
                              "sku": p["sku"], "status": p["status"], "condition": p["condition"],
                              "attributes": attrs, "is_featured": p["featured"], "sales_count": sales})
            product_objs[p["slug"]] = prod
            for idx, v in enumerate(p["variants"]):
                price = (p["base_price_dzd"] + v["price_delta_dzd"]) * 100
                compare = (p["compare_at_dzd"] + v["price_delta_dzd"]) * 100 if p["compare_at_dzd"] else None
                vname = " / ".join(str(x) for x in v["attributes"].values())
                var, created = upsert(db, models.ProductVariant, {"sku": v["sku"]},
                                      {"product_id": prod.id, "name": vname, "attributes": v["attributes"],
                                       "price_minor": price, "compare_at_minor": compare,
                                       "stock_quantity": v["stock"], "is_default": idx == 0, "is_active": True},
                                      set_on_create_only=("stock_quantity",))
                variant_objs[(p["slug"], idx)] = var
                if created:
                    db.add(models.InventoryMovement(variant_id=var.id, delta=v["stock"], reason="demo_initial_stock",
                                                    reference_type="seed", reference_id=v["sku"], balance_after=v["stock"]))
            media_url = f"{IMAGE_BASE}/detail/{p['slug']}.webp"
            existing_media = db.scalar(select(models.ProductMedia).where(
                models.ProductMedia.product_id == prod.id, models.ProductMedia.url == media_url))
            if existing_media is None:
                db.add(models.ProductMedia(product_id=prod.id, url=media_url, alt_text=p["title"]["en"][:255],
                                           media_type="image", sort_order=0))
                bump("created", "product_media")
        db.commit()

        # --- coupons ---------------------------------------------------------
        # Catalog targets the backend's newer coupon semantics
        # (kind/discount_type "free_shipping", first_order_only — backend
        # migration 0003). The mapping below inspects the ACTUAL coupon
        # check constraints/columns at seed time and adapts: native
        # free_shipping when the constraint allows it (in either `kind`
        # or `discount_type`), otherwise the legacy fixed-credit fallback
        # (promotion/fixed 600 DZD) so seeding still succeeds pre-0003.
        coupon_cols = {col.name for col in models.Coupon.__table__.columns}
        _checks = {}
        try:
            from sqlalchemy import inspect as _sa_inspect
            _checks = {x["name"]: str(x.get("sqltext", "")) for x in _sa_inspect(engine).get_check_constraints("coupons")}
        except Exception:
            _checks = {}
        _kind_allows_fs = "free_shipping" in _checks.get("ck_coupon_kind", "")
        _type_allows_fs = "free_shipping" in _checks.get("ck_coupon_type", "")
        _fs_fallback = False
        for c in catalog["coupons"]:
            values = {"kind": c["kind"], "title": c["title"], "discount_type": c["discount_type"],
                      "discount_amount_minor": c["discount_amount_minor"], "discount_bps": c["discount_bps"],
                      "max_discount_minor": c["max_discount_minor"], "min_order_minor": c["min_order_minor"],
                      "max_uses": c["max_uses"], "starts_at": parse_dt(c["starts_at"]), "ends_at": parse_dt(c["ends_at"]),
                      "is_active": True}
            if "first_order_only" in coupon_cols:
                values["first_order_only"] = bool(c.get("first_order_only", c.get("first_order_only_intent", False)))
            if c["kind"] == "free_shipping" or c["discount_type"] == "free_shipping":
                if _kind_allows_fs:
                    values["kind"] = "free_shipping"
                    values["discount_type"] = c["discount_type"] if c["discount_type"] in ("percent", "fixed") else "fixed"
                    values["discount_amount_minor"] = None
                    values["discount_bps"] = None
                elif _type_allows_fs:
                    values["discount_type"] = "free_shipping"
                    values["kind"] = c["kind"] if c["kind"] in ("coupon", "promotion") else "promotion"
                    values["discount_amount_minor"] = None
                    values["discount_bps"] = None
                else:
                    _fs_fallback = True
                    values["kind"] = "promotion"
                    values["discount_type"] = "fixed"
                    values["discount_amount_minor"] = c.get("discount_amount_minor") or 60000
                    values["discount_bps"] = None
            upsert(db, models.Coupon, {"code": c["code"]}, values, set_on_create_only=("used_count",))
        if _fs_fallback:
            print("NOTE: backend free_shipping coupon kind not landed yet (no matching check "
                  "constraint); FREESHIP seeded as legacy fixed 600 DZD credit. Re-run the "
                  "seed after backend migration 0003 lands for the native mapping.")
        db.commit()

        # --- banners -----------------------------------------------------------
        prod_by_slug = product_objs
        for b in catalog["banners"]:
            img_url = f"{IMAGE_BASE}/detail/{b['image_product_slug']}.webp"
            existing_b = db.scalar(select(models.Banner).where(models.Banner.link_url == b["link_url"],
                                                               models.Banner.sort_order == b["sort_order"]))
            if existing_b is None:
                db.add(models.Banner(title=b["title"], image_url=img_url, link_url=b["link_url"],
                                     sort_order=b["sort_order"], is_active=True,
                                     starts_at=parse_dt(b["starts_at"]), ends_at=parse_dt(b["ends_at"])))
                bump("created", "banners")
            else:
                if existing_b.title != b["title"] or existing_b.image_url != img_url:
                    existing_b.title, existing_b.image_url = b["title"], img_url
                    bump("updated", "banners")
        db.commit()

        # --- collections ---------------------------------------------------------
        for col in catalog["collections"]:
            first = col["product_slugs"][0] if col["product_slugs"] else None
            cobj, _ = upsert(db, models.Collection, {"slug": col["slug"]},
                             {"title": col["title"], "description": col["description"],
                              "image_url": f"{IMAGE_BASE}/detail/{first}.webp" if first else None,
                              "sort_order": col["sort_order"], "is_active": col["is_active"]})
            for pos, pslug in enumerate(col["product_slugs"]):
                upsert(db, models.CollectionItem, {"collection_id": cobj.id, "product_id": product_objs[pslug].id},
                       {"sort_order": (pos + 1) * 10})
        db.commit()

        # --- wishlist + notification preferences --------------------------------
        for email, pslug in [("customer@vorio.dz", "nova-x5-pro-smartphone"), ("customer@vorio.dz", "sonaris-headphones-plus"),
                             ("customer@vorio.dz", "oud-royal-perfume-100ml"), ("customer2@vorio.dz", "classic-leather-handbag"),
                             ("customer2@vorio.dz", "heritage-leather-backpack")]:
            upsert(db, models.WishlistItem, {"user_id": users[email].id, "product_id": product_objs[pslug].id}, {})
        for u in users.values():
            if u.role == "customer":
                upsert(db, models.NotificationPreference, {"user_id": u.id},
                       {"email_enabled": True, "push_enabled": True, "sms_enabled": False,
                        "price_alerts": True, "stock_alerts": True, "order_updates": True, "marketing": False})
        db.commit()

        # --- sample orders, shipments/events, reviews, notifications -------------
        if not args.skip_orders:
            def fee_for(wilaya_code, method):
                return int(round(wilaya_by_code[wilaya_code]["fee_dzd"] * 100 * (1.8 if method == "express" else 1.0)))
            def discount_for(code, subtotal):
                if not code:
                    return 0
                c = coupon_by_code[code]
                if c["discount_type"] == "percent":
                    d = subtotal * c["discount_bps"] // 10000
                    if c["max_discount_minor"]:
                        d = min(d, c["max_discount_minor"])
                else:  # fixed, and free_shipping via the retained 600 DZD fallback amount
                    d = c["discount_amount_minor"] or 0
                return max(0, min(d, subtotal))

            order_items_by_suffix = {}
            for suffix, email, items, status, coupon_code, method, days_ago in ORDER_SPECS:
                order_number = f"VORDEMO{suffix:06d}"
                existing_order = db.scalar(select(models.Order).where(models.Order.order_number == order_number))
                if existing_order is not None:
                    order_items_by_suffix[suffix] = list(existing_order.items)
                    continue
                buyer = users[email]
                wc = next(wc for e, _n, _p, _l, _ph, wc, _lb in CUSTOMERS if e == email)
                addr = addr_by_user_code[(email, wc)]
                created_at = now - timedelta(days=days_ago)
                subtotal = sum(variant_objs[(slug, vi)].price_minor * qty for slug, vi, qty in items)
                discount = discount_for(coupon_code, subtotal)
                fee = fee_for(wc, method)
                seller_id = product_objs[items[0][0]].seller_id
                snapshot = {"full_name": addr.full_name, "phone": addr.phone, "wilaya": addr.wilaya,
                            "wilaya_code": wc, "commune": addr.commune, "address_line": addr.address_line, "label": addr.label}
                order = models.Order(user_id=buyer.id, seller_id=seller_id, order_number=order_number,
                                     checkout_group_id=f"demo-checkout-{suffix:03d}", status=status,
                                     payment_status="cod_pending", payment_method="cod", delivery_method=method,
                                     subtotal_minor=subtotal, discount_minor=discount, delivery_fee_minor=fee,
                                     total_minor=subtotal - discount + fee, coupon_code=coupon_code,
                                     address_snapshot=snapshot, idempotency_key=f"demo-seed-{suffix:03d}",
                                     created_at=created_at)
                db.add(order)
                db.flush()
                bump("created", "orders")
                created_items = []
                for slug, vi, qty in items:
                    prod, var = product_objs[slug], variant_objs[(slug, vi)]
                    item = models.OrderItem(order_id=order.id, product_id=prod.id, variant_id=var.id,
                                            seller_id=prod.seller_id, title_snapshot=prod.title,
                                            variant_snapshot=var.attributes, sku_snapshot=var.sku,
                                            unit_price_minor=var.price_minor, quantity=qty,
                                            total_minor=var.price_minor * qty)
                    db.add(item)
                    created_items.append(item)
                    if status != "cancelled":
                        var.stock_quantity -= qty
                        db.add(models.InventoryMovement(variant_id=var.id, delta=-qty, reason="demo_order",
                                                        reference_type="order", reference_id=order_number,
                                                        balance_after=var.stock_quantity))
                order_items_by_suffix[suffix] = created_items
                db.flush()
                # shipment + tracking events (none for unpaid/cancelled orders)
                if status in ("delivered", "shipped", "confirmed", "processing"):
                    ship_status = {"delivered": "delivered", "shipped": "in_transit",
                                   "confirmed": "pending", "processing": "pending"}[status]
                    ship = models.Shipment(order_id=order.id, carrier="VORIO Express (demo)",
                                           tracking_code=f"VORDEMO{suffix:06d}TRK" if status in ("delivered", "shipped") else None,
                                           status=ship_status, wilaya=addr.wilaya, delivery_fee_minor=fee, created_at=created_at)
                    db.add(ship)
                    db.flush()
                    bump("created", "shipments")
                    steps = [("label_created", "Algiers hub", "Shipment label created (demo).")]
                    if status in ("processing", "shipped", "delivered"):
                        steps.append(("picked_up", "Algiers hub", "Parcel picked up from seller (demo)."))
                    if status in ("shipped", "delivered"):
                        steps.append(("in_transit", addr.wilaya, "Parcel in transit to destination wilaya (demo)."))
                    if status == "delivered":
                        steps.append(("out_for_delivery", addr.commune, "Out for delivery (demo)."))
                        steps.append(("delivered", addr.commune, "Delivered — cash on delivery collected offline (demo)."))
                    for i, (st, loc, note) in enumerate(steps):
                        db.add(models.ShipmentEvent(shipment_id=ship.id, status=st, location=loc, note=note,
                                                    created_at=created_at + timedelta(days=i)))
                        bump("created", "shipment_events")
                db.commit()

            # stagger review times deterministically handled by created_at default on insert; set explicitly:
            for suffix, rating, body, helpful_by in REVIEWS:
                items = order_items_by_suffix.get(suffix) or []
                if not items:
                    continue
                item = items[0]
                review, created = upsert(db, models.Review, {"order_item_id": item.id},
                                         {"user_id": item.order.user_id, "product_id": item.product_id,
                                          "seller_id": item.seller_id, "rating": rating, "body": body})
                if created:
                    review.created_at = item.order.created_at + timedelta(days=2)
                upsert(db, models.ReviewHelpful,
                       {"review_id": review.id, "user_id": users[helpful_by].id}, {})
                from sqlalchemy import func
                review.helpful_count = db.scalar(
                    select(func.count()).select_from(models.ReviewHelpful).where(
                        models.ReviewHelpful.review_id == review.id)) or 0
            # recompute product ratings from seeded reviews
            for pslug, prod in product_objs.items():
                rows = db.scalars(select(models.Review).where(models.Review.product_id == prod.id)).all()
                if rows:
                    prod.rating_sum = sum(r.rating for r in rows)
                    prod.rating_count = len(rows)
            db.commit()

            notes = [
                ("customer@vorio.dz", "Order delivered", "Your demo order VORDEMO000001 was delivered. Thank you!", "order_delivered", 1),
                ("customer@vorio.dz", "Order shipped", "Your demo order VORDEMO000006 is on its way.", "order_shipped", 6),
                ("customer2@vorio.dz", "Order shipped", "Your sofa (VORDEMO000002) is in transit to Oran.", "order_shipped", 2),
                ("customer3@vorio.dz", "Order confirmed", "Your demo order VORDEMO000003 was confirmed by the seller.", "order_confirmed", 3),
            ]
            for email, title, body, ntype, suffix in notes:
                payload = {"order_number": f"VORDEMO{suffix:06d}", "demo": True}
                found = db.scalar(select(models.Notification).where(models.Notification.user_id == users[email].id,
                                                                     models.Notification.title == title,
                                                                     models.Notification.type == ntype))
                if found is None:
                    db.add(models.Notification(user_id=users[email].id, title=title, body=body, type=ntype, payload=payload))
                    bump("created", "notifications")
            db.commit()

        # first-time audit marker (idempotent)
        if db.scalar(select(models.AuditLog).where(models.AuditLog.action == "demo_seed.completed")) is None:
            db.add(models.AuditLog(actor_id=admin.id, action="demo_seed.completed", entity_type="seed",
                                   entity_id="vorio-demo-v1", details={"catalog": "scripts/data/catalog.json"}))
            bump("created", "audit_logs")
            db.commit()

        print("SEED COMPLETE")
        print("  created:", json.dumps(counts["created"], sort_keys=True))
        print("  updated:", json.dumps(counts["updated"], sort_keys=True))
        print(f"  products={len(product_objs)} users={len(users)} sellers={len(sellers)}")
        return 0
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


if __name__ == "__main__":
    sys.exit(main())
