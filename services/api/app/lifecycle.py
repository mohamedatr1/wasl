"""Shared order lifecycle service: cancel / return / refund.

Used by customer, seller and admin paths so stock, sales counters, refunds,
payments and notifications stay consistent everywhere. Functions flush but do
NOT commit — the calling endpoint owns the transaction.
"""
from sqlalchemy import select, func

from app.errors import AppError
from app.helpers import audit, notify
from app.models import Order, Payment, Product, ProductVariant, Refund, SellerProfile, ShipmentEvent, StockAlert, PriceAlert
from app.services import validate_transition, restore_stock, refunded_so_far, now_utc


def notify_order_parties(db, order, title, body, ntype="order"):
    notify(db, order.user_id, title, body, ntype=ntype, payload={"order_id": order.id, "order_number": order.order_number})
    sp = db.get(SellerProfile, order.seller_id) if order.seller_id else None
    if sp:
        notify(db, sp.user_id, title, body, ntype=ntype, payload={"order_id": order.id, "order_number": order.order_number})


def evaluate_stock_alerts(db, variant_id=None, product_id=None):
    """Notify users whose stock alert can now be satisfied (variant back in stock). One-shot."""
    q = select(StockAlert).where(StockAlert.is_active == True)
    if variant_id is not None:
        q = q.where((StockAlert.variant_id == variant_id) | (StockAlert.variant_id.is_(None)))
    if product_id is not None:
        q = q.where(StockAlert.product_id == product_id)
    for a in db.scalars(q).all():
        if a.variant_id:
            v = db.get(ProductVariant, a.variant_id)
            in_stock = bool(v and v.is_active and v.stock_quantity > 0)
        else:
            in_stock = bool(db.scalar(select(ProductVariant.id).where(ProductVariant.product_id == a.product_id, ProductVariant.is_active == True, ProductVariant.stock_quantity > 0)))
        if in_stock:
            notify(db, a.user_id, "Back in stock", "An item you are watching is available again.", ntype="stock_alert", payload={"product_id": a.product_id, "variant_id": a.variant_id})
            a.notified_at = now_utc()
            a.is_active = False


def evaluate_price_alerts(db, product_id, variant_id=None):
    """Notify users whose target price is now met. One-shot."""
    q = select(PriceAlert).where(PriceAlert.is_active == True, PriceAlert.product_id == product_id)
    for a in db.scalars(q).all():
        if a.variant_id:
            v = db.get(ProductVariant, a.variant_id)
            if not v:
                continue
            price = v.price_minor
        elif variant_id:
            v = db.get(ProductVariant, variant_id)
            if not v:
                continue
            price = v.price_minor
        else:
            price = db.scalar(select(func.min(ProductVariant.price_minor)).where(ProductVariant.product_id == product_id, ProductVariant.is_active == True))
            if price is None:
                continue
        if price <= a.target_price_minor:
            notify(db, a.user_id, "Price drop", "An item you are watching dropped in price.", ntype="price_alert", payload={"product_id": a.product_id, "variant_id": a.variant_id, "price_minor": price})
            a.notified_at = now_utc()
            a.is_active = False


def _payment_for(db, order):
    return db.scalar(select(Payment).where(Payment.order_id == order.id).order_by(Payment.id))


def create_refund(db, order, amount_minor=None, reason=None, actor_id=None, ip=None, lock=False, audit_action="order.refund_created"):
    """Create a refund for a PAID order (or COD delivered reversal). Flushes, does not commit."""
    if lock:
        locked = db.scalar(select(Order).where(Order.id == order.id).with_for_update())
        if locked is not None:
            order = locked
    already_done = refunded_so_far(db, order.id)
    remaining = order.total_minor - already_done
    if order.payment_status == "refunded" or remaining <= 0:
        raise AppError(409, "already_refunded", "Order has already been fully refunded", {"total_minor": order.total_minor, "refunded_total_minor": already_done})
    # unpaid orders cannot be refunded (except COD delivered reversals)
    if order.payment_method in ("sandbox", "card"):
        if order.payment_status not in ("paid_sandbox", "paid_card"):
            raise AppError(409, "refund_not_paid", "Order has not been paid; refunds require a paid order")
    elif order.payment_method == "cod":
        if order.status not in ("delivered", "returned"):
            raise AppError(409, "refund_not_allowed", "COD refunds are only allowed for delivered orders (payout reversal)")
    if amount_minor is None:
        amount = remaining
    else:
        if not isinstance(amount_minor, int) or isinstance(amount_minor, bool):
            raise AppError(422, "validation_error", "amount_minor must be an integer (minor units)")
        amount = amount_minor
    if amount <= 0:
        raise AppError(422, "validation_error", "amount_minor must be greater than zero")
    if amount > remaining:
        raise AppError(400, "refund_exceeds_total", "Refund exceeds remaining order total", {"total_minor": order.total_minor, "refunded_total_minor": already_done, "remaining_minor": remaining, "requested_minor": amount})

    pay = _payment_for(db, order)
    method = "sandbox" if order.payment_method == "sandbox" else ("card" if order.payment_method == "card" else "cod_reversal")
    reason = reason or "Refund issued from administration dashboard"
    provider_refund_id = None
    if method == "card":
        from app.payments import get_provider_for_method
        provider = get_provider_for_method("card")  # 503 if Stripe no longer configured
        refund = Refund(order_id=order.id, payment_id=pay.id if pay else None, amount_minor=amount, reason=reason, status="pending")
        db.add(refund); db.flush()
        pi = getattr(pay, "provider_payment_intent", None) if pay else None
        if not pi and pay and pay.provider_ref:
            pi = provider.retrieve_payment_intent(pay.provider_ref)
        accepted = provider.create_refund(pi, amount, idempotency_key=f"vorio-refund-{refund.id}")
        provider_refund_id = accepted.get("id")
        refund.status = "completed"  # completed on provider accept
    else:
        refund = Refund(order_id=order.id, payment_id=pay.id if pay else None, amount_minor=amount, reason=reason, status="completed")
        db.add(refund); db.flush()
    if already_done + amount >= order.total_minor:
        order.payment_status = "refunded"
        if pay:
            pay.status = "refunded"
    audit(db, actor_id, audit_action, "order", order.id, {"refund_id": refund.id, "amount_minor": amount, "method": method, "provider_refund_id": provider_refund_id}, ip)
    notify(db, order.user_id, "Refund issued", f"A refund of {amount} minor units was issued for order {order.order_number}.", ntype="refund", payload={"order_id": order.id, "refund_id": refund.id})
    return refund


def cancel_order(db, order, actor_id=None, ip=None):
    """Cancel with stock/sales restore + refund of any paid amount. Flushes only."""
    validate_transition(order.status, "cancelled")
    was_paid = order.payment_status in ("paid_sandbox", "paid_card")
    restore_stock(db, order, reason="order_cancelled")
    order.status = "cancelled"
    if was_paid:
        remaining = order.total_minor - refunded_so_far(db, order.id)
        if remaining > 0:
            create_refund(db, order, amount_minor=remaining, reason="order_cancelled", actor_id=actor_id, ip=ip)
    if order.shipment:
        order.shipment.status = "cancelled"
        db.add(ShipmentEvent(shipment_id=order.shipment.id, status="cancelled", note="Cancelled"))
    for item in order.items:
        evaluate_stock_alerts(db, variant_id=item.variant_id, product_id=item.product_id)
    notify_order_parties(db, order, "Order cancelled", f"Order {order.order_number} was cancelled.", ntype="order")
    return order


def mark_returned(db, order, actor_id=None, ip=None, reason="returned", restock=True):
    """Mark returned: restock (+sales decrement) and refund remaining paid amount. Flushes only."""
    validate_transition(order.status, "returned")
    was_paid_like = order.payment_status in ("paid_sandbox", "paid_card") or (order.payment_method == "cod" and order.status in ("delivered", "returned"))
    if was_paid_like:
        remaining = order.total_minor - refunded_so_far(db, order.id)
        if remaining > 0:
            create_refund(db, order, amount_minor=remaining, reason=reason, actor_id=actor_id, ip=ip)
    if restock:
        restore_stock(db, order, reason="order_returned")
    order.status = "returned"
    if order.shipment:
        order.shipment.status = "returned"
        db.add(ShipmentEvent(shipment_id=order.shipment.id, status="returned", note="Marked returned"))
    for item in order.items:
        evaluate_stock_alerts(db, variant_id=item.variant_id, product_id=item.product_id)
    notify_order_parties(db, order, "Order returned", f"Order {order.order_number} was marked returned.", ntype="order")
    return order
