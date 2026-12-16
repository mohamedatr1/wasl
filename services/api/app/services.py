import hashlib
import json
import secrets
import string
import uuid
from datetime import datetime, timezone, timedelta
import logging
from sqlalchemy import select, func
from sqlalchemy.orm import Session
from app.config import get_settings
from app.errors import AppError
from app.helpers import as_utc, parse_dt
from app.models import Coupon, DeliveryZone, InventoryMovement, Order

settings = get_settings()

DEFAULT_PLATFORM_SETTINGS = {
    "platform_name": "WASL",
    "tagline": "Good finds. Better everyday.",
    "currency": "DZD",
    "sandbox_payments_enabled": True,
    "default_delivery_message": "Delivery across Algeria — cash on delivery available.",
    "support_email": "support@wasl.dz",
    "default_delivery_fee_minor": 50000,
    "ranking_weights": {"content": 0.30, "collaborative": 0.30, "popularity": 0.15, "velocity": 0.15, "affinity": 0.10},
}


def get_effective_settings(db: Session) -> dict:
    """Code defaults merged under DB rows (so a fresh/empty table still serves defaults)."""
    from app.models import PlatformSetting
    effective = dict(DEFAULT_PLATFORM_SETTINGS)
    try:
        rows = db.scalars(select(PlatformSetting)).all()
    except Exception as exc:
        logging.getLogger("wasl").warning("platform settings load failed, using defaults", extra={"context": {"error": str(exc)}})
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
    from app.home_cache import invalidate_home_cache
    invalidate_home_cache()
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


def validate_coupon(db: Session, code: str, subtotal_minor: int, seller_id=None, lock: bool = False, user_id=None) -> Coupon:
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
    if getattr(coupon, "first_order_only", False) and user_id is not None:
        from app.models import Order as _Order
        prior = db.scalar(select(func.count()).select_from(select(_Order).where(_Order.user_id == user_id, _Order.status != "cancelled").subquery())) or 0
        if prior > 0:
            raise AppError(400, "first_order_only", "This coupon is valid for first orders only")
    return coupon


def coupon_is_free_shipping(coupon) -> bool:
    return getattr(coupon, "kind", None) == "free_shipping"


def coupon_discount(coupon: Coupon, subtotal_minor: int, delivery_fees_minor: int = 0) -> int:
    if coupon_is_free_shipping(coupon):
        # discount equals total delivery fees, capped at the fees themselves
        return max(0, min(delivery_fees_minor, delivery_fees_minor))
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


def sandbox_allowed(db: Session) -> bool:
    """Sandbox payments require: env kill-switch on, non-production env, and the
    platform setting sandbox_payments_enabled=true (all three)."""
    if not settings.sandbox_payments_enabled_env:
        return False
    if settings.app_env == "production":
        return False
    effective = get_effective_settings(db)
    return effective.get("sandbox_payments_enabled") is True


def delivery_fee(db: Session, wilaya, wilaya_code, delivery_method: str, subtotal_minor: int = 0) -> int:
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
        default_fee = get_effective_settings(db).get("default_delivery_fee_minor", settings.default_delivery_fee_minor)
        try:
            return int(default_fee)
        except Exception:
            return settings.default_delivery_fee_minor
    # free-over threshold is per seller group subtotal
    free_over = getattr(zone, "free_over_minor", 0) or 0
    if free_over > 0 and (subtotal_minor or 0) >= free_over:
        return 0
    if delivery_method == "express" and zone.express_fee_minor is not None:
        return zone.express_fee_minor
    return zone.fee_minor


PAID_LIKE_PAYMENT_STATUSES = ("paid_sandbox", "paid_card", "refunded")


def paid_like_filter():
    """SQL condition for revenue-bearing orders: fulfilled-ish status AND actually paid."""
    from sqlalchemy import and_
    return and_(Order.status.notin_(("cancelled", "returned", "pending_payment")), Order.payment_status.in_(PAID_LIKE_PAYMENT_STATUSES))


def gross_orders_filter():
    """Gross predicate (before refunds): paid-like orders PLUS COD orders once delivered
    (status=delivered with payment_status=cod_pending counts as earned gross).
    revenue(net) = gross - completed refunds over gross orders."""
    from sqlalchemy import and_, or_
    return and_(
        Order.status.notin_(("cancelled", "returned", "pending_payment")),
        or_(
            Order.payment_status.in_(PAID_LIKE_PAYMENT_STATUSES),
            and_(Order.status == "delivered", Order.payment_method == "cod"),
        ),
    )


def analytics_series(db: Session, days: int, seller_id=None):
    """Daily series for the last `days` days (inclusive, ascending, zero-filled).

    Day bucket = cast(order.created_at, Date) in the DB session timezone.
    orders/gross use the gross predicate (paid-like incl. delivered COD).
    revenue(day) = gross(day) - completed refunds CREATED that day whose order
    is gross-eligible (refund-day attribution, documented choice).
    SQL aggregation only — no load-all.
    """
    from datetime import timedelta as _td
    from sqlalchemy import cast, Date
    from app.models import Refund
    days = max(1, min(90, int(days)))
    today = db.scalar(select(func.current_date()))
    start = today - _td(days=days - 1)
    day_col = cast(Order.created_at, Date)
    q = (select(day_col.label("d"), func.count().label("n"), func.coalesce(func.sum(Order.total_minor), 0).label("gross"))
         .where(gross_orders_filter(), day_col >= start, day_col <= today)
         .group_by(day_col))
    rq = (select(cast(Refund.created_at, Date).label("d"), func.coalesce(func.sum(Refund.amount_minor), 0).label("amt"))
          .join(Order, Order.id == Refund.order_id)
          .where(Refund.status == "completed", gross_orders_filter(), cast(Refund.created_at, Date) >= start, cast(Refund.created_at, Date) <= today)
          .group_by(cast(Refund.created_at, Date)))
    if seller_id is not None:
        q = q.where(Order.seller_id == seller_id)
        rq = rq.where(Order.seller_id == seller_id)
    gross_by_day = {d: (int(n), int(g)) for d, n, g in db.execute(q).all()}
    refunds_by_day = {d: int(a) for d, a in db.execute(rq).all()}
    items = []
    for i in range(days):
        d = start + _td(days=i)
        n, g = gross_by_day.get(d, (0, 0))
        items.append({"date": d.isoformat(), "orders": n, "gross_minor": g, "revenue_minor": g - refunds_by_day.get(d, 0)})
    return {"days": days, "items": items}


def refunded_so_far(db: Session, order_id) -> int:
    """Sum of completed refunds only (pending cod_reversal/card refunds don't count until completed)."""
    from app.models import Refund
    return int(db.scalar(select(func.coalesce(func.sum(Refund.amount_minor), 0)).where(Refund.order_id == order_id, Refund.status == "completed")) or 0)


def restore_stock(db: Session, order: Order, reason="order_cancelled"):
    from app.models import ProductVariant, Product
    for item in order.items:
        v = db.get(ProductVariant, item.variant_id)
        if not v:
            continue
        v.stock_quantity += item.quantity
        db.add(InventoryMovement(variant_id=v.id, delta=item.quantity, reason=reason, reference_type="order", reference_id=str(order.id), balance_after=v.stock_quantity))
        p = db.get(Product, item.product_id)
        if p:
            p.sales_count = max(0, (p.sales_count or 0) - item.quantity)
    from app.home_cache import invalidate_home_cache
    invalidate_home_cache()


def gen_tracking():
    alphabet = string.ascii_uppercase + string.digits
    return "VOR-" + "".join(secrets.choice(alphabet) for _ in range(12))


def gen_order_number():
    return "VOR" + now_utc().strftime("%Y%m%d") + secrets.token_hex(4).upper()


def request_hash(payload) -> str:
    raw = json.dumps(payload, sort_keys=True, default=str, ensure_ascii=False)
    return hashlib.sha256(raw.encode()).hexdigest()
