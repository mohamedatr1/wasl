import hashlib
import secrets
import uuid
from collections import defaultdict
from fastapi import APIRouter, Depends, Header, Request, Response
from fastapi.responses import JSONResponse
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload
from app.config import get_settings
from app.database import get_db
from app.deps import get_current_user, get_optional_user, client_ip
from app.errors import AppError
from app.helpers import audit, product_out, variant_out
from app.models import Cart, CartItem, Product, ProductVariant, Address, Order, OrderItem, Shipment, ShipmentEvent, Payment, Coupon, InventoryMovement, IdempotencyKey, User
from app.schemas import CartAddIn, CartPatchIn, CouponIn, CheckoutPreviewIn, CheckoutIn
from app.services import validate_coupon, coupon_discount, coupon_is_free_shipping, delivery_fee, gen_tracking, gen_order_number, request_hash, sandbox_allowed
from app.payments import get_provider_for_method

router = APIRouter(tags=["cart"])
settings = get_settings()


def get_cart(db, user, guest_token):
    if user:
        cart = db.scalar(select(Cart).where(Cart.user_id == user.id).order_by(Cart.id))
        if cart:
            return cart, None
        cart = Cart(user_id=user.id)
        db.add(cart); db.flush()
        return cart, None
    if guest_token:
        cart = db.scalar(select(Cart).where(Cart.guest_token == guest_token))
        if cart:
            return cart, None
    token = secrets.token_urlsafe(24)
    cart = Cart(guest_token=token)
    db.add(cart); db.flush()
    return cart, token


def cart_items_loaded(db, cart):
    return db.scalars(select(CartItem).options(selectinload(CartItem.product), selectinload(CartItem.variant)).where(CartItem.cart_id == cart.id).order_by(CartItem.id)).all()


def cart_out(db, cart):
    items = cart_items_loaded(db, cart)
    out_items = []
    subtotal = 0
    for it in items:
        line = it.variant.price_minor * it.quantity if it.variant else 0
        subtotal += line
        out_items.append({
            "id": it.id, "cart_id": cart.id, "product_id": it.product_id, "variant_id": it.variant_id,
            "quantity": it.quantity, "unit_price_minor": it.variant.price_minor if it.variant else 0,
            "line_total_minor": line, "compare_at_minor": it.variant.compare_at_minor if it.variant else None,
            "sku": it.variant.sku if it.variant else None,
            "product": product_out(it.product, db) if it.product else None,
            "variant": variant_out(it.variant) if it.variant else None,
            "in_stock": bool(it.variant and it.variant.stock_quantity >= it.quantity),
        })
    discount = 0; coupon_valid = None
    if cart.coupon_code:
        try:
            c = validate_coupon(db, cart.coupon_code, subtotal, user_id=cart.user_id)
            # free_shipping discounts delivery fees, which carts don't carry yet -> 0 here; preview/checkout apply it
            discount = 0 if coupon_is_free_shipping(c) else coupon_discount(c, subtotal); coupon_valid = True
        except AppError:
            coupon_valid = False
    return {"id": cart.id, "user_id": cart.user_id, "guest_token": cart.guest_token, "coupon_code": cart.coupon_code, "coupon_valid": coupon_valid, "items": out_items, "subtotal_minor": subtotal, "discount_minor": discount, "total_minor": subtotal - discount, "currency": "DZD", "item_count": sum(i.quantity for i in items)}


@router.get("/api/v1/cart")
def get_my_cart(response: Response, user=Depends(get_optional_user), x_guest_token: str = Header(default=None), db: Session = Depends(get_db)):
    cart, new_token = get_cart(db, user, x_guest_token)
    if new_token:
        response.headers["X-Guest-Token"] = new_token
        cart.guest_token = new_token
    db.commit()
    result = cart_out(db, cart)
    if new_token:
        result["guest_token"] = new_token
    return result


@router.post("/api/v1/cart/items", status_code=201)
def add_item(body: CartAddIn, response: Response, user=Depends(get_optional_user), x_guest_token: str = Header(default=None), db: Session = Depends(get_db)):
    cart, new_token = get_cart(db, user, x_guest_token)
    if new_token:
        response.headers["X-Guest-Token"] = new_token
    product = db.get(Product, body.product_id)
    if not product or product.status != "published":
        raise AppError(404, "product_not_found", "Product not found or not published")
    variant = db.get(ProductVariant, body.variant_id)
    if not variant or variant.product_id != product.id or not variant.is_active:
        raise AppError(404, "variant_not_found", "Variant not found")
    existing = db.scalar(select(CartItem).where(CartItem.cart_id == cart.id, CartItem.variant_id == variant.id))
    new_qty = body.quantity + (existing.quantity if existing else 0)
    if new_qty > variant.stock_quantity:
        raise AppError(400, "insufficient_stock", "Insufficient stock", {"available": variant.stock_quantity, "requested": new_qty})
    if existing:
        existing.quantity = new_qty
    else:
        db.add(CartItem(cart_id=cart.id, product_id=product.id, variant_id=variant.id, quantity=body.quantity))
    db.commit()
    return cart_out(db, cart)


@router.patch("/api/v1/cart/items/{item_id}")
def patch_item(item_id: int, body: CartPatchIn, user=Depends(get_optional_user), x_guest_token: str = Header(default=None), db: Session = Depends(get_db)):
    cart, _ = get_cart(db, user, x_guest_token)
    item = db.get(CartItem, item_id)
    if not item or item.cart_id != cart.id:
        raise AppError(404, "cart_item_not_found", "Cart item not found")
    variant = db.get(ProductVariant, item.variant_id)
    if variant and body.quantity > variant.stock_quantity:
        raise AppError(400, "insufficient_stock", "Insufficient stock", {"available": variant.stock_quantity})
    item.quantity = body.quantity
    db.commit()
    return cart_out(db, cart)


@router.delete("/api/v1/cart/items/{item_id}")
def delete_item(item_id: int, user=Depends(get_optional_user), x_guest_token: str = Header(default=None), db: Session = Depends(get_db)):
    cart, _ = get_cart(db, user, x_guest_token)
    item = db.get(CartItem, item_id)
    if not item or item.cart_id != cart.id:
        raise AppError(404, "cart_item_not_found", "Cart item not found")
    db.delete(item); db.commit()
    return cart_out(db, cart)


@router.post("/api/v1/cart/coupon")
def apply_coupon(body: CouponIn, user=Depends(get_optional_user), x_guest_token: str = Header(default=None), db: Session = Depends(get_db)):
    cart, _ = get_cart(db, user, x_guest_token)
    items = cart_items_loaded(db, cart)
    subtotal = sum(i.variant.price_minor * i.quantity for i in items if i.variant)
    validate_coupon(db, body.code, subtotal, user_id=user.id if user else None)
    cart.coupon_code = body.code.strip().upper()
    db.commit()
    return cart_out(db, cart)


def resolve_address(db, user, payload: CheckoutPreviewIn):
    if payload.address_id:
        a = db.get(Address, payload.address_id)
        if not a:
            raise AppError(404, "address_not_found", "Address not found")
        if a.user_id != user.id:
            raise AppError(403, "forbidden", "Address belongs to another user")
        return {"address_id": a.id, "full_name": a.full_name, "phone": a.phone, "wilaya": a.wilaya, "wilaya_code": a.wilaya_code, "commune": a.commune, "address_line": a.address_line, "label": a.label, "lat": a.lat, "lng": a.lng}
    if payload.address:
        return payload.address.model_dump()
    a = db.scalar(select(Address).where(Address.user_id == user.id, Address.is_default == True))
    if not a:
        a = db.scalar(select(Address).where(Address.user_id == user.id).order_by(Address.id))
    if not a:
        raise AppError(400, "address_required", "Delivery address is required")
    return {"address_id": a.id, "full_name": a.full_name, "phone": a.phone, "wilaya": a.wilaya, "wilaya_code": a.wilaya_code, "commune": a.commune, "address_line": a.address_line, "label": a.label, "lat": a.lat, "lng": a.lng}


def compute_groups(db, user, payload: CheckoutPreviewIn, lock=False):
    if payload.payment_method not in ("cod", "sandbox", "card"):
        raise AppError(400, "invalid_payment_method", "payment_method must be cod, sandbox or card")
    if payload.payment_method == "card":
        # raises 503 payment_provider_not_configured when Stripe is not configured (never fake success)
        get_provider_for_method("card")
    if payload.payment_method == "sandbox" and not sandbox_allowed(db):
        raise AppError(400, "payment_method_unavailable", "Sandbox payments are not enabled in this environment")
    if payload.delivery_method not in ("standard", "express", "pickup", "self_pickup"):
        raise AppError(400, "invalid_delivery_method", "Invalid delivery_method")
    address = resolve_address(db, user, payload)
    cart = db.scalar(select(Cart).where(Cart.user_id == user.id))
    if not cart:
        raise AppError(400, "cart_empty", "Cart is empty")
    items = cart_items_loaded(db, cart)
    if not items:
        raise AppError(400, "cart_empty", "Cart is empty")
    # deterministic lock order
    items_sorted = sorted(items, key=lambda i: i.variant_id)
    groups = {}
    for it in items_sorted:
        q = select(ProductVariant).where(ProductVariant.id == it.variant_id)
        if lock:
            q = q.with_for_update()
        variant = db.scalar(q)
        if not variant or not variant.is_active:
            raise AppError(400, "variant_unavailable", f"Variant {it.variant_id} unavailable")
        product = db.get(Product, it.product_id)
        if not product or product.status != "published":
            raise AppError(400, "product_unavailable", "Product unavailable")
        if variant.stock_quantity < it.quantity:
            raise AppError(409, "insufficient_stock", "Insufficient stock", {"variant_id": variant.id, "available": variant.stock_quantity, "requested": it.quantity})
        sid = product.seller_id
        groups.setdefault(sid, {"seller_id": sid, "items": [], "subtotal_minor": 0})
        line = variant.price_minor * it.quantity
        groups[sid]["items"].append({"cart_item": it, "product": product, "variant": variant, "quantity": it.quantity, "unit_price_minor": variant.price_minor, "line_total_minor": line})
        groups[sid]["subtotal_minor"] += line
    group_list = list(groups.values())
    total_subtotal = sum(g["subtotal_minor"] for g in group_list)
    # delivery fees first (free_shipping coupons discount exactly these)
    for g in group_list:
        g["delivery_fee_minor"] = delivery_fee(db, address.get("wilaya"), address.get("wilaya_code"), payload.delivery_method, subtotal_minor=g["subtotal_minor"])
    total_fees = sum(g["delivery_fee_minor"] for g in group_list)
    coupon = None; total_discount = 0
    code = payload.coupon_code or cart.coupon_code
    if code:
        # seller-scoped coupon validates against that seller subtotal; else global
        # validate with lock in checkout; need peek seller
        peek = db.scalar(select(Coupon).where(Coupon.code == code.strip().upper()))
        if peek and peek.seller_id:
            rel_group = next((g for g in group_list if g["seller_id"] == peek.seller_id), None)
            rel = rel_group["subtotal_minor"] if rel_group else 0
            rel_fees = rel_group["delivery_fee_minor"] if rel_group else 0
            coupon = validate_coupon(db, code, rel, seller_id=peek.seller_id, lock=lock, user_id=user.id)
            total_discount = coupon_discount(coupon, rel, delivery_fees_minor=rel_fees)
        else:
            coupon = validate_coupon(db, code, total_subtotal, lock=lock, user_id=user.id)
            total_discount = coupon_discount(coupon, total_subtotal, delivery_fees_minor=total_fees)
    # allocate discount: per-group allocation is capped at that group's subtotal,
    # leftover is redistributed to uncapped groups; total capped at sum of subtotals.
    proportional = None
    if coupon and total_discount and not coupon.seller_id and not coupon_is_free_shipping(coupon):
        proportional = [0] * len(group_list)
        remaining = min(total_discount, total_subtotal)
        active = [i for i, g in enumerate(group_list) if g["subtotal_minor"] > 0]
        guard = 0
        while remaining > 0 and active and guard < 100:
            guard += 1
            weight_sum = sum(group_list[i]["subtotal_minor"] - proportional[i] for i in active)
            if weight_sum <= 0:
                break
            progressed = False
            for i in list(active):
                room = group_list[i]["subtotal_minor"] - proportional[i]
                share = (remaining * room) // weight_sum if weight_sum else 0
                if share <= 0:
                    continue
                give = min(share, room)
                proportional[i] += give
                remaining -= give
                progressed = True
                if proportional[i] >= group_list[i]["subtotal_minor"]:
                    active.remove(i)
            if not progressed:
                # rounding residue: give 1 minor at a time to groups with room
                for i in active:
                    if remaining <= 0:
                        break
                    if proportional[i] < group_list[i]["subtotal_minor"]:
                        proportional[i] += 1; remaining -= 1; progressed = True
                if not progressed:
                    break
        total_discount = sum(proportional)
    allocated = 0
    for idx, g in enumerate(group_list):
        if coupon and coupon_is_free_shipping(coupon):
            # each seller's discount equals that seller's delivery fee (seller-scoped: only theirs)
            if coupon.seller_id and g["seller_id"] != coupon.seller_id:
                alloc = 0
            else:
                alloc = g["delivery_fee_minor"]
        elif coupon and coupon.seller_id:
            alloc = min(total_discount, g["subtotal_minor"]) if g["seller_id"] == coupon.seller_id else 0
        elif proportional is not None:
            alloc = proportional[idx]
        else:
            alloc = 0
        allocated += alloc
        g["discount_minor"] = alloc
        g["total_minor"] = g["subtotal_minor"] - alloc + g["delivery_fee_minor"]
    if coupon_is_free_shipping(coupon) if coupon else False:
        total_discount = allocated
    totals = {
        "subtotal_minor": total_subtotal, "discount_minor": total_discount,
        "delivery_fee_minor": sum(g["delivery_fee_minor"] for g in group_list),
        "total_minor": sum(g["total_minor"] for g in group_list),
        "currency": "DZD", "payment_method": payload.payment_method,
        "payment_provider": {"card": "stripe", "sandbox": "sandbox", "cod": "cod"}[payload.payment_method],
        "is_sandbox_payment": payload.payment_method == "sandbox",
        "delivery_method": payload.delivery_method, "coupon_code": code.upper() if code else None,
    }
    return {"cart": cart, "address": address, "groups": group_list, "coupon": coupon, "totals": totals}


def preview_out(db, comp):
    groups = []
    for g in comp["groups"]:
        groups.append({
            "seller_id": g["seller_id"], "subtotal_minor": g["subtotal_minor"], "discount_minor": g["discount_minor"],
            "delivery_fee_minor": g["delivery_fee_minor"], "total_minor": g["total_minor"],
            "items": [{"product_id": i["product"].id, "variant_id": i["variant"].id, "sku": i["variant"].sku, "title": i["product"].title, "quantity": i["quantity"], "unit_price_minor": i["unit_price_minor"], "line_total_minor": i["line_total_minor"]} for i in g["items"]],
        })
    return {**comp["totals"], "address": comp["address"], "groups": groups, "seller_groups": groups}


@router.post("/api/v1/checkout/preview")
def preview(body: CheckoutPreviewIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    comp = compute_groups(db, user, body, lock=False)
    return preview_out(db, comp)


def serialize_order(db, order):
    return {
        "id": order.id, "order_number": order.order_number, "checkout_group_id": order.checkout_group_id,
        "seller_id": order.seller_id, "user_id": order.user_id, "status": order.status,
        "payment_status": order.payment_status, "payment_method": order.payment_method,
        "is_sandbox_payment": order.payment_method == "sandbox",
        "delivery_method": order.delivery_method, "subtotal_minor": order.subtotal_minor,
        "discount_minor": order.discount_minor, "delivery_fee_minor": order.delivery_fee_minor,
        "total_minor": order.total_minor, "coupon_code": order.coupon_code, "currency": "DZD",
        "address": order.address_snapshot,
        "items": [{"id": i.id, "order_item_id": i.id, "product_id": i.product_id, "variant_id": i.variant_id, "title": i.title_snapshot, "variant": i.variant_snapshot, "sku": i.sku_snapshot, "quantity": i.quantity, "unit_price_minor": i.unit_price_minor, "total_minor": i.total_minor} for i in order.items],
        "shipment": ({"id": order.shipment.id, "tracking_code": order.shipment.tracking_code, "carrier": order.shipment.carrier, "status": order.shipment.status, "wilaya": order.shipment.wilaya} if order.shipment else None),
    }


@router.post("/api/v1/checkout", status_code=201)
def checkout(body: CheckoutIn, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    try:
        idem_key = body.idempotency_key or request.headers.get("Idempotency-Key") or request.headers.get("idempotency-key")
        payload_dict = body.model_dump()
        phash = request_hash(payload_dict)
        scope = f"checkout:{user.id}"
        if idem_key:
            existing = db.scalar(select(IdempotencyKey).where(IdempotencyKey.scope == scope, IdempotencyKey.key == idem_key))
            if existing:
                if existing.request_hash != phash:
                    raise AppError(409, "idempotency_conflict", "Idempotency key reused with different payload")
                return JSONResponse(status_code=existing.status_code, content=existing.response)
        comp = compute_groups(db, user, body, lock=True)
        group_id = uuid.uuid4().hex
        orders = []
        payments_created = []
        for g in comp["groups"]:
            is_sandbox = body.payment_method == "sandbox"
            is_card = body.payment_method == "card"
            order = Order(
                user_id=user.id, seller_id=g["seller_id"], order_number=gen_order_number(), checkout_group_id=group_id,
                status="confirmed" if is_sandbox else "pending_payment",
                payment_status="paid_sandbox" if is_sandbox else ("awaiting_payment" if is_card else "cod_pending"),
                payment_method=body.payment_method, delivery_method=body.delivery_method,
                subtotal_minor=g["subtotal_minor"], discount_minor=g["discount_minor"],
                delivery_fee_minor=g["delivery_fee_minor"], total_minor=g["total_minor"],
                coupon_code=comp["totals"]["coupon_code"], address_snapshot=comp["address"],
                idempotency_key=idem_key,
            )
            db.add(order); db.flush()
            for entry in g["items"]:
                v = entry["variant"]; p = entry["product"]
                db.add(OrderItem(order_id=order.id, product_id=p.id, variant_id=v.id, seller_id=g["seller_id"], title_snapshot=p.title or {}, variant_snapshot={"id": v.id, "sku": v.sku, "name": v.name, "attributes": v.attributes or {}}, sku_snapshot=v.sku, unit_price_minor=v.price_minor, quantity=entry["quantity"], total_minor=entry["line_total_minor"]))
                v.stock_quantity -= entry["quantity"]
                p.sales_count = (p.sales_count or 0) + entry["quantity"]
                db.add(InventoryMovement(variant_id=v.id, delta=-entry["quantity"], reason="order", reference_type="order", reference_id=str(order.id), balance_after=v.stock_quantity))
            payment = Payment(order_id=order.id, method=body.payment_method, status="paid" if is_sandbox else "pending", amount_minor=g["total_minor"], currency="DZD", provider_ref=("sandbox_" + secrets.token_hex(8)) if is_sandbox else None)
            db.add(payment); payments_created.append(payment)
            shipment = Shipment(order_id=order.id, carrier="WASL Delivery", tracking_code=gen_tracking(), status="pending", wilaya=comp["address"].get("wilaya"), delivery_fee_minor=g["delivery_fee_minor"])
            db.add(shipment); db.flush()
            db.add(ShipmentEvent(shipment_id=shipment.id, status="pending", note="Shipment created (sandbox)" if is_sandbox else "Shipment created", location=comp["address"].get("wilaya")))
            orders.append(order)
        provider_session = None
        if body.payment_method == "card":
            provider = get_provider_for_method("card")  # 503 if unconfigured (checked in preview too)
            provider_session = provider.create_checkout_session(
                amount_minor=comp["totals"]["total_minor"], currency="DZD",
                metadata={"checkout_group_id": group_id, "order_ids": ",".join(str(o.id) for o in orders), "user_id": str(user.id)},
                product_name=f"WASL order {group_id[:8]}",
            )
            for pay in payments_created:
                pay.provider_ref = provider_session["id"]
            db.flush()
        if comp["coupon"]:
            comp["coupon"].used_count = (comp["coupon"].used_count or 0) + 1
        cart = comp["cart"]
        for it in list(cart.items):
            db.delete(it)
        cart.coupon_code = None
        audit(db, user.id, "checkout.completed", "checkout_group", group_id, {"orders": [o.id for o in orders], "payment_method": body.payment_method, "sandbox": body.payment_method == "sandbox"}, client_ip(request))
        from app.lifecycle import notify_order_parties
        for o in orders:
            notify_order_parties(db, o, "Order placed", f"Order {o.order_number} was placed.", ntype="order")
        from app.ranking import bump_history_version
        bump_history_version()
        from app.home_cache import invalidate_home_cache
        invalidate_home_cache()
        db.flush()
        # reload items/shipments for serialization
        for o in orders:
            db.refresh(o)
        response_body = {
            "checkout_group_id": group_id, **comp["totals"],
            "checkout_url": provider_session.get("url") if provider_session else None,
            "provider_ref": provider_session["id"] if provider_session else [p.provider_ref for p in payments_created[:1]][0] if payments_created else None,
            "orders": [serialize_order(db, o) for o in orders],
            "grouped_orders": [serialize_order(db, o) for o in orders],
            "shipments": [{"id": o.shipment.id, "order_id": o.id, "tracking_code": o.shipment.tracking_code, "status": o.shipment.status, "carrier": o.shipment.carrier} for o in orders if o.shipment],
            "address": comp["address"],
        }
        if idem_key:
            db.add(IdempotencyKey(scope=scope, key=idem_key, request_hash=phash, response=response_body, status_code=201))
        db.commit()
        return JSONResponse(status_code=201, content=response_body)
    except AppError:
        db.rollback(); raise
    except Exception:
        db.rollback(); raise
