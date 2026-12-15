import hashlib
import json

from fastapi import APIRouter, Depends, Request
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.errors import AppError
from app.models import IdempotencyKey, Order, Payment, Refund, ShipmentEvent
from app.payments import verify_stripe_signature

router = APIRouter(prefix="/api/v1/payments", tags=["payments"])

MAX_WEBHOOK_BYTES = 256 * 1024


def _orders_for_session(db, session_id, metadata):
    # Primary resolution: our Payment rows carrying this checkout session id.
    orders = []
    if session_id:
        pays = db.scalars(select(Payment).where(Payment.provider_ref == session_id)).all()
        seen = set()
        for p in pays:
            if p.order_id and p.order_id not in seen:
                seen.add(p.order_id)
                o = db.get(Order, p.order_id)
                if o:
                    orders.append(o)
    if not orders and metadata.get("checkout_group_id"):
        orders = db.scalars(select(Order).where(Order.checkout_group_id == metadata["checkout_group_id"])).all()
    return orders


@router.post("/webhooks/stripe")
async def stripe_webhook(request: Request, db: Session = Depends(get_db)):
    settings = get_settings()
    secret = settings.stripe_webhook_secret
    if not secret:
        raise AppError(503, "payment_provider_not_configured", "Stripe webhook secret is not configured (STRIPE_WEBHOOK_SECRET)")
    raw = await request.body()
    if len(raw) > MAX_WEBHOOK_BYTES:
        raise AppError(413, "payload_too_large", "Webhook payload exceeds 256KB")
    signature = request.headers.get("stripe-signature") or request.headers.get("Stripe-Signature") or ""
    if not verify_stripe_signature(raw, signature, secret):
        raise AppError(400, "invalid_signature", "Stripe-Signature verification failed")
    try:
        event = json.loads(raw.decode("utf-8"))
    except Exception:
        raise AppError(400, "invalid_payload", "Webhook payload is not valid JSON")

    event_id = event.get("id") or hashlib.sha256(raw).hexdigest()
    scope = "stripe_webhook"
    existing = db.scalar(select(IdempotencyKey).where(IdempotencyKey.scope == scope, IdempotencyKey.key == event_id))
    if existing:
        return {"ok": True, "duplicate": True, "event_id": event_id, "type": event.get("type")}

    applied = False
    obj = ((event.get("data") or {}).get("object") or {})
    session_id = obj.get("id")
    metadata = obj.get("metadata") or {}
    etype = event.get("type") or ""

    # livemode must match the deployment expectation (false in dev/test)
    if "livemode" in obj and bool(obj.get("livemode")) != bool(settings.stripe_live_mode):
        raise AppError(400, "livemode_mismatch", "Stripe event livemode does not match server configuration")

    if etype in ("checkout.session.completed", "checkout.session.async_payment_succeeded"):
        orders = _orders_for_session(db, session_id, metadata)
        if obj.get("payment_status") != "paid":
            response_body = {"ok": True, "duplicate": False, "event_id": event_id, "type": etype, "applied": False, "reason": "payment_status_not_paid"}
            db.add(IdempotencyKey(scope=scope, key=event_id, request_hash=hashlib.sha256(raw).hexdigest(), response=response_body, status_code=200))
            db.commit()
            return response_body
        if str(obj.get("currency") or "").lower() != "dzd":
            raise AppError(400, "currency_mismatch", "Stripe session currency is not DZD")
        expected_total = sum(o.total_minor for o in orders)
        if obj.get("amount_total") is not None and int(obj["amount_total"]) != expected_total:
            raise AppError(400, "amount_mismatch", "Stripe amount_total does not match order totals", {"expected_minor": expected_total, "received_minor": int(obj["amount_total"])})
        for order in orders:
            pays = db.scalars(select(Payment).where(Payment.order_id == order.id, Payment.method == "card")).all()
            for pay in pays:
                pay.status = "paid"
                if session_id:
                    pay.provider_ref = session_id
                if obj.get("payment_intent"):
                    pay.provider_payment_intent = str(obj["payment_intent"])
            order.payment_status = "paid_card"
            if order.status == "pending_payment":
                order.status = "confirmed"
            if order.shipment:
                db.add(ShipmentEvent(shipment_id=order.shipment.id, status=order.shipment.status, note="Card payment confirmed via Stripe webhook"))
            applied = True
    elif etype in ("checkout.session.expired", "checkout.session.async_payment_failed"):
        orders = _orders_for_session(db, session_id, metadata)
        from app.lifecycle import cancel_order
        for order in orders:
            pays = db.scalars(select(Payment).where(Payment.order_id == order.id, Payment.method == "card")).all()
            for pay in pays:
                if pay.status == "pending":
                    pay.status = "cancelled"
            if order.status == "pending_payment":
                try:
                    cancel_order(db, order)
                    applied = True
                except AppError:
                    pass  # already in a terminal/other state — idempotent no-op
    elif etype == "charge.refunded":
        pi = obj.get("payment_intent")
        pays = db.scalars(select(Payment).where(Payment.provider_payment_intent == pi)).all() if pi else []
        for pay in pays:
            pend = db.scalars(select(Refund).where(Refund.order_id == pay.order_id, Refund.status == "pending")).all()
            for r in pend:
                r.status = "completed"
                applied = True

    response_body = {"ok": True, "duplicate": False, "event_id": event_id, "type": etype, "applied": applied}
    db.add(IdempotencyKey(scope=scope, key=event_id, request_hash=hashlib.sha256(raw).hexdigest(), response=response_body, status_code=200))
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        existing = db.scalar(select(IdempotencyKey).where(IdempotencyKey.scope == scope, IdempotencyKey.key == event_id))
        if existing:
            return {"ok": True, "duplicate": True, "event_id": event_id, "type": etype}
        raise
    return response_body
