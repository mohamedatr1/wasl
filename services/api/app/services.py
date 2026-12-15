import hashlib
import json
import secrets
import string
import uuid
from datetime import datetime, timezone, timedelta
from sqlalchemy import select, func
from sqlalchemy.orm import Session
from app.config import get_settings
from app.errors import AppError
from app.helpers import as_utc, parse_dt
from app.models import Coupon, DeliveryZone, InventoryMovement, Order

settings = get_settings()

DEFAULT_PLATFORM_SETTINGS = {
    "platform_name": "VORIO",
    "tagline": "Good finds. Better everyday.",
    "currency": "DZD",
    "sandbox_payments_enabled": True,
    "default_delivery_message": "Delivery across Algeria — cash on delivery available.",
    "support_email": "support@vorio.dz",
    "default_delivery_fee_minor": 50000,
}


def get_effective_settings(db: Session) -> dict:
    """Code defaults merged under DB rows (so a fresh/empty table still serves defaults)."""
    from app.models import PlatformSetting
    effective = dict(DEFAULT_PLATFORM_SETTINGS)
    try:
        rows = db.scalars(select(PlatformSetting)).all()
    except Exception:
        return effective
    for r in rows:
        effective[r.key] = r.value
    return effective


def apply_review_status(db: Session, review, new_status: str) -> str:
    """Transition review moderation status, keeping product rating aggregates consistent.

    Only 'approved' reviews count toward rating_sum/rating_count.
    """
    from app.models import Product
    if new_status not in ("approved", "hidden", "pending"):
        raise AppError(422, "validation_error", "status must be approved, hidden or pending")
    old = getattr(review, "status", None) or "approved"
    if old == new_status:
        return old
    p = db.get(Product, review.product_id) if review.product_id else None
    if p:
        if old == "approved" and new_status != "approved":
            p.rating_sum = max(0, (p.rating_sum or 0) - review.rating)
            p.rating_count = max(0, (p.rating_count or 0) - 1)
        elif old != "approved" and new_status == "approved":
            p.rating_sum = (p.rating_sum or 0) + review.rating
            p.rating_count = (p.rating_count or 0) + 1
    review.status = new_status
    return old

VALID_TRANSITIONS = {
    "pending_payment": {"confirmed", "cancelled"},
    "confirmed": {"processing", "shipped", "cancelled"},
    "processing": {"shipped", "cancelled", "delivered"},
    "shipped": {"delivered", "returned"},
    "delivered": {"returned"},
    "cancelled": set(),
    "returned": set(),
}


STATUS_FILTER_ALIASES = {
    "pending": "pending_payment",
    "preparing": "processing",
    "prepared": "processing",
    "out_for_delivery": "shipped",
}


def normalize_order_status_filter(status):
    """Map dashboard fulfillment-status spellings onto canonical order statuses."""
    if not status:
        return None
    return STATUS_FILTER_ALIASES.get(status, status)


def validate_transition(current: str, target: str):
    if current == target:
        raise AppError(409, "invalid_transition", f"Order already {current}")
    if target not in VALID_TRANSITIONS.get(current, set()):
        raise AppError(409, "invalid_transition", f"Cannot move order from {current} to {target}")


def now_utc():
    return datetime.now(timezone.utc)


def validate_coupon(db: Session, code: str, subtotal_minor: int, seller_id=None, lock: bool = False) -> Coupon:
    if not code:
        raise AppError(400, "coupon_required", "Coupon code required")
    q = select(Coupon).where(Coupon.code == code.strip().upper())
    if lock:
        q = q.with_for_update()
    coupon = db.scalar(q)
    if not coupon or not coupon.is_active:
        raise AppError(400, "coupon_invalid", "Coupon is invalid or inactive")
    n = now_utc()
    if coupon.starts_at and as_utc(coupon.starts_at) > n:
        raise AppError(400, "coupon_not_started", "Coupon has not started")
    if coupon.ends_at and as_utc(coupon.ends_at) < n:
        raise AppError(400, "coupon_expired", "Coupon has expired")
    if coupon.max_uses is not None and coupon.used_count >= coupon.max_uses:
        raise AppError(400, "coupon_exhausted", "Coupon usage limit reached")
    if subtotal_minor < (coupon.min_order_minor or 0):
        raise AppError(400, "coupon_min_order", "Order subtotal below coupon minimum", {"min_order_minor": coupon.min_order_minor})
    if coupon.seller_id is not None and seller_id is not None and coupon.seller_id != seller_id:
        raise AppError(400, "coupon_seller_mismatch", "Coupon does not apply to this seller")
    return coupon


def coupon_discount(coupon: Coupon, subtotal_minor: int) -> int:
    if subtotal_minor <= 0:
        return 0
    if coupon.discount_type == "percent":
        bps = coupon.discount_bps or 0
        d = (subtotal_minor * bps) // 10000
        if coupon.max_discount_minor is not None:
            d = min(d, coupon.max_discount_minor)
    else:
        d = coupon.discount_amount_minor or 0
    return max(0, min(d, subtotal_minor))


def delivery_fee(db: Session, wilaya, wilaya_code, delivery_method: str) -> int:
    if delivery_method in ("pickup", "self_pickup"):
        return 0
    zone = None
    if wilaya_code:
        zone = db.scalar(select(DeliveryZone).where(DeliveryZone.wilaya_code == str(wilaya_code), DeliveryZone.is_active == True))
    if not zone and wilaya:
        code_or_name = str(wilaya)
        zone = db.scalar(select(DeliveryZone).where(
            (DeliveryZone.wilaya_code == code_or_name) | (DeliveryZone.wilaya_name == code_or_name),
            DeliveryZone.is_active == True))
    if not zone:
        return settings.default_delivery_fee_minor
    if delivery_method == "express" and zone.express_fee_minor is not None:
        return zone.express_fee_minor
    return zone.fee_minor


def restore_stock(db: Session, order: Order, reason="order_cancelled"):
    from app.models import ProductVariant
    for item in order.items:
        v = db.get(ProductVariant, item.variant_id)
        if not v:
            continue
        v.stock_quantity += item.quantity
        db.add(InventoryMovement(variant_id=v.id, delta=item.quantity, reason=reason, reference_type="order", reference_id=str(order.id), balance_after=v.stock_quantity))


def gen_tracking():
    alphabet = string.ascii_uppercase + string.digits
    return "VOR-" + "".join(secrets.choice(alphabet) for _ in range(12))


def gen_order_number():
    return "VOR" + now_utc().strftime("%Y%m%d") + secrets.token_hex(4).upper()


def request_hash(payload) -> str:
    raw = json.dumps(payload, sort_keys=True, default=str, ensure_ascii=False)
    return hashlib.sha256(raw.encode()).hexdigest()
