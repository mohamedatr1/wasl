import re

from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy import select, func
from sqlalchemy.orm import Session, selectinload
from app.database import get_db
from app.deps import require_roles, get_current_user, client_ip
from app.errors import AppError
from app.helpers import paged, paginate_params, user_out, product_out, audit, slugify, parse_dt, notify
from app.models import User, SellerProfile, Product, Category, Brand, Banner, Collection, CollectionItem, Coupon, AuditLog, Order, Review, DeliveryZone, PlatformSetting, Refund, Payment, ShipmentEvent, Payout
from app.schemas import CategoryIn, BrandIn, BrandPatchIn, BannerIn, CollectionIn, PromotionIn, SellerStatusIn, ProductModerateIn, UserPatchIn, ReviewModerateIn, SellerAdminPatchIn, PayoutMarkPaidIn, PayoutRejectIn
from app.services import get_effective_settings, apply_review_status, normalize_order_status_filter, validate_transition, now_utc
from app.home_cache import invalidate_home_cache
router = APIRouter(tags=["admin"])
admin_dep = require_roles("admin", "super_admin")


@router.get("/api/v1/admin/users")
def list_users(user: User = Depends(admin_dep), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20), role: str = Query(default=None), search: str = Query(default=None)):
    page, limit = paginate_params(page, limit)
    q = select(User)
    if role:
        q = q.where(User.role == role)
    if search:
        q = q.where(User.email.ilike(f"%{search}%"))
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(User.id).offset((page - 1) * limit).limit(limit)).all()
    return paged([user_out(u) for u in rows], total, page, limit)


@router.patch("/api/v1/admin/users/{uid}")
def patch_user(uid: int, body: UserPatchIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    u = db.get(User, uid)
    if not u:
        raise AppError(404, "user_not_found", "User not found")
    actor_is_super = user.role == "super_admin"
    if body.role is not None:
        if body.role not in ("customer", "seller", "admin", "super_admin"):
            raise AppError(422, "validation_error", "Invalid role")
        if user.id == u.id:
            raise AppError(403, "self_role_change_forbidden", "You cannot change your own role")
        # Only super_admin may grant/revoke admin|super_admin or modify admins/super_admins
        if body.role in ("admin", "super_admin") and not actor_is_super:
            raise AppError(403, "forbidden", "Only a super_admin may grant admin/super_admin roles")
        if u.role in ("admin", "super_admin") and not actor_is_super:
            raise AppError(403, "forbidden", "Only a super_admin may change the role of an admin/super_admin")
        # protect the last active super_admin
        if u.role == "super_admin" and u.is_active and body.role != "super_admin":
            others = db.scalar(select(func.count()).select_from(select(User).where(User.role == "super_admin", User.is_active == True, User.id != u.id).subquery())) or 0
            if others == 0:
                raise AppError(409, "last_super_admin", "Cannot demote the last active super_admin")
    if body.is_active is not None:
        if user.id == u.id and body.is_active is False:
            raise AppError(403, "self_deactivate_forbidden", "You cannot deactivate your own account")
        if u.role == "super_admin" and u.is_active and body.is_active is False:
            if not actor_is_super:
                raise AppError(403, "forbidden", "Only a super_admin may deactivate a super_admin")
            others = db.scalar(select(func.count()).select_from(select(User).where(User.role == "super_admin", User.is_active == True, User.id != u.id).subquery())) or 0
            if others == 0:
                raise AppError(409, "last_super_admin", "Cannot deactivate the last active super_admin")
    old_role, old_active = u.role, u.is_active
    if body.role is not None:
        u.role = body.role
    if body.is_active is not None:
        u.is_active = body.is_active
    if body.full_name is not None:
        u.full_name = body.full_name
    audit(db, user.id, "admin.user_updated", "user", u.id, {"from_role": old_role, "to_role": u.role, "from_is_active": old_active, "to_is_active": u.is_active, **body.model_dump(exclude_none=True)}, client_ip(request))
    db.commit(); db.refresh(u)
    invalidate_home_cache()
    return user_out(u)


@router.post("/api/v1/admin/users/{uid}/seller-profile", status_code=201)
def create_seller_profile(uid: int, body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    u = db.get(User, uid)
    if not u:
        raise AppError(404, "user_not_found", "User not found")
    if u.role in ("admin", "super_admin"):
        raise AppError(409, "admin_user_not_seller", "Admin/super_admin users cannot be converted to sellers")
    if u.seller_profile:
        raise AppError(409, "seller_exists", "Seller profile already exists")
    store = body.get("store_name") or body.get("name") or u.full_name or u.email
    slugbase = body.get("slug") or slugify(store)
    slug = slugbase; i = 2
    while db.scalar(select(SellerProfile).where(SellerProfile.slug == slug)):
        slug = f"{slugbase}-{i}"; i += 1
    sp = SellerProfile(user_id=u.id, store_name=store, slug=slug, description=body.get("description"), logo_url=body.get("logo_url"), cover_url=body.get("cover_url"), status=body.get("status", "pending") if body.get("status") in ("pending", "approved", "suspended") else "pending", wilaya=body.get("wilaya"))
    u.role = "seller"
    db.add(sp)
    audit(db, user.id, "admin.seller_created", "seller", None, {"user_id": u.id, "slug": slug}, client_ip(request))
    db.commit(); db.refresh(sp)
    invalidate_home_cache()
    return {"id": sp.id, "user_id": sp.user_id, "store_name": sp.store_name, "slug": sp.slug, "status": sp.status}


@router.get("/api/v1/admin/sellers")
def list_sellers(user: User = Depends(admin_dep), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(SellerProfile)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(SellerProfile.id).offset((page - 1) * limit).limit(limit)).all()
    return paged([{"id": s.id, "user_id": s.user_id, "store_name": s.store_name, "slug": s.slug, "status": s.status, "logo_url": s.logo_url, "cover_url": s.cover_url, "wilaya": s.wilaya} for s in rows], total, page, limit)


@router.patch("/api/v1/admin/sellers/{sid}")
def patch_seller(sid: int, body: SellerStatusIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    s = db.get(SellerProfile, sid)
    if not s:
        raise AppError(404, "seller_not_found", "Seller not found")
    data = body.model_dump(exclude_unset=True)
    if "status" in data and data["status"] not in ("pending", "approved", "suspended"):
        raise AppError(422, "validation_error", "Invalid seller status")
    for k, v in data.items():
        if hasattr(s, k):
            setattr(s, k, v)
    audit(db, user.id, "admin.seller_status", "seller", s.id, {"fields": sorted(data.keys())}, client_ip(request))
    db.commit(); db.refresh(s)
    invalidate_home_cache()
    from app.routers.seller import store_out as _seller_store_out
    return _seller_store_out(s, base_url=str(request.base_url))


@router.post("/api/v1/admin/sellers/{sid}/approve")
def approve_seller(sid: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    s = db.get(SellerProfile, sid)
    if not s:
        raise AppError(404, "seller_not_found", "Seller not found")
    s.status = "approved"
    audit(db, user.id, "admin.seller_approved", "seller", s.id, {}, client_ip(request))
    db.commit()
    invalidate_home_cache()
    return {"id": s.id, "status": s.status}


@router.post("/api/v1/admin/sellers/{sid}/suspend")
def suspend_seller(sid: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    s = db.get(SellerProfile, sid)
    if not s:
        raise AppError(404, "seller_not_found", "Seller not found")
    s.status = "suspended"
    audit(db, user.id, "admin.seller_suspended", "seller", s.id, {}, client_ip(request))
    db.commit()
    invalidate_home_cache()
    return {"id": s.id, "status": s.status}


@router.get("/api/v1/admin/products")
def admin_products(user: User = Depends(admin_dep), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller), selectinload(Product.category), selectinload(Product.brand))
    if status:
        q = q.where(Product.status == status)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Product.created_at.desc()).offset((page - 1) * limit).limit(limit)).unique().all()
    return paged([product_out(p, db) for p in rows], total, page, limit)


@router.patch("/api/v1/admin/products/{pid}")
def moderate_product(pid: int, body: ProductModerateIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    p = db.get(Product, pid)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    if body.status not in ("draft", "published", "moderation", "suspended"):
        raise AppError(422, "validation_error", "Invalid product status")
    p.status = body.status
    if body.is_featured is not None:
        p.is_featured = body.is_featured
    audit(db, user.id, "admin.product_moderated", "product", p.id, {"status": body.status, "is_featured": p.is_featured}, client_ip(request))
    invalidate_home_cache()
    from app.ranking import invalidate_tfidf
    invalidate_tfidf()
    db.commit()
    p2 = db.scalar(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller)).where(Product.id == p.id))
    return product_out(p2, db)


# Categories CRUD
def cat_out(c):
    return {"id": c.id, "parent_id": c.parent_id, "slug": c.slug, "names": c.names, "image_url": c.image_url, "sort_order": c.sort_order, "is_active": bool(c.is_active)}


@router.get("/api/v1/admin/categories")
def admin_categories(user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    rows = db.scalars(select(Category).order_by(Category.sort_order, Category.id)).all()
    return {"items": [cat_out(c) for c in rows], "total": len(rows)}


@router.post("/api/v1/admin/categories", status_code=201)
def create_category(body: CategoryIn, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    if not body.slug or body.names is None:
        raise AppError(422, "validation_error", "slug and names are required")
    if db.scalar(select(Category).where(Category.slug == body.slug)):
        raise AppError(409, "slug_taken", "Category slug exists")
    c = Category(**body.model_dump()); db.add(c); db.commit(); db.refresh(c)
    invalidate_home_cache()
    return cat_out(c)


@router.put("/api/v1/admin/categories/{cid}")
@router.patch("/api/v1/admin/categories/{cid}")
def update_category(cid: int, body: CategoryIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    c = db.get(Category, cid)
    if not c:
        raise AppError(404, "category_not_found", "Category not found")
    partial = request.method == "PATCH"
    d = body.model_dump(exclude_unset=partial)
    if not partial and (not d.get("slug") or d.get("names") is None):
        raise AppError(422, "validation_error", "slug and names are required for PUT")
    if d.get("slug") and d["slug"] != c.slug and db.scalar(select(Category).where(Category.slug == d["slug"], Category.id != c.id)):
        raise AppError(409, "slug_taken", "Category slug exists")
    for k, v in d.items():
        setattr(c, k, v)
    db.commit(); db.refresh(c); invalidate_home_cache(); return cat_out(c)


@router.delete("/api/v1/admin/categories/{cid}")
def delete_category(cid: int, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    c = db.get(Category, cid)
    if not c:
        raise AppError(404, "category_not_found", "Category not found")
    products_n = db.scalar(select(func.count()).select_from(select(Product).where(Product.category_id == c.id).subquery())) or 0
    children_n = db.scalar(select(func.count()).select_from(select(Category).where(Category.parent_id == c.id).subquery())) or 0
    if products_n or children_n:
        raise AppError(409, "category_in_use", "Category has products or subcategories and cannot be deleted", {"products": int(products_n), "children": int(children_n)})
    db.delete(c); db.commit(); invalidate_home_cache(); return {"ok": True}


# Brands CRUD (admin)
def brand_out(b):
    return {"id": b.id, "name": b.name, "slug": b.slug, "logo_url": b.logo_url, "is_active": bool(b.is_active)}


@router.get("/api/v1/admin/brands")
def admin_brands_list(user: User = Depends(admin_dep), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.schemas import BrandIn as _BI  # noqa: F401 (kept for parity)
    page, limit = paginate_params(page, limit)
    q = select(Brand)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Brand.name).offset((page - 1) * limit).limit(limit)).all()
    return paged([brand_out(b) for b in rows], total, page, limit)


@router.post("/api/v1/admin/brands", status_code=201)
def create_brand(body: BrandIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    if db.scalar(select(Brand).where(Brand.slug == body.slug)):
        raise AppError(409, "slug_taken", "Brand slug exists")
    b = Brand(**body.model_dump()); db.add(b); db.flush()
    audit(db, user.id, "admin.brand_created", "brand", b.id, {"slug": b.slug}, client_ip(request))
    db.commit(); db.refresh(b)
    invalidate_home_cache()
    return brand_out(b)


@router.patch("/api/v1/admin/brands/{bid}")
@router.put("/api/v1/admin/brands/{bid}")
def update_brand(bid: int, body: BrandPatchIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    b = db.get(Brand, bid)
    if not b:
        raise AppError(404, "brand_not_found", "Brand not found")
    d = body.model_dump(exclude_unset=True)
    if d.get("slug") and d["slug"] != b.slug and db.scalar(select(Brand).where(Brand.slug == d["slug"], Brand.id != b.id)):
        raise AppError(409, "slug_taken", "Brand slug exists")
    for k, v in d.items():
        setattr(b, k, v)
    audit(db, user.id, "admin.brand_updated", "brand", b.id, d, client_ip(request))
    db.commit(); db.refresh(b)
    invalidate_home_cache()
    return brand_out(b)


@router.delete("/api/v1/admin/brands/{bid}")
def delete_brand(bid: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    b = db.get(Brand, bid)
    if not b:
        raise AppError(404, "brand_not_found", "Brand not found")
    products_n = db.scalar(select(func.count()).select_from(select(Product).where(Product.brand_id == b.id).subquery())) or 0
    if products_n:
        raise AppError(409, "brand_in_use", "Brand has products and cannot be deleted", {"products": int(products_n)})
    audit(db, user.id, "admin.brand_deleted", "brand", b.id, {"slug": b.slug}, client_ip(request))
    db.delete(b); db.commit(); invalidate_home_cache(); return {"ok": True}


# Banners
def banner_out(b):
    return {"id": b.id, "title": b.title, "image_url": b.image_url, "link_url": b.link_url, "sort_order": b.sort_order, "is_active": bool(b.is_active), "starts_at": b.starts_at.isoformat() if b.starts_at else None, "ends_at": b.ends_at.isoformat() if b.ends_at else None}


@router.get("/api/v1/admin/banners")
def admin_banners(user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    rows = db.scalars(select(Banner).order_by(Banner.sort_order)).all()
    return {"items": [banner_out(b) for b in rows], "total": len(rows)}


@router.post("/api/v1/admin/banners", status_code=201)
def create_banner(body: BannerIn, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    if not body.image_url:
        raise AppError(422, "validation_error", "image_url is required")
    d = body.model_dump(); d["starts_at"] = parse_dt(d.get("starts_at")); d["ends_at"] = parse_dt(d.get("ends_at"))
    b = Banner(**d); db.add(b); invalidate_home_cache(); db.commit(); db.refresh(b); return banner_out(b)


@router.put("/api/v1/admin/banners/{bid}")
@router.patch("/api/v1/admin/banners/{bid}")
def update_banner(bid: int, body: BannerIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    b = db.get(Banner, bid)
    if not b:
        raise AppError(404, "banner_not_found", "Banner not found")
    partial = request.method == "PATCH"
    d = body.model_dump(exclude_unset=partial)
    if not partial and not d.get("image_url"):
        raise AppError(422, "validation_error", "image_url is required for PUT")
    for k, v in d.items():
        if k in ("starts_at", "ends_at"):
            v = parse_dt(v)
        setattr(b, k, v)
    invalidate_home_cache()
    db.commit(); db.refresh(b); return banner_out(b)


@router.delete("/api/v1/admin/banners/{bid}")
def delete_banner(bid: int, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    b = db.get(Banner, bid)
    if not b:
        raise AppError(404, "banner_not_found", "Banner not found")
    db.delete(b); invalidate_home_cache(); db.commit(); return {"ok": True}


# Collections
def coll_out(c):
    return {"id": c.id, "slug": c.slug, "title": c.title, "description": c.description, "image_url": c.image_url, "is_active": bool(c.is_active), "sort_order": c.sort_order, "product_ids": [i.product_id for i in c.items]}


@router.get("/api/v1/admin/collections")
def admin_collections(user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    rows = db.scalars(select(Collection).order_by(Collection.sort_order)).all()
    return {"items": [coll_out(c) for c in rows], "total": len(rows)}


@router.post("/api/v1/admin/collections", status_code=201)
def create_collection(body: CollectionIn, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    if not body.slug or body.title is None:
        raise AppError(422, "validation_error", "slug and title are required")
    if db.scalar(select(Collection).where(Collection.slug == body.slug)):
        raise AppError(409, "slug_taken", "Collection slug exists")
    d = body.model_dump(); pids = d.pop("product_ids")
    c = Collection(**d); db.add(c); db.flush()
    for idx, pid in enumerate(pids):
        db.add(CollectionItem(collection_id=c.id, product_id=pid, sort_order=idx))
    invalidate_home_cache()
    db.commit(); db.refresh(c); return coll_out(c)


@router.put("/api/v1/admin/collections/{cid}")
@router.patch("/api/v1/admin/collections/{cid}")
def update_collection(cid: int, body: CollectionIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    c = db.get(Collection, cid)
    if not c:
        raise AppError(404, "collection_not_found", "Collection not found")
    partial = request.method == "PATCH"
    d = body.model_dump(exclude_unset=partial)
    if not partial and (not d.get("slug") or d.get("title") is None):
        raise AppError(422, "validation_error", "slug and title are required for PUT")
    pids = d.pop("product_ids", None)
    if d.get("slug") and d["slug"] != c.slug and db.scalar(select(Collection).where(Collection.slug == d["slug"], Collection.id != c.id)):
        raise AppError(409, "slug_taken", "Collection slug exists")
    for k, v in d.items():
        setattr(c, k, v)
    if pids is not None:
        for old in list(c.items):
            db.delete(old)
        db.flush()
        for idx, pid in enumerate(pids):
            db.add(CollectionItem(collection_id=c.id, product_id=pid, sort_order=idx))
    invalidate_home_cache()
    db.commit(); db.refresh(c); return coll_out(c)


@router.delete("/api/v1/admin/collections/{cid}")
def delete_collection(cid: int, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    c = db.get(Collection, cid)
    if not c:
        raise AppError(404, "collection_not_found", "Collection not found")
    db.delete(c); invalidate_home_cache(); db.commit(); return {"ok": True}


# Promotions / coupons
def promo_out(c):
    return {"id": c.id, "kind": c.kind, "code": c.code, "title": c.title, "discount_type": c.discount_type, "discount_amount_minor": c.discount_amount_minor, "discount_bps": c.discount_bps, "max_discount_minor": c.max_discount_minor, "min_order_minor": c.min_order_minor, "seller_id": c.seller_id, "first_order_only": bool(getattr(c, "first_order_only", False)), "max_uses": c.max_uses, "used_count": c.used_count, "is_active": bool(c.is_active), "starts_at": c.starts_at.isoformat() if c.starts_at else None, "ends_at": c.ends_at.isoformat() if c.ends_at else None}


@router.get("/api/v1/admin/promotions")
def admin_promotions(user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    rows = db.scalars(select(Coupon).order_by(Coupon.id.desc())).all()
    return {"items": [promo_out(c) for c in rows], "total": len(rows)}


@router.post("/api/v1/admin/promotions", status_code=201)
def create_promotion(body: PromotionIn, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    d = body.model_dump()
    if body.kind == "free_shipping":
        d.setdefault("discount_type", "percent")
    if not d.get("discount_type"):
        raise AppError(422, "validation_error", "discount_type is required")
    if d.get("code"):
        d["code"] = d["code"].strip().upper()
        if db.scalar(select(Coupon).where(Coupon.code == d["code"])):
            raise AppError(409, "code_taken", "Coupon code exists")
    d["starts_at"] = parse_dt(d.get("starts_at")); d["ends_at"] = parse_dt(d.get("ends_at"))
    c = Coupon(**d); db.add(c); db.commit(); db.refresh(c); return promo_out(c)


@router.put("/api/v1/admin/promotions/{pid}")
@router.patch("/api/v1/admin/promotions/{pid}")
def update_promotion(pid: int, body: PromotionIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    c = db.get(Coupon, pid)
    if not c:
        raise AppError(404, "promotion_not_found", "Promotion not found")
    partial = request.method == "PATCH"
    d = body.model_dump(exclude_unset=partial)
    if not partial and not d.get("discount_type"):
        raise AppError(422, "validation_error", "discount_type is required for PUT")
    if d.get("code"):
        d["code"] = d["code"].strip().upper()
        if d["code"] != (c.code or "") and db.scalar(select(Coupon).where(Coupon.code == d["code"], Coupon.id != c.id)):
            raise AppError(409, "code_taken", "Coupon code exists")
    for k, v in d.items():
        if k in ("starts_at", "ends_at"):
            v = parse_dt(v)
        if k == "discount_type" and v is None:
            continue
        setattr(c, k, v)
    db.commit(); db.refresh(c); return promo_out(c)


@router.delete("/api/v1/admin/promotions/{pid}")
def delete_promotion(pid: int, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    c = db.get(Coupon, pid)
    if not c:
        raise AppError(404, "promotion_not_found", "Promotion not found")
    db.delete(c); db.commit(); return {"ok": True}


@router.get("/api/v1/admin/audit-logs")
def audit_logs(user: User = Depends(admin_dep), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20), action: str = Query(default=None)):
    page, limit = paginate_params(page, limit)
    q = select(AuditLog)
    if action:
        q = q.where(AuditLog.action == action)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(AuditLog.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([{"id": a.id, "actor_id": a.actor_id, "action": a.action, "entity_type": a.entity_type, "entity_id": a.entity_id, "details": a.details, "ip_address": a.ip_address, "created_at": a.created_at.isoformat() if a.created_at else None} for a in rows], total, page, limit)


@router.get("/api/v1/admin/orders")
def admin_orders(user: User = Depends(admin_dep), db: Session = Depends(get_db), status: str = Query(default=None), seller_id: int = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.routers.orders import order_out
    page, limit = paginate_params(page, limit)
    q = select(Order)
    if status:
        q = q.where(Order.status == normalize_order_status_filter(status))
    if seller_id is not None:
        q = q.where(Order.seller_id == seller_id)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Order.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([order_out(db, r) for r in rows], total, page, limit)


# --- Admin order actions: status patch + refunds (web admin orders page) ---

def _refund_method(order: Order) -> str:
    if order.payment_method == "sandbox":
        return "sandbox"
    if order.payment_method == "card":
        return "card"
    return "cod_reversal"


def refund_out(db, r: Refund):
    from app.services import refunded_so_far as _done
    order = db.get(Order, r.order_id) if r.order_id else None
    already = _done(db, r.order_id) if r.order_id else 0
    return {
        "id": r.id, "order_id": r.order_id, "payment_id": r.payment_id,
        "amount_minor": r.amount_minor, "reason": r.reason, "status": r.status,
        "method": _refund_method(order) if order else None,
        "created_at": r.created_at.isoformat() if r.created_at else None,
        "order_number": order.order_number if order else None,
        "order_status": order.status if order else None,
        "payment_status": order.payment_status if order else None,
        "total_minor": order.total_minor if order else None,
        "refunded_total_minor": int(already),
        "remaining_minor": max(0, (order.total_minor - int(already))) if order else None,
        "seller_id": order.seller_id if order else None,
        "user_id": order.user_id if order else None,
    }


def _create_admin_refund(db, order: Order, amount_minor, reason, actor, request):
    """Delegate to the shared lifecycle refund service (row-locked), then commit."""
    from app.lifecycle import create_refund
    refund = create_refund(db, order, amount_minor=amount_minor, reason=reason or "Refund issued from administration dashboard", actor_id=actor.id, ip=client_ip(request), lock=True, audit_action="admin.refund_created")
    db.commit(); db.refresh(refund)
    return refund_out(db, refund)


@router.patch("/api/v1/admin/orders/{order_id}/status")
@router.patch("/api/v1/admin/orders/{order_id}")
def admin_patch_order_status(order_id: int, body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    from app.routers.orders import order_out, do_cancel
    order = db.get(Order, order_id)
    if not order:
        raise AppError(404, "order_not_found", "Order not found")
    raw = body.get("status") or body.get("fulfillment_status")
    if not raw:
        raise AppError(422, "validation_error", "status is required")
    raw = str(raw).strip()
    if raw == "refunded":
        # web fulfillment dropdown value: issue the remaining refund, keep fulfillment status
        _create_admin_refund(db, order, None, body.get("reason"), user, request)
        db.refresh(order)
        return order_out(db, order)
    target = normalize_order_status_filter(raw)
    if target == "cancelled":
        do_cancel(db, order, user)
    elif target == "returned":
        from app.lifecycle import mark_returned
        mark_returned(db, order, actor_id=user.id, ip=client_ip(request), reason="admin_marked_returned")
    else:
        validate_transition(order.status, target)
        order.status = target
        if order.shipment:
            if body.get("tracking_code"):
                order.shipment.tracking_code = body["tracking_code"]
            if body.get("carrier"):
                order.shipment.carrier = body["carrier"]
            order.shipment.status = target
            db.add(ShipmentEvent(shipment_id=order.shipment.id, status=target, note="Updated by admin"))
        from app.lifecycle import notify_order_parties
        notify_order_parties(db, order, "Order status updated", f"Order {order.order_number} is now {target}.", ntype="order")
    audit(db, user.id, "admin.order_status", "order", order.id, {"status": target, "requested": raw}, client_ip(request))
    db.commit(); db.refresh(order)
    return order_out(db, order)


@router.post("/api/v1/admin/orders/{order_id}/refund", status_code=201)
def admin_refund_order(order_id: int, body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    order = db.get(Order, order_id)
    if not order:
        raise AppError(404, "order_not_found", "Order not found")
    return _create_admin_refund(db, order, body.get("amount_minor"), body.get("reason"), user, request)


@router.post("/api/v1/admin/refunds", status_code=201)
def admin_create_refund(body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    oid = body.get("order_id")
    if oid is None:
        raise AppError(422, "validation_error", "order_id is required")
    order = db.get(Order, int(oid))
    if not order:
        raise AppError(404, "order_not_found", "Order not found")
    return _create_admin_refund(db, order, body.get("amount_minor"), body.get("reason"), user, request)


@router.get("/api/v1/admin/refunds")
def admin_list_refunds(user: User = Depends(admin_dep), db: Session = Depends(get_db), order_id: int = Query(default=None), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(Refund)
    if order_id is not None:
        q = q.where(Refund.order_id == order_id)
    if status:
        q = q.where(Refund.status == status)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Refund.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([refund_out(db, r) for r in rows], total, page, limit)


# --- Admin returns moderation ----------------------------------------------

def return_out(db, rr):
    order = db.get(Order, rr.order_id) if rr.order_id else None
    buyer = db.get(User, rr.user_id) if rr.user_id else None
    return {
        "id": rr.id, "order_id": rr.order_id, "user_id": rr.user_id,
        "reason": rr.reason, "status": rr.status,
        "created_at": rr.created_at.isoformat() if rr.created_at else None,
        "order_number": order.order_number if order else None,
        "order_status": order.status if order else None,
        "payment_status": order.payment_status if order else None,
        "total_minor": order.total_minor if order else None,
        "customer_name": buyer.full_name if buyer else None, "customer_email": buyer.email if buyer else None,
    }


@router.get("/api/v1/admin/returns")
def admin_returns(user: User = Depends(admin_dep), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.models import ReturnRequest
    page, limit = paginate_params(page, limit)
    q = select(ReturnRequest)
    if status:
        q = q.where(ReturnRequest.status == status)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(ReturnRequest.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([return_out(db, r) for r in rows], total, page, limit)


@router.post("/api/v1/admin/returns/{return_id}/approve")
def approve_return(return_id: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    from app.models import ReturnRequest
    from app.lifecycle import mark_returned
    rr = db.get(ReturnRequest, return_id)
    if not rr:
        raise AppError(404, "return_not_found", "Return request not found")
    if rr.status != "pending":
        raise AppError(409, "return_not_pending", "Return request has already been decided")
    order = db.get(Order, rr.order_id)
    if not order:
        raise AppError(404, "order_not_found", "Order not found")
    mark_returned(db, order, actor_id=user.id, ip=client_ip(request), reason=rr.reason or "return_approved")
    rr.status = "approved"
    audit(db, user.id, "admin.return_approved", "return_request", rr.id, {"order_id": order.id}, client_ip(request))
    db.commit(); db.refresh(rr)
    return return_out(db, rr)


@router.post("/api/v1/admin/returns/{return_id}/reject")
def reject_return(return_id: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    from app.models import ReturnRequest
    rr = db.get(ReturnRequest, return_id)
    if not rr:
        raise AppError(404, "return_not_found", "Return request not found")
    if rr.status != "pending":
        raise AppError(409, "return_not_pending", "Return request has already been decided")
    rr.status = "rejected"
    audit(db, user.id, "admin.return_rejected", "return_request", rr.id, {"order_id": rr.order_id}, client_ip(request))
    db.commit(); db.refresh(rr)
    return return_out(db, rr)


@router.get("/api/v1/admin/analytics/series")
def admin_analytics_series(user: User = Depends(admin_dep), db: Session = Depends(get_db), days: int = Query(default=30)):
    from app.services import analytics_series
    return analytics_series(db, days)


@router.get("/api/v1/admin/analytics/summary")
def admin_analytics(user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    from app.services import gross_orders_filter
    # gross = paid-like totals BEFORE refunds (incl. COD once delivered); net = gross - completed refunds on gross orders
    gross_total = db.scalar(select(func.coalesce(func.sum(Order.total_minor), 0)).where(gross_orders_filter())) or 0
    refunds_done = db.scalar(select(func.coalesce(func.sum(Refund.amount_minor), 0)).join(Order, Order.id == Refund.order_id).where(Refund.status == "completed", gross_orders_filter())) or 0
    revenue = int(gross_total) - int(refunds_done)
    users = db.scalar(select(func.count()).select_from(select(User).subquery())) or 0
    sellers = db.scalar(select(func.count()).select_from(select(SellerProfile).subquery())) or 0
    products = db.scalar(select(func.count()).select_from(select(Product).subquery())) or 0
    orders_count = db.scalar(select(func.count()).select_from(select(Order).subquery())) or 0
    by_status = {s: c for s, c in db.execute(select(Order.status, func.count()).group_by(Order.status)).all()}
    return {"users_count": users, "sellers_count": sellers, "products_count": products, "orders_count": orders_count, "revenue_minor": revenue, "gross_minor": int(gross_total), "refunded_minor": int(refunds_done), "currency": "DZD", "by_status": by_status}


# --- Admin review moderation (web: approve/hide/delete) ---------------------

@router.get("/api/v1/admin/reviews")
def admin_reviews(user: User = Depends(admin_dep), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.routers.misc import review_out
    page, limit = paginate_params(page, limit)
    q = select(Review)
    if status:
        if status == "visible":
            q = q.where(Review.status == "approved")
        else:
            q = q.where(Review.status == status)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Review.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return paged([review_out(r, db, mode="admin") for r in rows], total, page, limit)


def _moderate_review(db, review_id, target_status, actor, request):
    from app.routers.misc import review_out
    r = db.get(Review, review_id)
    if not r:
        raise AppError(404, "review_not_found", "Review not found")
    apply_review_status(db, r, target_status)
    audit(db, actor.id, "admin.review_moderated", "review", r.id, {"status": target_status}, client_ip(request))
    db.commit(); db.refresh(r)
    return review_out(r, db, mode="admin")


@router.post("/api/v1/admin/reviews/{review_id}/approve")
def approve_review(review_id: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    return _moderate_review(db, review_id, "approved", user, request)


@router.post("/api/v1/admin/reviews/{review_id}/hide")
def hide_review(review_id: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    return _moderate_review(db, review_id, "hidden", user, request)


@router.patch("/api/v1/admin/reviews/{review_id}/status")
def patch_review_status(review_id: int, body: ReviewModerateIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    target = _review_target(body)
    return _moderate_review(db, review_id, target, user, request)


@router.patch("/api/v1/admin/reviews/{review_id}")
def patch_review(review_id: int, body: ReviewModerateIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    target = _review_target(body)
    return _moderate_review(db, review_id, target, user, request)


def _review_target(body: ReviewModerateIn) -> str:
    if body.status:
        return body.status
    if body.is_visible is not None:
        return "approved" if body.is_visible else "hidden"
    raise AppError(422, "validation_error", "status or is_visible is required")


@router.delete("/api/v1/admin/reviews/{review_id}")
def delete_review(review_id: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    r = db.get(Review, review_id)
    if not r:
        raise AppError(404, "review_not_found", "Review not found")
    # keep aggregates consistent: removing an approved review removes its rating
    apply_review_status(db, r, "hidden")
    audit(db, user.id, "admin.review_deleted", "review", r.id, {"product_id": r.product_id, "rating": r.rating}, client_ip(request))
    db.delete(r); db.commit()
    return {"ok": True}


# --- Admin delivery zones (wilaya fees) -------------------------------------
# Web AdminCrud addresses rows by numeric id; the wilaya_code is also accepted.

def _parse_days(z: DeliveryZone):
    nums = re.findall(r"\d+", z.estimated_days or "")
    if len(nums) >= 2:
        return int(nums[0]), int(nums[1])
    if len(nums) == 1:
        return int(nums[0]), int(nums[0])
    return None, None


def zone_out(z: DeliveryZone):
    dmin, dmax = _parse_days(z)
    return {
        "id": z.id, "wilaya_code": z.wilaya_code, "wilaya_name": z.wilaya_name,
        "name": z.wilaya_name, "name_en": z.wilaya_name,
        "wilaya": f"{z.wilaya_code} — {z.wilaya_name}",
        "fee_minor": z.fee_minor, "delivery_fee_minor": z.fee_minor,
        "free_over_minor": z.free_over_minor or 0,
        "express_fee_minor": z.express_fee_minor,
        "estimated_days": z.estimated_days, "estimated_days_min": dmin, "estimated_days_max": dmax,
        "is_active": bool(z.is_active),
    }


def _zone_name_from(body: dict):
    for key in ("wilaya_name", "name_en"):
        if body.get(key):
            return str(body[key])
    for key in ("name", "names"):
        v = body.get(key)
        if isinstance(v, dict) and v.get("en"):
            return str(v["en"])
        if isinstance(v, str) and v.strip():
            return v.strip()
    return None


def _zone_code_from(body: dict):
    raw = body.get("wilaya_code")
    if raw:
        return str(raw).strip().zfill(2) if str(raw).strip().isdigit() else str(raw).strip()
    for key in ("wilaya", "wilaya_name", "name"):
        v = body.get(key)
        if isinstance(v, str):
            m = re.search(r"\d{1,2}", v)
            if m:
                return m.group(0).zfill(2)
    return None


def _zone_name_clean(body: dict, code):
    name = _zone_name_from(body)
    if not name:
        return None
    cleaned = re.sub(r"^\s*\d{1,2}\s*(?:[—\-–:]\s*)?", "", name).strip()
    return cleaned or name


def _apply_zone(z: DeliveryZone, body: dict, creating=False):
    fee = body.get("fee_minor", body.get("delivery_fee_minor"))
    if fee is not None:
        if not isinstance(fee, int) or isinstance(fee, bool) or fee < 0:
            raise AppError(422, "validation_error", "fee_minor must be a non-negative integer (minor units)")
        z.fee_minor = fee
    if creating and fee is None:
        raise AppError(422, "validation_error", "fee_minor is required")
    if body.get("express_fee_minor") is not None:
        z.express_fee_minor = body["express_fee_minor"]
    if body.get("free_over_minor") is not None:
        z.free_over_minor = int(body["free_over_minor"])
    dmin, dmax = body.get("estimated_days_min"), body.get("estimated_days_max")
    if dmin is not None or dmax is not None:
        lo = int(dmin) if dmin is not None else None
        hi = int(dmax) if dmax is not None else None
        if lo is not None and hi is not None:
            z.estimated_days = f"{lo}-{hi} days"
        elif hi is not None:
            z.estimated_days = f"{hi} days"
        elif lo is not None:
            z.estimated_days = f"{lo} days"
    elif body.get("estimated_days"):
        z.estimated_days = str(body["estimated_days"])
    if body.get("is_active") is not None:
        z.is_active = bool(body["is_active"])
    return z


def _resolve_zone(db, id_or_code: str) -> DeliveryZone:
    """Resolve by numeric id first (web AdminCrud uses ids), else wilaya_code."""
    s = str(id_or_code).strip()
    if s.isdigit():
        z = db.get(DeliveryZone, int(s))
        if z:
            return z
        z = db.scalar(select(DeliveryZone).where(DeliveryZone.wilaya_code == s.zfill(2)))
        if z:
            return z
    z = db.scalar(select(DeliveryZone).where(DeliveryZone.wilaya_code == s))
    if not z:
        raise AppError(404, "delivery_zone_not_found", "Delivery zone not found")
    return z


@router.get("/api/v1/admin/delivery-zones")
def admin_delivery_zones(user: User = Depends(admin_dep), db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(DeliveryZone)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(DeliveryZone.wilaya_code).offset((page - 1) * limit).limit(limit)).all()
    return paged([zone_out(z) for z in rows], total, page, limit)


@router.post("/api/v1/admin/delivery-zones", status_code=201)
def create_delivery_zone(body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    code = _zone_code_from(body)
    name = _zone_name_clean(body, code)
    if not code or not name:
        raise AppError(422, "validation_error", "wilaya code/name are required (e.g. wilaya '16 — Alger')")
    if db.scalar(select(DeliveryZone).where(DeliveryZone.wilaya_code == code)):
        raise AppError(409, "zone_exists", "Delivery zone for this wilaya already exists")
    z = DeliveryZone(wilaya_code=code, wilaya_name=name, fee_minor=0, free_over_minor=0)
    _apply_zone(z, body, creating=True)
    db.add(z); db.flush()
    audit(db, user.id, "admin.delivery_zone_created", "delivery_zone", z.id, {"wilaya_code": code, "fee_minor": z.fee_minor}, client_ip(request))
    db.commit(); db.refresh(z)
    return zone_out(z)


@router.put("/api/v1/admin/delivery-zones/{id_or_code}")
@router.patch("/api/v1/admin/delivery-zones/{id_or_code}")
def update_delivery_zone(id_or_code: str, body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    z = _resolve_zone(db, id_or_code)
    _apply_zone(z, body)
    name = _zone_name_clean(body, z.wilaya_code)
    # only rename when a distinct name was actually supplied
    if name and name != z.wilaya_name and (body.get("wilaya_name") or body.get("name_en")):
        z.wilaya_name = name
    audit(db, user.id, "admin.delivery_zone_updated", "delivery_zone", z.id, {"wilaya_code": z.wilaya_code, "fee_minor": z.fee_minor}, client_ip(request))
    db.commit(); db.refresh(z)
    return zone_out(z)


@router.delete("/api/v1/admin/delivery-zones/{id_or_code}")
def delete_delivery_zone(id_or_code: str, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    z = _resolve_zone(db, id_or_code)
    audit(db, user.id, "admin.delivery_zone_deleted", "delivery_zone", z.id, {"wilaya_code": z.wilaya_code}, client_ip(request))
    db.delete(z); db.commit()
    return {"ok": True}


# --- Admin payouts (approve / mark paid / reject) ---------------------------

def _admin_payout_out(db: Session, r: Payout) -> dict:
    sp = db.get(SellerProfile, r.seller_id)
    order = db.get(Order, r.order_id) if r.order_id else None
    seller_user = db.get(User, sp.user_id) if sp else None
    return {
        "id": r.id, "seller_id": r.seller_id,
        "store_name": sp.store_name if sp else "",
        "store_slug": sp.slug if sp else "",
        "seller_email": seller_user.email if seller_user else "",
        "order_id": r.order_id,
        "order_number": order.order_number if order else None,
        "amount_minor": r.amount_minor, "currency": r.currency, "status": r.status,
        "method": r.method, "reference": r.reference, "notes": r.notes,
        "approved_at": r.approved_at.isoformat() if r.approved_at else None,
        "paid_at": r.paid_at.isoformat() if r.paid_at else None,
        "created_at": r.created_at.isoformat() if r.created_at else None,
        "payout_details": {
            "method": sp.payout_method if sp else None,
            "account_name": sp.payout_account_name if sp else None,
            "account_number": sp.payout_account_number if sp else None,
            "bank_name": sp.payout_bank_name if sp else None,
            "notes": sp.payout_notes if sp else None,
        } if sp else None,
    }


@router.get("/api/v1/admin/payouts")
def admin_list_payouts(request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db), status: str = Query(default=None), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(Payout)
    if status:
        q = q.where(Payout.status == status)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Payout.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    totals = dict(db.execute(select(Payout.status, func.coalesce(func.sum(Payout.amount_minor), 0)).group_by(Payout.status)).all())
    out = paged([_admin_payout_out(db, r) for r in rows], total, page, limit)
    out["summary"] = {
        "pending_minor": int(totals.get("pending", 0)),
        "approved_minor": int(totals.get("approved", 0)),
        "paid_minor": int(totals.get("paid", 0)),
        "rejected_minor": int(totals.get("rejected", 0)),
        "total_minor": sum(int(v) for v in totals.values()),
        "currency": "DZD",
    }
    return out


def _load_payout(db: Session, payout_id: int) -> Payout:
    r = db.get(Payout, payout_id)
    if not r:
        raise AppError(404, "payout_not_found", "Payout not found")
    return r


def _notify_payout(db: Session, r: Payout, title: str, body: str = ""):
    sp = db.get(SellerProfile, r.seller_id)
    if sp and sp.user_id:
        notify(db, sp.user_id, title, body=body, ntype="payout", payload={"payout_id": r.id})


@router.post("/api/v1/admin/payouts/{payout_id}/approve")
def admin_approve_payout(payout_id: int, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    r = _load_payout(db, payout_id)
    if r.status != "pending":
        raise AppError(400, "invalid_payout_state", f"Cannot approve a payout in status {r.status!r}")
    r.status = "approved"
    r.approved_at = now_utc()
    _notify_payout(db, r, "Payout approved", f"Your payout of {r.amount_minor // 100} DZD has been approved.")
    audit(db, user.id, "admin.payout_approved", "payout", r.id, {"amount_minor": r.amount_minor}, client_ip(request))
    db.commit()
    db.refresh(r)
    return _admin_payout_out(db, r)


@router.post("/api/v1/admin/payouts/{payout_id}/mark-paid")
@router.post("/api/v1/admin/payouts/{payout_id}/pay")
def admin_mark_payout_paid(payout_id: int, body: PayoutMarkPaidIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    r = _load_payout(db, payout_id)
    if r.status not in ("pending", "approved"):
        raise AppError(400, "invalid_payout_state", f"Cannot mark a payout in status {r.status!r} as paid")
    ref = (body.reference or "").strip()
    if len(ref) < 2:
        raise AppError(422, "validation_error", "A payment reference is required")
    if not r.approved_at:
        r.approved_at = now_utc()
    r.status = "paid"
    r.paid_at = now_utc()
    r.reference = ref
    r.method = body.method or r.method
    if body.notes is not None:
        r.notes = body.notes.strip() or None
    _notify_payout(db, r, "Payout paid", f"Your payout has been marked paid (ref {ref}).")
    audit(db, user.id, "admin.payout_paid", "payout", r.id, {"reference": ref, "amount_minor": r.amount_minor}, client_ip(request))
    db.commit()
    db.refresh(r)
    return _admin_payout_out(db, r)


@router.post("/api/v1/admin/payouts/{payout_id}/reject")
def admin_reject_payout(payout_id: int, body: PayoutRejectIn, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    r = _load_payout(db, payout_id)
    if r.status not in ("pending", "approved"):
        raise AppError(400, "invalid_payout_state", f"Cannot reject a payout in status {r.status!r}")
    r.status = "rejected"
    r.notes = (body.reason or "").strip() or None
    _notify_payout(db, r, "Payout rejected", r.notes or "Your payout request was rejected.")
    audit(db, user.id, "admin.payout_rejected", "payout", r.id, {"reason": r.notes}, client_ip(request))
    db.commit()
    db.refresh(r)
    return _admin_payout_out(db, r)


# --- Admin platform settings (KV) -------------------------------------------

@router.get("/api/v1/admin/settings")
def get_admin_settings(user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    return get_effective_settings(db)


@router.put("/api/v1/admin/settings")
@router.patch("/api/v1/admin/settings")
def put_admin_settings(body: dict, request: Request, user: User = Depends(admin_dep), db: Session = Depends(get_db)):
    if not isinstance(body, dict) or not body:
        raise AppError(422, "validation_error", "settings object is required")
    if "ranking_weights" in body:
        from app.ranking import validate_ranking_weights
        try:
            body["ranking_weights"] = validate_ranking_weights(body["ranking_weights"])
        except ValueError as exc:
            raise AppError(422, "validation_error", f"invalid ranking_weights: {exc}")
    for key, value in body.items():
        k = str(key).strip()
        if not k or len(k) > 120:
            raise AppError(422, "validation_error", f"invalid settings key {key!r}")
        row = db.scalar(select(PlatformSetting).where(PlatformSetting.key == k))
        if row:
            row.value = value; row.updated_by = user.id
        else:
            db.add(PlatformSetting(key=k, value=value, updated_by=user.id))
    audit(db, user.id, "admin.settings_updated", "platform_setting", None, {"keys": sorted(str(k) for k in body.keys())}, client_ip(request))
    db.commit()
    return get_effective_settings(db)
