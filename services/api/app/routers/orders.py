from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy import select, func
from sqlalchemy.orm import Session, selectinload
from app.database import get_db
from app.deps import get_current_user, client_ip
from app.errors import AppError
from app.helpers import paged, paginate_params, audit, notify
from app.models import User, Order, Payment, Refund, ReturnRequest, ShipmentEvent, Shipment, SellerProfile
from app.schemas import ReturnIn
from app.services import validate_transition, restore_stock, normalize_order_status_filter

router = APIRouter(tags=["orders"])


def order_out(db, order, for_seller=False):
    items = [{"id": i.id, "order_item_id": i.id, "product_id": i.product_id, "variant_id": i.variant_id, "seller_id": i.seller_id, "title": i.title_snapshot, "title_snapshot": i.title_snapshot, "variant": i.variant_snapshot, "variant_snapshot": i.variant_snapshot, "sku": i.sku_snapshot, "quantity": i.quantity, "unit_price_minor": i.unit_price_minor, "total_minor": i.total_minor} for i in order.items]
    shipment = None
    if order.shipment:
        shipment = {"id": order.shipment.id, "tracking_code": order.shipment.tracking_code, "carrier": order.shipment.carrier, "status": order.shipment.status, "wilaya": order.shipment.wilaya, "delivery_fee_minor": order.shipment.delivery_fee_minor, "events": [{"id": e.id, "status": e.status, "location": e.location, "note": e.note, "created_at": e.created_at.isoformat() if e.created_at else None} for e in order.shipment.events]}
    payments = db.scalars(select(Payment).where(Payment.order_id == order.id)).all()
    buyer = db.get(User, order.user_id) if order.user_id else None
    # Seller DTO: name/phone/address only — never buyer email (privacy).
    if for_seller:
        customer = {"full_name": buyer.full_name, "name": buyer.full_name, "phone": buyer.phone} if buyer else None
    else:
        customer = {"id": buyer.id, "full_name": buyer.full_name, "name": buyer.full_name, "email": buyer.email, "phone": buyer.phone} if buyer else None
    sp = db.get(SellerProfile, order.seller_id) if order.seller_id else None
    seller = {"id": sp.id, "store_name": sp.store_name, "name": sp.store_name, "slug": sp.slug} if sp else None
    addr = order.address_snapshot or {}
    delivery_address = ", ".join(str(x) for x in (addr.get("address_line"), addr.get("commune"), addr.get("wilaya")) if x) or None
    if shipment is not None:
        shipment = {**shipment, "lat": addr.get("lat"), "lng": addr.get("lng")}
    return {
        "id": order.id, "order_number": order.order_number, "checkout_group_id": order.checkout_group_id,
        "user_id": order.user_id, "seller_id": order.seller_id, "status": order.status, "fulfillment_status": order.status,
        "user": customer, "customer": customer, "buyer": customer,
        "customer_name": buyer.full_name if buyer else None, "customer_email": None if for_seller else (buyer.email if buyer else None),
        "seller": seller, "store": seller,
        "seller_name": sp.store_name if sp else None, "store_name": sp.store_name if sp else None,
        "carrier": shipment["carrier"] if shipment else None,
        "tracking_number": shipment["tracking_code"] if shipment else None,
        "tracking_code": shipment["tracking_code"] if shipment else None,
        "shipment_status": shipment["status"] if shipment else None,
        "delivery_address": delivery_address, "lat": addr.get("lat"), "lng": addr.get("lng"),
        "payment_status": order.payment_status, "payment_method": order.payment_method,
        "is_sandbox_payment": order.payment_method == "sandbox", "sandbox": order.payment_method == "sandbox",
        "delivery_method": order.delivery_method, "subtotal_minor": order.subtotal_minor,
        "discount_minor": order.discount_minor, "delivery_fee_minor": order.delivery_fee_minor,
        "total_minor": order.total_minor, "coupon_code": order.coupon_code, "currency": "DZD",
        "address": order.address_snapshot, "address_snapshot": order.address_snapshot,
        "items": items, "shipment": shipment,
        "payments": [{"id": p.id, "method": p.method, "status": p.status, "amount_minor": p.amount_minor, "provider_ref": p.provider_ref, "is_sandbox": p.method == "sandbox"} for p in payments],
        "created_at": order.created_at.isoformat() if order.created_at else None,
        "updated_at": order.updated_at.isoformat() if order.updated_at else None,
    }


def load_order(db, oid):
    return db.scalar(select(Order).options(selectinload(Order.items), selectinload(Order.shipment).selectinload(Shipment.events)).where(Order.id == oid))


@router.get("/api/v1/orders")
def list_orders(user: User = Depends(get_current_user), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(Order).where(Order.user_id == user.id)
    if status:
        q = q.where(Order.status == normalize_order_status_filter(status))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Order.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([order_out(db, r) for r in rows], total, page, limit)


@router.get("/api/v1/orders/{order_id}")
def get_order(order_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    o = load_order(db, order_id)
    if not o:
        raise AppError(404, "order_not_found", "Order not found")
    is_seller = user.seller_profile and user.seller_profile.id == o.seller_id
    if o.user_id != user.id and not is_seller and user.role not in ("admin", "super_admin"):
        raise AppError(403, "forbidden", "Order belongs to another user")
    return order_out(db, o)


@router.get("/api/v1/orders/{order_id}/tracking")
def tracking(order_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    o = load_order(db, order_id)
    if not o:
        raise AppError(404, "order_not_found", "Order not found")
    is_seller = user.seller_profile and user.seller_profile.id == o.seller_id
    if o.user_id != user.id and not is_seller and user.role not in ("admin", "super_admin"):
        raise AppError(403, "forbidden", "Order belongs to another user")
    if not o.shipment:
        return {"order_id": o.id, "status": o.status, "shipment": None, "events": []}
    return {"order_id": o.id, "order_number": o.order_number, "status": o.status, "shipment": {"id": o.shipment.id, "tracking_code": o.shipment.tracking_code, "carrier": o.shipment.carrier, "status": o.shipment.status}, "events": [{"id": e.id, "status": e.status, "location": e.location, "note": e.note, "created_at": e.created_at.isoformat() if e.created_at else None} for e in o.shipment.events]}


def do_cancel(db, order, actor):
    """Shared lifecycle cancel (customer/seller/admin): restock + refund paid amounts + notify."""
    from app.lifecycle import cancel_order

    cancel_order(db, order, actor_id=getattr(actor, "id", None))


@router.post("/api/v1/orders/{order_id}/cancel")
def cancel_order(order_id: int, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    o = load_order(db, order_id)
    if not o:
        raise AppError(404, "order_not_found", "Order not found")
    if o.user_id != user.id and user.role not in ("admin", "super_admin"):
        raise AppError(403, "forbidden", "Order belongs to another user")
    do_cancel(db, o, user)
    audit(db, user.id, "order.cancelled", "order", o.id, {}, client_ip(request))
    db.commit(); db.refresh(o)
    return order_out(db, o)


@router.post("/api/v1/orders/{order_id}/returns", status_code=201)
def request_return(order_id: int, body: ReturnIn, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    o = load_order(db, order_id)
    if not o:
        raise AppError(404, "order_not_found", "Order not found")
    if o.user_id != user.id:
        raise AppError(403, "forbidden", "Order belongs to another user")
    # Customer return REQUEST only: order stays in its current status until an
    # admin approves via POST /admin/returns/{id}/approve (see admin router).
    validate_transition(o.status, "returned")
    if db.scalar(select(ReturnRequest).where(ReturnRequest.order_id == o.id, ReturnRequest.status == "pending")):
        raise AppError(409, "return_already_requested", "A return request is already pending for this order")
    rr = ReturnRequest(order_id=o.id, user_id=user.id, reason=body.reason, status="pending")
    db.add(rr)
    from app.lifecycle import notify_order_parties

    notify_order_parties(db, o, "Return requested", f"A return was requested for order {o.order_number}.", ntype="return")
    audit(db, user.id, "order.return_requested", "order", o.id, {"reason": body.reason}, client_ip(request))
    db.commit(); db.refresh(o)
    out = order_out(db, o)
    out["return_request_id"] = rr.id
    out["return_request_status"] = rr.status
    return out
