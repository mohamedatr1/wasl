from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy import select, func
from sqlalchemy.orm import Session, selectinload
from app.database import get_db
from app.deps import get_current_user, get_optional_user, client_ip
from app.errors import AppError
from app.helpers import paged, paginate_params, product_out, address_out, audit, abs_url, as_utc
from app.models import User, Address, WishlistItem, Product, PriceAlert, StockAlert, Review, ReviewHelpful, ReviewReport, OrderItem, Order, Notification, NotificationPreference, DeviceToken
from app.schemas import AddressIn, WishlistIn, PriceAlertIn, StockAlertIn, CompareIn, ReviewIn, ReportIn, NotificationPrefsIn, DeviceIn

router = APIRouter(tags=["misc"])


# Addresses
@router.get("/api/v1/users/me/addresses")
def list_addresses(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(Address).where(Address.user_id == user.id).order_by(Address.is_default.desc(), Address.id)).all()
    return [address_out(a) for a in rows]


@router.post("/api/v1/users/me/addresses", status_code=201)
def create_address(body: AddressIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    a = Address(user_id=user.id, **body.model_dump())
    if a.is_default:
        for ex in db.scalars(select(Address).where(Address.user_id == user.id, Address.is_default == True)).all():
            ex.is_default = False
    db.add(a); db.commit(); db.refresh(a)
    return address_out(a)


@router.put("/api/v1/users/me/addresses/{addr_id}")
def update_address(addr_id: int, body: AddressIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    a = db.get(Address, addr_id)
    if not a or a.user_id != user.id:
        raise AppError(404, "address_not_found", "Address not found")
    for k, v in body.model_dump().items():
        setattr(a, k, v)
    if a.is_default:
        for ex in db.scalars(select(Address).where(Address.user_id == user.id, Address.is_default == True, Address.id != a.id)).all():
            ex.is_default = False
    db.commit(); db.refresh(a)
    return address_out(a)


@router.delete("/api/v1/users/me/addresses/{addr_id}")
def delete_address(addr_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    a = db.get(Address, addr_id)
    if not a or a.user_id != user.id:
        raise AppError(404, "address_not_found", "Address not found")
    db.delete(a); db.commit()
    return {"ok": True}


# Wishlist
@router.get("/api/v1/wishlist")
def get_wishlist(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(WishlistItem).where(WishlistItem.user_id == user.id).order_by(WishlistItem.created_at.desc())).all()
    items = []
    for w in rows:
        p = db.scalar(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller), selectinload(Product.category), selectinload(Product.brand)).where(Product.id == w.product_id))
        items.append({"id": w.id, "product_id": w.product_id, "product": product_out(p, db) if p else None})
    return {"items": items, "total": len(items)}


@router.post("/api/v1/wishlist/items", status_code=201)
def add_wishlist(body: WishlistIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    p = db.get(Product, body.product_id)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    ex = db.scalar(select(WishlistItem).where(WishlistItem.user_id == user.id, WishlistItem.product_id == body.product_id))
    if not ex:
        ex = WishlistItem(user_id=user.id, product_id=body.product_id)
        db.add(ex); db.commit(); db.refresh(ex)
        from app.ranking import bump_history_version
        bump_history_version()
    return {"id": ex.id, "product_id": ex.product_id}


@router.delete("/api/v1/wishlist/items/{product_id}")
def remove_wishlist(product_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    ex = db.scalar(select(WishlistItem).where(WishlistItem.user_id == user.id, WishlistItem.product_id == product_id))
    if ex:
        db.delete(ex); db.commit()
        from app.ranking import bump_history_version
        bump_history_version()
    return {"ok": True}


# Alerts
@router.post("/api/v1/alerts/price", status_code=201)
def price_alert(body: PriceAlertIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    p = db.get(Product, body.product_id)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    ex = db.scalar(select(PriceAlert).where(PriceAlert.user_id == user.id, PriceAlert.product_id == body.product_id, PriceAlert.variant_id == body.variant_id))
    if ex:
        ex.target_price_minor = body.target_price_minor; ex.is_active = True
    else:
        ex = PriceAlert(user_id=user.id, **body.model_dump()); db.add(ex)
    db.commit(); db.refresh(ex)
    return {"id": ex.id, "product_id": ex.product_id, "variant_id": ex.variant_id, "target_price_minor": ex.target_price_minor, "is_active": bool(ex.is_active)}


@router.post("/api/v1/alerts/stock", status_code=201)
def stock_alert(body: StockAlertIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    p = db.get(Product, body.product_id)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    ex = db.scalar(select(StockAlert).where(StockAlert.user_id == user.id, StockAlert.product_id == body.product_id, StockAlert.variant_id == body.variant_id))
    if not ex:
        ex = StockAlert(user_id=user.id, **body.model_dump()); db.add(ex); db.commit(); db.refresh(ex)
    return {"id": ex.id, "product_id": ex.product_id, "variant_id": ex.variant_id, "is_active": bool(ex.is_active)}


@router.get("/api/v1/alerts")
def list_alerts(user: User = Depends(get_current_user), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    """Merged price+stock alerts for the mobile Alerts screen (owner-only)."""
    page, limit = paginate_params(page, limit)
    items = []
    for a in db.scalars(select(PriceAlert).where(PriceAlert.user_id == user.id)).all():
        items.append({"id": a.id, "kind": "price", "product_id": a.product_id, "variant_id": a.variant_id, "target_price_minor": a.target_price_minor, "is_active": bool(a.is_active), "notified_at": a.notified_at.isoformat() if a.notified_at else None, "created_at": a.created_at.isoformat() if a.created_at else None})
    for a in db.scalars(select(StockAlert).where(StockAlert.user_id == user.id)).all():
        items.append({"id": a.id, "kind": "stock", "product_id": a.product_id, "variant_id": a.variant_id, "target_price_minor": None, "is_active": bool(a.is_active), "notified_at": a.notified_at.isoformat() if a.notified_at else None, "created_at": a.created_at.isoformat() if a.created_at else None})
    items.sort(key=lambda x: x["created_at"] or "", reverse=True)
    total = len(items)
    return paged(items[(page - 1) * limit:(page - 1) * limit + limit], total, page, limit)


@router.delete("/api/v1/alerts/{alert_id}")
def delete_alert(alert_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db), kind: str = Query(default=None)):
    tables = []
    if kind == "price":
        tables = [PriceAlert]
    elif kind == "stock":
        tables = [StockAlert]
    else:
        tables = [PriceAlert, StockAlert]
    for model in tables:
        a = db.get(model, alert_id)
        if a and a.user_id == user.id:
            db.delete(a); db.commit()
            return {"ok": True, "kind": "price" if model is PriceAlert else "stock"}
    raise AppError(404, "alert_not_found", "Alert not found")


# Compare
@router.post("/api/v1/compare")
def compare(body: CompareIn, db: Session = Depends(get_db)):
    ids = list(dict.fromkeys(body.product_ids))[:10]
    rows = db.scalars(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller), selectinload(Product.category), selectinload(Product.brand)).where(Product.id.in_(ids), Product.status == "published")).unique().all()
    by_id = {p.id: p for p in rows}
    return {"items": [product_out(by_id[i], db) for i in ids if i in by_id]}


# Reviews
def review_out(r, db, mode="public"):
    """PII-safe serializers: public/seller = display name only (no email/user_id);
    admin = internal DTO with author identity for moderation."""
    u = db.get(User, r.user_id)
    p = db.get(Product, r.product_id) if r.product_id else None
    status = getattr(r, "status", None) or "pending"
    display_name = u.full_name if u else None
    out = {
        "id": r.id, "order_item_id": r.order_item_id, "product_id": r.product_id, "seller_id": r.seller_id,
        "rating": r.rating, "body": r.body, "comment": r.body,
        "helpful_count": r.helpful_count, "report_count": r.report_count,
        "status": status, "moderation_status": status, "is_visible": status == "approved",
        "user": {"full_name": display_name, "name": display_name} if u else None,
        "author_name": display_name, "customer_name": display_name,
        "product": {"id": p.id, "title": p.title or {}, "slug": p.slug} if p else None,
        "product_title": (p.title or {}) if p else {},
        "created_at": r.created_at.isoformat() if r.created_at else None,
    }
    if mode == "admin":
        out["user_id"] = r.user_id
        out["user"] = {"id": u.id, "full_name": u.full_name, "name": u.full_name, "email": u.email} if u else None
        out["user_email"] = u.email if u else None
    return out


@router.get("/api/v1/products/{product_id}/reviews")
def list_reviews(product_id: int, db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.models import SellerProfile
    page, limit = paginate_params(page, limit)
    q = (select(Review)
         .join(Product, Product.id == Review.product_id)
         .join(SellerProfile, SellerProfile.id == Product.seller_id)
         .where(Review.product_id == product_id, Review.status == "approved", Product.status == "published", SellerProfile.status == "approved"))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Review.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([review_out(r, db) for r in rows], total, page, limit)


@router.post("/api/v1/reviews", status_code=201)
def create_review(body: ReviewIn, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    item = db.get(OrderItem, body.order_item_id)
    if not item:
        raise AppError(404, "order_item_not_found", "Order item not found")
    order = db.get(Order, item.order_id)
    if not order or order.user_id != user.id:
        raise AppError(403, "forbidden", "Order item does not belong to you")
    if order.status != "delivered":
        raise AppError(400, "verified_purchase_required", "Reviews require a delivered order (verified purchase)")
    if db.scalar(select(Review).where(Review.order_item_id == item.id)):
        raise AppError(409, "review_exists", "Review already exists for this item")
    # New reviews await moderation (status defaults to pending); product rating
    # aggregates only count approved reviews (see services.apply_review_status).
    r = Review(user_id=user.id, order_item_id=item.id, product_id=item.product_id, seller_id=item.seller_id, rating=body.rating, body=body.body, status="pending")
    db.add(r)
    audit(db, user.id, "review.created", "review", None, {"product_id": item.product_id}, client_ip(request))
    db.commit(); db.refresh(r)
    return review_out(r, db)


@router.post("/api/v1/reviews/{review_id}/helpful")
def helpful(review_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    r = db.get(Review, review_id)
    if not r or (getattr(r, "status", None) or "pending") != "approved":
        raise AppError(404, "review_not_found", "Review not found")
    ex = db.scalar(select(ReviewHelpful).where(ReviewHelpful.review_id == review_id, ReviewHelpful.user_id == user.id))
    if ex:
        db.delete(ex); r.helpful_count = max(0, r.helpful_count - 1)
    else:
        db.add(ReviewHelpful(review_id=review_id, user_id=user.id)); r.helpful_count += 1
    db.commit(); db.refresh(r)
    return review_out(r, db)


@router.post("/api/v1/reviews/{review_id}/report", status_code=201)
def report_review(review_id: int, body: ReportIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    r = db.get(Review, review_id)
    if not r or (getattr(r, "status", None) or "pending") != "approved":
        raise AppError(404, "review_not_found", "Review not found")
    rep = ReviewReport(review_id=review_id, user_id=user.id, reason=body.reason)
    db.add(rep); r.report_count += 1
    db.commit()
    return {"id": rep.id, "review_id": review_id, "reason": body.reason}


# Notifications
@router.get("/api/v1/notifications")
def list_notifications(user: User = Depends(get_current_user), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20), unread_only: bool = Query(default=False)):
    page, limit = paginate_params(page, limit)
    q = select(Notification).where(Notification.user_id == user.id)
    if unread_only:
        q = q.where(Notification.is_read == False)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Notification.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([{"id": n.id, "title": n.title, "body": n.body, "type": n.type, "payload": n.payload, "is_read": bool(n.is_read), "created_at": n.created_at.isoformat() if n.created_at else None} for n in rows], total, page, limit)


@router.patch("/api/v1/notifications/{notif_id}/read")
def read_notification(notif_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    n = db.get(Notification, notif_id)
    if not n or n.user_id != user.id:
        raise AppError(404, "notification_not_found", "Notification not found")
    n.is_read = True; db.commit()
    return {"id": n.id, "is_read": True}


def prefs_out(p):
    return {"user_id": p.user_id, "email_enabled": bool(p.email_enabled), "push_enabled": bool(p.push_enabled), "sms_enabled": bool(p.sms_enabled), "price_alerts": bool(p.price_alerts), "stock_alerts": bool(p.stock_alerts), "order_updates": bool(p.order_updates), "marketing": bool(p.marketing)}


@router.get("/api/v1/notifications/preferences")
def get_prefs(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    p = db.scalar(select(NotificationPreference).where(NotificationPreference.user_id == user.id))
    if not p:
        p = NotificationPreference(user_id=user.id); db.add(p); db.commit(); db.refresh(p)
    return prefs_out(p)


@router.put("/api/v1/notifications/preferences")
def put_prefs(body: NotificationPrefsIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    p = db.scalar(select(NotificationPreference).where(NotificationPreference.user_id == user.id))
    if not p:
        p = NotificationPreference(user_id=user.id); db.add(p)
    for k, v in body.model_dump(exclude_none=True).items():
        setattr(p, k, v)
    db.commit(); db.refresh(p)
    return prefs_out(p)


# Push device tokens
def _device_out(d):
    return {"id": d.id, "user_id": d.user_id, "token": d.token, "platform": d.platform, "created_at": d.created_at.isoformat() if d.created_at else None}


@router.get("/api/v1/users/me/devices")
def list_devices(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.scalars(select(DeviceToken).where(DeviceToken.user_id == user.id).order_by(DeviceToken.id)).all()
    return {"items": [_device_out(d) for d in rows], "total": len(rows)}


@router.post("/api/v1/users/me/devices", status_code=201)
def register_device(body: DeviceIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    token = body.token.strip()
    if not token:
        raise AppError(422, "validation_error", "token is required")
    d = db.scalar(select(DeviceToken).where(DeviceToken.user_id == user.id, DeviceToken.token == token))
    if d:
        if body.platform:
            d.platform = body.platform
    else:
        d = DeviceToken(user_id=user.id, token=token, platform=body.platform)
        db.add(d)
    db.commit(); db.refresh(d)
    return _device_out(d)


@router.delete("/api/v1/users/me/devices")
def unregister_device(body: DeviceIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    token = (body.token or "").strip()
    d = db.scalar(select(DeviceToken).where(DeviceToken.user_id == user.id, DeviceToken.token == token)) if token else None
    if d:
        db.delete(d); db.commit()
    return {"ok": True}


@router.delete("/api/v1/users/me/devices/{token}")
def unregister_device_by_token(token: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    d = db.scalar(select(DeviceToken).where(DeviceToken.user_id == user.id, DeviceToken.token == token))
    if d:
        db.delete(d); db.commit()
    return {"ok": True}


# --- Store follows + available coupons ---------------------------------------

@router.post("/api/v1/sellers/{seller_id}/follow", status_code=201)
def follow_seller(seller_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    from app.models import Follow, SellerProfile
    sp = db.get(SellerProfile, seller_id)
    if not sp or sp.status != "approved":
        raise AppError(404, "seller_not_found", "Store not found")
    if sp.user_id == user.id:
        raise AppError(400, "cannot_follow_own_store", "You cannot follow your own store")
    existing = db.scalar(select(Follow).where(Follow.follower_id == user.id, Follow.seller_profile_id == sp.id))
    if not existing:
        db.add(Follow(follower_id=user.id, seller_profile_id=sp.id))
        db.commit()
    count = db.scalar(select(func.count(Follow.id)).where(Follow.seller_profile_id == sp.id)) or 0
    return {"following": True, "follower_count": count}


@router.delete("/api/v1/sellers/{seller_id}/follow")
def unfollow_seller(seller_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    from app.models import Follow
    row = db.scalar(select(Follow).where(Follow.follower_id == user.id, Follow.seller_profile_id == seller_id))
    if row:
        db.delete(row)
        db.commit()
    count = db.scalar(select(func.count(Follow.id)).where(Follow.seller_profile_id == seller_id)) or 0
    return {"following": False, "follower_count": count}


@router.get("/api/v1/me/follows")
def my_follows(request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    from app.models import Follow, SellerProfile
    rows = db.scalars(
        select(SellerProfile).join(Follow, Follow.seller_profile_id == SellerProfile.id)
        .where(Follow.follower_id == user.id, SellerProfile.status == "approved")
        .order_by(Follow.created_at.desc())
    ).all()
    items = []
    for sp in rows:
        cnt = db.scalar(select(func.count(Product.id)).where(Product.seller_id == sp.id, Product.status == "published")) or 0
        items.append({
            "id": sp.id, "store_name": sp.store_name, "slug": sp.slug,
            "logo_url": abs_url(sp.logo_url, str(request.base_url)), "wilaya": sp.wilaya,
            "product_count": cnt,
        })
    return {"items": items}


@router.get("/api/v1/coupons/available")
def available_coupons(request: Request, db: Session = Depends(get_db), user: User = Depends(get_optional_user)):
    from app.models import Coupon, Order
    from app.services import now_utc as _now
    now = _now()
    q = select(Coupon).where(Coupon.is_active == True)
    if user:
        has_prior = db.scalar(select(Order.id).where(Order.user_id == user.id, Order.status != "cancelled")) is not None
        if has_prior:
            q = q.where(Coupon.first_order_only == False)
    rows = db.scalars(q.order_by(Coupon.code)).all()
    items = []
    for c in rows:
        end = c.ends_at
        if end and as_utc(end) < now:
            continue
        if c.max_uses is not None and c.max_uses > 0 and (c.used_count or 0) >= c.max_uses:
            continue
        items.append({
            "code": c.code,
            "kind": c.kind,
            "discount_type": c.discount_type,
            "percent": (c.discount_bps / 100) if c.discount_bps is not None else None,
            "value_minor": c.discount_amount_minor,
            "min_order_minor": c.min_order_minor,
            "first_order_only": bool(getattr(c, "first_order_only", False)),
            "expires_at": end.isoformat() if end else None,
        })
    return {"items": items}
