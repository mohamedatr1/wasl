import re
from datetime import datetime, timezone
from sqlalchemy.orm import Session
from app.config import get_settings
from app.models import AuditLog, Notification, Product, ProductVariant


def abs_url(url, base_url=None):
    """Absolutize a stored (possibly relative) media URL.

    Absolute http(s)/data URLs pass through unchanged. Root-relative paths
    (e.g. seed assets ``/assets/demo-images/detail/x.jpg``) are prefixed with
    PUBLIC_BASE_URL when configured, else the current request's base_url.
    With neither available the stored relative value is returned unchanged.
    """
    if not url or not isinstance(url, str):
        return url
    if url.startswith(("http://", "https://", "data:")):
        return url
    if not url.startswith("/"):
        return url
    base = (get_settings().public_base_url or "").strip() or (str(base_url) if base_url else "")
    if not base:
        return url
    return base.rstrip("/") + url


def slugify(text: str) -> str:
    text = (text or "").strip().lower()
    text = re.sub(r"[^a-z0-9]+", "-", text).strip("-")
    return text or "item"


def localized(value, locale="en"):
    if isinstance(value, dict):
        return value.get(locale) or value.get("en") or value.get("fr") or value.get("ar") or next(iter(value.values()), "")
    return value or ""


def paginate_params(page: int = 1, limit: int = 20):
    page = max(1, page)
    limit = max(1, min(100, limit))
    return page, limit


def paged(items, total, page, limit):
    return {"items": items, "total": total, "page": page, "limit": limit}


def audit(db: Session, actor_id, action, entity_type=None, entity_id=None, details=None, ip=None):
    db.add(AuditLog(actor_id=actor_id, action=action, entity_type=entity_type, entity_id=str(entity_id) if entity_id is not None else None, details=details or {}, ip_address=ip))


def notify(db: Session, user_id, title, body="", ntype="info", payload=None):
    db.add(Notification(user_id=user_id, title=title, body=body, type=ntype, payload=payload or {}))
    # Push dispatch hook: best-effort, never raises into the request (no-op when unconfigured).
    try:
        from app.push import send_to_user

        send_to_user(db, user_id, title, body=body, data={"type": ntype, **(payload or {})})
    except Exception:
        pass


def product_rating(p: Product):
    if not p.rating_count:
        return 0.0
    return round(p.rating_sum / p.rating_count, 2)


def variant_out(v: ProductVariant):
    return {
        "id": v.id, "product_id": v.product_id, "sku": v.sku, "name": v.name,
        "attributes": v.attributes or {}, "price_minor": v.price_minor,
        "compare_at_minor": v.compare_at_minor, "stock_quantity": v.stock_quantity,
        "in_stock": v.stock_quantity > 0 and bool(v.is_active),
        "is_default": bool(v.is_default), "is_active": bool(v.is_active),
    }


def product_out(p: Product, db: Session = None, base_url=None):
    variants = [variant_out(v) for v in (p.variants or [])]
    prices = [v["price_minor"] for v in variants if v["is_active"]]
    # Primary/cover media first, then gallery order (sort_order, id) for stability.
    ordered_media = sorted(
        (p.media or []),
        key=lambda m: (not bool(getattr(m, "is_primary", False)), m.sort_order or 0, m.id or 0),
    )
    media = [{
        "id": m.id, "url": abs_url(m.url, base_url), "alt_text": m.alt_text,
        "media_type": m.media_type, "sort_order": m.sort_order,
        "variant_id": getattr(m, "variant_id", None),
        "is_primary": bool(getattr(m, "is_primary", False)),
    } for m in ordered_media]
    seller = None
    if p.seller:
        seller = {"id": p.seller.id, "store_name": p.seller.store_name, "slug": p.seller.slug, "status": p.seller.status, "logo_url": abs_url(p.seller.logo_url, base_url), "cover_url": abs_url(p.seller.cover_url, base_url)}
    return {
        "id": p.id, "seller_id": p.seller_id, "category_id": p.category_id, "brand_id": p.brand_id,
        "title": p.title or {}, "description": p.description or {},
        "slug": p.slug, "sku": p.sku, "status": p.status, "condition": p.condition,
        "attributes": p.attributes or {}, "is_featured": bool(p.is_featured),
        "rating": product_rating(p), "rating_count": p.rating_count, "sales_count": p.sales_count,
        "price_minor": min(prices) if prices else None,
        "cover_url": media[0]["url"] if media else None,
        "variants": variants, "media": media, "seller": seller,
        "category": {"id": p.category.id, "slug": p.category.slug, "names": p.category.names, "image_url": abs_url(p.category.image_url, base_url)} if p.category else None,
        "brand": {"id": p.brand.id, "name": p.brand.name, "slug": p.brand.slug, "logo_url": abs_url(p.brand.logo_url, base_url)} if p.brand else None,
        "created_at": p.created_at.isoformat() if p.created_at else None,
    }


def user_out(u):
    return {"id": u.id, "email": u.email, "phone": u.phone, "full_name": u.full_name, "role": u.role, "is_active": bool(u.is_active), "locale": u.locale,
        "avatar_url": getattr(u, "avatar_url", None), "created_at": u.created_at.isoformat() if u.created_at else None}


def address_out(a):
    return {"id": a.id, "user_id": a.user_id, "label": a.label, "full_name": a.full_name, "phone": a.phone, "wilaya": a.wilaya, "wilaya_code": a.wilaya_code, "commune": a.commune, "address_line": a.address_line, "lat": a.lat, "lng": a.lng, "is_default": bool(a.is_default)}


def as_utc(dt):
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def parse_dt(value):
    """Parse an ISO datetime. None/empty -> None; invalid non-empty -> ValueError (callers map to 422)."""
    if value is None or value == "":
        return None
    if isinstance(value, datetime):
        return as_utc(value)
    s = str(value).strip()
    if not s:
        return None
    try:
        return as_utc(datetime.fromisoformat(s.replace("Z", "+00:00")))
    except Exception as exc:
        raise ValueError(f"invalid datetime: {value!r}") from exc
