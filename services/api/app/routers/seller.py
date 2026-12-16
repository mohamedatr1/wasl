from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy import select, func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload
from app.database import get_db
from app.deps import require_seller, get_current_user, client_ip
from app.errors import AppError
from app.helpers import paged, paginate_params, product_out, audit, slugify, abs_url, parse_dt
from app.models import User, Product, ProductVariant, ProductMedia, Order, OrderItem, Payout, InventoryMovement, SellerProfile, Coupon, Review
from app.schemas import ProductIn, ProductPatch, OrderStatusIn, SellerStoreIn, SellerPromotionIn, SellerPayoutDetailsIn
from app.services import validate_transition, restore_stock, normalize_order_status_filter
from app.home_cache import invalidate_home_cache

router = APIRouter(tags=["seller"])


def seller_profile(user: User):
    p = user.seller_profile
    if not p:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    return p


def assert_not_suspended(sp, user: User):
    """Suspended sellers may read but not write (products/orders/promotions/store)."""
    if user.role == "seller" and sp is not None and sp.status == "suspended":
        raise AppError(403, "seller_suspended", "Suspended sellers cannot make changes")


def load_own_product(db, pid, seller_id):
    p = db.scalar(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller)).where(Product.id == pid))
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    if p.seller_id != seller_id:
        raise AppError(403, "forbidden", "Product belongs to another seller")
    return p


def unique_slug(db, base, exclude_id=None):
    slug = slugify(base)
    cand = slug
    i = 2
    while True:
        q = select(Product.id).where(Product.slug == cand)
        if exclude_id:
            q = q.where(Product.id != exclude_id)
        if not db.scalar(q):
            return cand
        cand = f"{slug}-{i}"; i += 1


def _set_product_media(db, p, media_list):
    """Replace a product's gallery with validated rows.

    - variant_id (optional) must reference one of THIS product's variants.
    - exactly one media row is flagged primary; when none is requested the
      first row becomes the cover (is_primary=True).
    - media order is the request order unless explicit non-zero sort_order
      values are provided.
    """
    variant_ids = set(db.scalars(select(ProductVariant.id).where(ProductVariant.product_id == p.id)).all())
    rows = []
    for m in (media_list or []):
        d = m.model_dump() if hasattr(m, "model_dump") else dict(m)
        vid = d.get("variant_id")
        if vid is not None and vid not in variant_ids:
            raise AppError(400, "variant_not_found", f"Media variant {vid} does not belong to this product")
        rows.append({
            "url": d.get("url"),
            "alt_text": d.get("alt_text"),
            "media_type": d.get("media_type") or "image",
            "sort_order": int(d.get("sort_order") or 0),
            "variant_id": vid,
            "is_primary": bool(d.get("is_primary")),
        })
    if rows and all(r["sort_order"] == 0 for r in rows):
        for i, r in enumerate(rows):
            r["sort_order"] = i
    if rows and not any(r["is_primary"] for r in rows):
        rows[0]["is_primary"] = True
    seen_primary = False
    for r in rows:
        if r["is_primary"]:
            if seen_primary:
                r["is_primary"] = False
            else:
                seen_primary = True
        db.add(ProductMedia(product_id=p.id, **r))


@router.post("/api/v1/seller/products", status_code=201)
def create_product(body: ProductIn, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user)
    assert_not_suspended(sp, user)
    if body.status == "published" and sp.status != "approved" and user.role == "seller":
        raise AppError(403, "seller_not_approved", "Seller must be approved to publish")
    if db.scalar(select(Product).where(Product.sku == body.sku)):
        raise AppError(409, "sku_taken", "SKU already exists")
    title_en = (body.title or {}).get("en") or next(iter((body.title or {}).values()), body.sku)
    slug = unique_slug(db, body.slug or title_en)
    if not sp:
        raise AppError(400, "seller_required", "Seller profile required to create product")
    p = Product(seller_id=sp.id, category_id=body.category_id, brand_id=body.brand_id, title=body.title, description=body.description, slug=slug, sku=body.sku, status=body.status, condition=body.condition, attributes=body.attributes)
    db.add(p); db.flush()
    for v in body.variants:
        if db.scalar(select(ProductVariant).where(ProductVariant.sku == v.sku)):
            raise AppError(409, "variant_sku_taken", f"Variant SKU {v.sku} already exists")
        nv = ProductVariant(product_id=p.id, sku=v.sku, name=v.name, attributes=v.attributes, price_minor=v.price_minor, compare_at_minor=v.compare_at_minor, stock_quantity=v.stock_quantity, is_default=v.is_default or len(body.variants) == 1, is_active=v.is_active)
        db.add(nv); db.flush()
        if v.stock_quantity:
            db.add(InventoryMovement(variant_id=nv.id, delta=v.stock_quantity, reason="initial_stock", reference_type="product", reference_id=str(p.id), balance_after=v.stock_quantity))
    db.flush()
    _set_product_media(db, p, body.media)
    from app.ranking import refresh_search_tsv, invalidate_tfidf
    refresh_search_tsv(db, p)
    invalidate_tfidf()
    audit(db, user.id, "seller.product_created", "product", p.id, {"sku": p.sku}, client_ip(request))
    invalidate_home_cache()
    db.commit(); db.refresh(p)
    # reload with relations
    p = db.scalar(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller)).where(Product.id == p.id))
    return product_out(p, db)


@router.get("/api/v1/seller/products")
def list_seller_products(user: User = Depends(require_seller), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20), search: str = Query(default=None)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    page, limit = paginate_params(page, limit)
    q = select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller)).where(Product.seller_id == sp.id)
    if status:
        q = q.where(Product.status == status)
    if search:
        q = q.where(Product.sku.ilike(f"%{search}%"))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Product.updated_at.desc()).offset((page - 1) * limit).limit(limit)).unique().all()
    return paged([product_out(p, db) for p in rows], total, page, limit)


@router.patch("/api/v1/seller/products/{product_id}")
def patch_product(product_id: int, body: ProductPatch, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    assert_not_suspended(sp, user)
    p = load_own_product(db, product_id, sp.id)
    data = body.model_dump(exclude_none=True)
    variants = data.pop("variants", None); media = data.pop("media", None)
    if "status" in data and data["status"] == "published" and sp.status != "approved" and user.role == "seller":
        raise AppError(403, "seller_not_approved", "Seller not approved")
    if "slug" in data and data["slug"] != p.slug:
        data["slug"] = unique_slug(db, data["slug"], exclude_id=p.id)
    for k, v in data.items():
        setattr(p, k, v)
    changed_variants = []  # (variant_id, old_price, old_stock, new_price, new_stock)
    if variants is not None:
        for v in variants:
            if v.get("id"):
                ex = db.get(ProductVariant, v["id"])
                if not ex or ex.product_id != p.id:
                    raise AppError(400, "variant_not_found", "Variant not found on product")
                old_price, old_stock = ex.price_minor, ex.stock_quantity
                for kk, vv in v.items():
                    if kk != "id":
                        setattr(ex, kk, vv)
                db.flush()
                if ex.stock_quantity != old_stock:
                    db.add(InventoryMovement(variant_id=ex.id, delta=ex.stock_quantity - old_stock, reason="seller_adjustment", reference_type="product", reference_id=str(p.id), balance_after=ex.stock_quantity))
                changed_variants.append((ex.id, old_price, old_stock, ex.price_minor, ex.stock_quantity))
            else:
                if db.scalar(select(ProductVariant).where(ProductVariant.sku == v["sku"])):
                    raise AppError(409, "variant_sku_taken", "Variant SKU exists")
                nv = ProductVariant(product_id=p.id, **v)
                db.add(nv); db.flush()
                if nv.stock_quantity:
                    db.add(InventoryMovement(variant_id=nv.id, delta=nv.stock_quantity, reason="initial_stock", reference_type="product", reference_id=str(p.id), balance_after=nv.stock_quantity))
    if changed_variants:
        from app.lifecycle import evaluate_price_alerts, evaluate_stock_alerts
        for vid, old_price, old_stock, new_price, new_stock in changed_variants:
            if new_price < old_price:
                evaluate_price_alerts(db, p.id, variant_id=vid)
            if old_stock == 0 and new_stock > 0:
                evaluate_stock_alerts(db, variant_id=vid, product_id=p.id)
    if media is not None:
        for m in db.scalars(select(ProductMedia).where(ProductMedia.product_id == p.id)).all():
            db.delete(m)
        db.flush()
        _set_product_media(db, p, media)
    from app.ranking import refresh_search_tsv, invalidate_tfidf
    refresh_search_tsv(db, p)
    invalidate_tfidf()
    audit(db, user.id, "seller.product_updated", "product", p.id, {}, client_ip(request))
    invalidate_home_cache()
    db.commit()
    db.expire_all()
    p = db.scalar(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller)).where(Product.id == p.id))
    return product_out(p, db)



@router.delete("/api/v1/seller/products/{product_id}")
def delete_product(product_id: int, request: Request, db: Session = Depends(get_db), user: User = Depends(require_seller)):
    sp = seller_profile(user)
    p = db.scalar(select(Product).where(Product.id == product_id, Product.seller_id == sp.id))
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    has_orders = db.scalar(select(func.count(OrderItem.id)).where(OrderItem.product_id == p.id)) or 0
    if has_orders:
        p.status = "suspended"
        for v in p.variants:
            v.is_active = False
        audit(db, user.id, "seller.product_archived", "product", p.id, {"reason": "has_orders"}, client_ip(request))
        db.commit()
        invalidate_home_cache()
        return {"ok": True, "archived": True}
    try:
        for m in list(p.media):
            db.delete(m)
        for v in list(p.variants):
            db.delete(v)
        db.flush()
        db.delete(p)
        db.commit()
    except IntegrityError:
        db.rollback()
        p = db.get(Product, product_id)
        p.status = "suspended"
        db.commit()
        invalidate_home_cache()
        return {"ok": True, "archived": True}
    audit(db, user.id, "seller.product_deleted", "product", product_id, {}, client_ip(request))
    invalidate_home_cache()
    return {"ok": True, "deleted": True}


@router.get("/api/v1/seller/orders")
def list_seller_orders(user: User = Depends(require_seller), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.routers.orders import order_out
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    page, limit = paginate_params(page, limit)
    q = select(Order).where(Order.seller_id == sp.id)
    if status:
        q = q.where(Order.status == normalize_order_status_filter(status))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Order.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([order_out(db, r, for_seller=True) for r in rows], total, page, limit)


@router.patch("/api/v1/seller/orders/{order_id}/status")
def seller_order_status(order_id: int, body: OrderStatusIn, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    assert_not_suspended(sp, user)
    order = db.get(Order, order_id)
    if not order:
        raise AppError(404, "order_not_found", "Order not found")
    if order.seller_id != sp.id:
        raise AppError(403, "forbidden", "Order belongs to another seller")
    target = normalize_order_status_filter(body.status)
    if target == "confirmed" and order.payment_status == "awaiting_payment":
        raise AppError(409, "payment_required", "Cannot confirm an unpaid card order awaiting payment")
    if target == "cancelled":
        from app.lifecycle import cancel_order
        cancel_order(db, order, actor_id=user.id, ip=client_ip(request))
    elif target == "returned":
        from app.lifecycle import mark_returned
        mark_returned(db, order, actor_id=user.id, ip=client_ip(request))
    else:
        validate_transition(order.status, target)
        order.status = target
        if order.shipment:
            if body.tracking_code:
                order.shipment.tracking_code = body.tracking_code
            if body.carrier:
                order.shipment.carrier = body.carrier
            order.shipment.status = target
            from app.models import ShipmentEvent
            db.add(ShipmentEvent(shipment_id=order.shipment.id, status=target, note="Updated by seller"))
        from app.lifecycle import notify_order_parties
        notify_order_parties(db, order, "Order status updated", f"Order {order.order_number} is now {target}.", ntype="order")
    audit(db, user.id, "seller.order_status", "order", order.id, {"status": target, "requested": body.status}, client_ip(request))
    db.commit(); db.refresh(order)
    from app.routers.orders import order_out
    return order_out(db, order, for_seller=True)


@router.get("/api/v1/seller/analytics/summary")
def seller_analytics(user: User = Depends(require_seller), db: Session = Depends(get_db)):
    from sqlalchemy import and_
    from app.models import Refund, OrderItem
    from app.services import paid_like_filter, gross_orders_filter
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    orders_count = db.scalar(select(func.count()).select_from(select(Order).where(Order.seller_id == sp.id).subquery())) or 0
    # gross = paid-like totals BEFORE refunds (incl. COD once delivered); net = gross - completed refunds
    gross_total = db.scalar(select(func.coalesce(func.sum(Order.total_minor), 0)).where(Order.seller_id == sp.id, gross_orders_filter())) or 0
    refunds_done = db.scalar(select(func.coalesce(func.sum(Refund.amount_minor), 0)).join(Order, Order.id == Refund.order_id).where(Order.seller_id == sp.id, Refund.status == "completed", gross_orders_filter())) or 0
    revenue = int(gross_total) - int(refunds_done)
    prod_count = db.scalar(select(func.count()).select_from(select(Product).where(Product.seller_id == sp.id).subquery())) or 0
    units = db.scalar(select(func.coalesce(func.sum(OrderItem.quantity), 0)).join(Order, Order.id == OrderItem.order_id).where(Order.seller_id == sp.id, paid_like_filter())) or 0
    by_status = {s: c for s, c in db.execute(select(Order.status, func.count()).where(Order.seller_id == sp.id).group_by(Order.status)).all()}
    return {"seller_id": sp.id, "orders_count": orders_count, "products_count": prod_count, "units_sold": int(units), "revenue_minor": revenue, "gross_minor": int(gross_total), "refunded_minor": int(refunds_done), "currency": "DZD", "by_status": by_status}


def _generate_payouts(db, sp):
    """Lazily materialize one Payout per delivered order (idempotent by order_id):
    total - commission_bps - completed refunds."""
    from app.services import refunded_so_far
    delivered = db.scalars(select(Order).where(Order.seller_id == sp.id, Order.status == "delivered")).all()
    created = False
    for o in delivered:
        if db.scalar(select(Payout.id).where(Payout.order_id == o.id)):
            continue
        commission = (o.total_minor * (sp.commission_bps or 0)) // 10000
        amount = o.total_minor - commission - refunded_so_far(db, o.id)
        if amount > 0:
            db.add(Payout(seller_id=sp.id, order_id=o.id, amount_minor=amount, currency="DZD", status="pending"))
            created = True
    if created:
        db.commit()


@router.get("/api/v1/seller/analytics/series")
def seller_analytics_series(user: User = Depends(require_seller), db: Session = Depends(get_db), days: int = Query(default=30)):
    from app.services import analytics_series
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    return analytics_series(db, days, seller_id=sp.id)


def _payout_details_out(sp: SellerProfile):
    return {
        "method": sp.payout_method,
        "account_name": sp.payout_account_name,
        "account_number": sp.payout_account_number,
        "bank_name": sp.payout_bank_name,
        "notes": sp.payout_notes,
        "configured": bool(sp.payout_method and sp.payout_account_name and sp.payout_account_number),
    }


def _payout_out(r: Payout, order_number: str | None = None):
    return {
        "id": r.id, "seller_id": r.seller_id, "order_id": r.order_id, "order_number": order_number,
        "amount_minor": r.amount_minor, "currency": r.currency, "status": r.status,
        "method": getattr(r, "method", None), "reference": getattr(r, "reference", None),
        "notes": getattr(r, "notes", None),
        "approved_at": r.approved_at.isoformat() if getattr(r, "approved_at", None) else None,
        "paid_at": r.paid_at.isoformat() if getattr(r, "paid_at", None) else None,
        "created_at": r.created_at.isoformat() if r.created_at else None,
    }


@router.get("/api/v1/seller/payout-details")
def get_seller_payout_details(user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    return _payout_details_out(sp)


@router.put("/api/v1/seller/payout-details")
@router.patch("/api/v1/seller/payout-details")
def upsert_seller_payout_details(body: SellerPayoutDetailsIn, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    sp.payout_method = body.method
    sp.payout_account_name = body.account_name.strip()
    sp.payout_account_number = body.account_number.strip()
    sp.payout_bank_name = (body.bank_name or "").strip() or None
    sp.payout_notes = (body.notes or "").strip() or None
    audit(db, user.id, "seller.payout_details_updated", "seller", sp.id, {"method": sp.payout_method}, client_ip(request))
    db.commit()
    db.refresh(sp)
    return _payout_details_out(sp)


@router.get("/api/v1/seller/payouts")
def seller_payouts(user: User = Depends(require_seller), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20), status: str = Query(default=None)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    _generate_payouts(db, sp)
    page, limit = paginate_params(page, limit)
    q = select(Payout).where(Payout.seller_id == sp.id)
    totals = dict(db.execute(select(Payout.status, func.coalesce(func.sum(Payout.amount_minor), 0)).where(Payout.seller_id == sp.id).group_by(Payout.status)).all())
    if status:
        q = q.where(Payout.status == status)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Payout.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    order_ids = [r.order_id for r in rows if r.order_id]
    order_numbers = {}
    if order_ids:
        order_numbers = dict(db.execute(select(Order.id, Order.order_number).where(Order.id.in_(order_ids))).all())
    out = paged([_payout_out(r, order_numbers.get(r.order_id)) for r in rows], total, page, limit)
    out["summary"] = {
        "pending_minor": int(totals.get("pending", 0)),
        "approved_minor": int(totals.get("approved", 0)),
        "paid_minor": int(totals.get("paid", 0)),
        "rejected_minor": int(totals.get("rejected", 0)),
        "total_minor": sum(int(v) for v in totals.values()),
        "currency": "DZD",
    }
    out["payout_details"] = _payout_details_out(sp)
    return out


# --- Seller store profile (web dashboard: /seller/store) -------------------
# GET returns 404 when the seller has no profile yet; PUT/PATCH upserts
# (creates a pending profile on first save — documented behaviour).

def _store_seller_role(user: User):
    if user.role not in ("seller", "admin", "super_admin"):
        raise AppError(403, "forbidden", "Seller role required")
    return user


def store_out(sp: SellerProfile, user: User = None, base_url=None):
    names = sp.names if isinstance(sp.names, dict) and sp.names else {"en": sp.store_name}
    desc = sp.description if isinstance(sp.description, dict) else ({"en": sp.description} if sp.description else {})
    email = sp.contact_email or (user.email if user else None)
    return {
        "id": sp.id, "seller_id": sp.id, "user_id": sp.user_id,
        "store_name": sp.store_name,
        "name": names, "names": names,
        "name_en": names.get("en", sp.store_name), "name_fr": names.get("fr", ""), "name_ar": names.get("ar", ""),
        "description": desc,
        "description_en": desc.get("en", ""), "description_fr": desc.get("fr", ""), "description_ar": desc.get("ar", ""),
        "slug": sp.slug,
        "logo_url": abs_url(sp.logo_url, base_url), "cover_url": abs_url(sp.cover_url, base_url), "banner_url": abs_url(sp.cover_url, base_url),
        "status": sp.status, "wilaya": sp.wilaya, "commission_bps": sp.commission_bps,
        "contact_email": sp.contact_email, "email": email,
        "phone": sp.phone, "phone_number": sp.phone,
        "address": sp.address, "address_line": sp.address,
        "city": sp.city, "country": sp.country or "DZ",
        "website": sp.website, "website_url": sp.website,
    }


def _unique_seller_slug(db, base, exclude_id=None):
    slug = slugify(base)
    cand = slug
    i = 2
    while True:
        q = select(SellerProfile.id).where(SellerProfile.slug == cand)
        if exclude_id:
            q = q.where(SellerProfile.id != exclude_id)
        if not db.scalar(q):
            return cand
        cand = f"{slug}-{i}"; i += 1


@router.get("/api/v1/seller/store")
def get_seller_store(request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    _store_seller_role(user)
    sp = user.seller_profile
    if not sp:
        raise AppError(404, "seller_profile_not_found", "No store profile yet — PUT /seller/store to create one")
    return store_out(sp, user, base_url=request.base_url)


@router.put("/api/v1/seller/store")
@router.patch("/api/v1/seller/store")
def upsert_seller_store(body: SellerStoreIn, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    # Self-service seller onboarding: a customer creating their first store
    # is upgraded to role=seller with a PENDING profile (admin approves
    # before anything can be published). Privileged roles unchanged.
    if user.role == "customer":
        user.role = "seller"
    else:
        _store_seller_role(user)
    data = body.model_dump(exclude_none=True)
    sp = user.seller_profile
    if sp:
        assert_not_suspended(sp, user)
    created = False
    # localized names: name/names dicts win, then flat name_* fields
    names = {}
    for src in (data.get("names"), data.get("name")):
        if isinstance(src, dict):
            names.update({k: v for k, v in src.items() if v not in (None, "")})
    for lang in ("en", "fr", "ar"):
        v = data.get(f"name_{lang}")
        if v:
            names[lang] = v
    store_name = data.get("store_name") or names.get("en") or (sp.store_name if sp else "") or user.full_name or user.email.split("@")[0]
    desc = {}
    if isinstance(data.get("description"), dict):
        desc.update({k: v for k, v in data["description"].items() if v not in (None, "")})
    elif isinstance(data.get("description"), str) and data["description"]:
        desc["en"] = data["description"]
    for lang in ("en", "fr", "ar"):
        v = data.get(f"description_{lang}")
        if v:
            desc[lang] = v
    if not sp:
        sp = SellerProfile(user_id=user.id, store_name=store_name, slug=_unique_seller_slug(db, data.get("slug") or store_name), status="pending")
        db.add(sp); db.flush()
        created = True
    if names or not (sp.names or {}):
        merged = dict(sp.names or {}); merged.update(names)
        sp.names = merged or {"en": store_name}
    sp.store_name = store_name
    if desc:
        merged_desc = dict(sp.description) if isinstance(sp.description, dict) else {}
        merged_desc.update(desc); sp.description = merged_desc
    if data.get("slug"):
        sp.slug = _unique_seller_slug(db, data["slug"], exclude_id=sp.id)
    sp.logo_url = data.get("logo_url", sp.logo_url)
    cover = data.get("cover_url") or data.get("banner_url")
    if cover:
        sp.cover_url = cover
    sp.contact_email = data.get("contact_email") or data.get("email") or sp.contact_email
    sp.phone = data.get("phone") or data.get("phone_number") or sp.phone
    sp.address = data.get("address") or data.get("address_line") or sp.address
    sp.city = data.get("city") or sp.city
    sp.country = data.get("country") or sp.country or "DZ"
    sp.website = data.get("website") or data.get("website_url") or sp.website
    if data.get("wilaya"):
        sp.wilaya = data["wilaya"]
    audit(db, user.id, "seller.store_created" if created else "seller.store_updated", "seller_profile", sp.id, {"slug": sp.slug}, client_ip(request))
    db.commit(); db.refresh(sp)
    out = store_out(sp, user, base_url=request.base_url)
    out["created"] = created
    return out


# --- Seller promotions (Coupon rows restricted to this seller) -------------

def _promo_type_in(raw):
    t = (raw or "").strip().lower()
    if t in ("fixed", "fixed_amount", "fixed-amount", "amount"):
        return "fixed"
    if t in ("percent", "percentage", "percent_discount"):
        return "percent"
    raise AppError(422, "validation_error", f"discount_type must be percent or fixed_amount, got {raw!r}")


def _promo_type_out(c: Coupon):
    return "fixed_amount" if c.discount_type == "fixed" else "percent"


def seller_promo_out(c: Coupon):
    return {
        "id": c.id, "kind": c.kind, "code": c.code, "title": c.title,
        "discount_type": _promo_type_out(c),
        "discount_bps": c.discount_bps, "discount_amount_minor": c.discount_amount_minor,
        "max_discount_minor": c.max_discount_minor,
        "min_order_minor": c.min_order_minor, "min_subtotal_minor": c.min_order_minor,
        "max_uses": c.max_uses, "usage_limit": c.max_uses, "used_count": c.used_count,
        "seller_id": c.seller_id, "first_order_only": bool(getattr(c, "first_order_only", False)),
        "starts_at": c.starts_at.isoformat() if c.starts_at else None,
        "ends_at": c.ends_at.isoformat() if c.ends_at else None,
        "expires_at": c.ends_at.isoformat() if c.ends_at else None,
        "is_active": bool(c.is_active),
        "created_at": c.created_at.isoformat() if c.created_at else None,
    }


def _apply_promo(db, coupon: Coupon, body: SellerPromotionIn, seller_id, creating=False):
    d = body.model_dump(exclude_none=True)
    if creating:
        if not d.get("code"):
            raise AppError(422, "validation_error", "code is required")
        coupon.code = d["code"].strip().upper()
        if db.scalar(select(Coupon).where(Coupon.code == coupon.code)):
            raise AppError(409, "code_taken", "Coupon code already exists")
        if not d.get("discount_type"):
            raise AppError(422, "validation_error", "discount_type is required")
        coupon.seller_id = seller_id
        coupon.kind = d.get("kind") if d.get("kind") in ("coupon", "promotion") else "coupon"
    elif d.get("code") and d["code"].strip().upper() != (coupon.code or ""):
        code = d["code"].strip().upper()
        if db.scalar(select(Coupon).where(Coupon.code == code, Coupon.id != coupon.id)):
            raise AppError(409, "code_taken", "Coupon code already exists")
        coupon.code = code
    if d.get("discount_type"):
        coupon.discount_type = _promo_type_in(d["discount_type"])
    if "title" in d:
        coupon.title = d["title"]
    if "discount_bps" in d:
        coupon.discount_bps = d["discount_bps"]
    if "discount_amount_minor" in d:
        coupon.discount_amount_minor = d["discount_amount_minor"]
    if "max_discount_minor" in d:
        coupon.max_discount_minor = d["max_discount_minor"]
    min_order = d.get("min_order_minor", d.get("min_subtotal_minor"))
    if min_order is not None:
        coupon.min_order_minor = min_order
    max_uses = d.get("max_uses", d.get("usage_limit"))
    if max_uses is not None:
        coupon.max_uses = max_uses
    if d.get("starts_at") is not None:
        coupon.starts_at = parse_dt(d["starts_at"])
    ends = d.get("ends_at", d.get("expires_at"))
    if ends is not None:
        coupon.ends_at = parse_dt(ends)
    if "is_active" in d:
        coupon.is_active = bool(d["is_active"])
    return coupon


@router.get("/api/v1/seller/promotions")
def list_seller_promotions(user: User = Depends(require_seller), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    page, limit = paginate_params(page, limit)
    q = select(Coupon).where(Coupon.seller_id == sp.id)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Coupon.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([seller_promo_out(c) for c in rows], total, page, limit)


@router.post("/api/v1/seller/promotions", status_code=201)
def create_seller_promotion(body: SellerPromotionIn, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    assert_not_suspended(sp, user)
    c = Coupon(kind="coupon", discount_type="percent")
    _apply_promo(db, c, body, sp.id, creating=True)
    db.add(c); db.flush()
    audit(db, user.id, "seller.promotion_created", "coupon", c.id, {"code": c.code}, client_ip(request))
    db.commit(); db.refresh(c)
    return seller_promo_out(c)


def _own_coupon(db, cid, seller_id):
    c = db.get(Coupon, cid)
    if not c:
        raise AppError(404, "promotion_not_found", "Promotion not found")
    if c.seller_id != seller_id:
        raise AppError(403, "forbidden", "Promotion belongs to another seller")
    return c


@router.patch("/api/v1/seller/promotions/{promo_id}")
@router.put("/api/v1/seller/promotions/{promo_id}")
def update_seller_promotion(promo_id: int, body: SellerPromotionIn, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    assert_not_suspended(sp, user)
    c = _own_coupon(db, promo_id, sp.id)
    _apply_promo(db, c, body, sp.id)
    audit(db, user.id, "seller.promotion_updated", "coupon", c.id, {"code": c.code}, client_ip(request))
    db.commit(); db.refresh(c)
    return seller_promo_out(c)


@router.delete("/api/v1/seller/promotions/{promo_id}")
def delete_seller_promotion(promo_id: int, request: Request, user: User = Depends(require_seller), db: Session = Depends(get_db)):
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    assert_not_suspended(sp, user)
    c = _own_coupon(db, promo_id, sp.id)
    audit(db, user.id, "seller.promotion_deleted", "coupon", c.id, {"code": c.code}, client_ip(request))
    db.delete(c); db.commit()
    return {"ok": True}


# --- Seller reviews ---------------------------------------------------------

@router.get("/api/v1/seller/reviews")
def list_seller_reviews(user: User = Depends(require_seller), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.routers.misc import review_out
    sp = seller_profile(user) if user.role == "seller" else user.seller_profile
    if not sp:
        raise AppError(403, "seller_profile_required", "Seller profile required")
    page, limit = paginate_params(page, limit)
    q = (select(Review).join(Product, Product.id == Review.product_id)
         .where((Review.seller_id == sp.id) | (Product.seller_id == sp.id)))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Review.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([review_out(r, db) for r in rows], total, page, limit)
