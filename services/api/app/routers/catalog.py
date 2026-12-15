from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy import select, func, or_, cast, String
from sqlalchemy.orm import Session, selectinload
from app.database import get_db
from app.errors import AppError
from app.helpers import paged, paginate_params, product_out, product_rating, localized, abs_url
from app.models import Brand, Category, Product, ProductVariant, SellerProfile, Banner, Collection, CollectionItem
from app.deps import get_optional_user

router = APIRouter(tags=["catalog"])


def category_tree(db, parent_id=None, base_url=None):
    cats = db.scalars(select(Category).where(Category.is_active == True, Category.parent_id == parent_id).order_by(Category.sort_order, Category.id)).all()
    out = []
    for c in cats:
        out.append({"id": c.id, "parent_id": c.parent_id, "slug": c.slug, "names": c.names or {}, "name": localized(c.names), "image_url": abs_url(c.image_url, base_url), "sort_order": c.sort_order, "children": category_tree(db, c.id, base_url=base_url)})
    return out


def descendant_ids(db, cid):
    ids = {cid}
    frontier = [cid]
    while frontier:
        nxt = []
        for pid in frontier:
            for ch in db.scalars(select(Category.id).where(Category.parent_id == pid)).all():
                if ch not in ids:
                    ids.add(ch); nxt.append(ch)
        frontier = nxt
    return ids


def product_query(db):
    return (select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller), selectinload(Product.category), selectinload(Product.brand))
            .join(SellerProfile, SellerProfile.id == Product.seller_id)
            .where(Product.status == "published", SellerProfile.status == "approved"))


def apply_filters(q, db, search=None, category_id=None, brand_id=None, seller_id=None, min_price=None, max_price=None, min_rating=None, in_stock=None):
    if search:
        like = f"%{search}%"
        title_text = cast(Product.title, String)
        desc_text = cast(Product.description, String)
        q = q.where(or_(title_text.ilike(like), desc_text.ilike(like), Product.sku.ilike(like), Product.slug.ilike(like)))
    if category_id:
        q = q.where(Product.category_id.in_(descendant_ids(db, category_id)))
    if brand_id:
        q = q.where(Product.brand_id == brand_id)
    if seller_id:
        q = q.where(Product.seller_id == seller_id)
    if min_price is not None or max_price is not None or in_stock:
        sub = select(ProductVariant.product_id).where(ProductVariant.is_active == True)
        if min_price is not None:
            sub = sub.where(ProductVariant.price_minor >= min_price)
        if max_price is not None:
            sub = sub.where(ProductVariant.price_minor <= max_price)
        if in_stock:
            sub = sub.where(ProductVariant.stock_quantity > 0)
        q = q.where(Product.id.in_(sub))
        if min_price is not None or max_price is not None:
            # also enforce product min variant within range approximately via having variant in range (above)
            pass
    if min_rating is not None:
        # rating_sum / rating_count >= min_rating  <=> rating_sum >= min_rating * rating_count
        q = q.where(Product.rating_count > 0, Product.rating_sum >= min_rating * Product.rating_count)
    return q


@router.get("/api/v1/categories")
def list_categories(request: Request, db: Session = Depends(get_db)):
    return category_tree(db, base_url=request.base_url)


@router.get("/api/v1/brands")
def list_brands(request: Request, db: Session = Depends(get_db)):
    brands = db.scalars(select(Brand).where(Brand.is_active == True).order_by(Brand.name)).all()
    return [{"id": b.id, "name": b.name, "slug": b.slug, "logo_url": abs_url(b.logo_url, request.base_url)} for b in brands]


@router.get("/api/v1/products")
def list_products(request: Request, db: Session = Depends(get_db), search: str = Query(default=None), category_id: int = Query(default=None), brand_id: int = Query(default=None), seller_id: int = Query(default=None), min_price_minor: int = Query(default=None), max_price_minor: int = Query(default=None), min_rating: float = Query(default=None), in_stock: bool = Query(default=None), sort: str = Query(default="relevance"), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = apply_filters(product_query(db), db, search, category_id, brand_id, seller_id, min_price_minor, max_price_minor, min_rating, in_stock)
    # price sorting / filtering refinement via variant price helper columns
    if sort == "price_asc":
        price_sub = select(func.min(ProductVariant.price_minor)).where(ProductVariant.product_id == Product.id, ProductVariant.is_active == True).correlate(Product).scalar_subquery()
        q = q.order_by(price_sub.asc())
    elif sort == "price_desc":
        price_sub = select(func.min(ProductVariant.price_minor)).where(ProductVariant.product_id == Product.id, ProductVariant.is_active == True).correlate(Product).scalar_subquery()
        q = q.order_by(price_sub.desc())
    elif sort == "popularity":
        q = q.order_by(Product.sales_count.desc(), Product.created_at.desc())
    elif sort == "newest":
        q = q.order_by(Product.created_at.desc())
    elif sort == "rating":
        q = q.order_by((Product.rating_sum * 1.0 / func.nullif(Product.rating_count, 0)).desc(), Product.rating_count.desc())
    else:
        # relevance: sales then newest; search relevance not ranked beyond match
        q = q.order_by(Product.sales_count.desc(), Product.created_at.desc())
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.offset((page - 1) * limit).limit(limit)).unique().all()
    return paged([product_out(p, db, base_url=request.base_url) for p in rows], total, page, limit)


@router.get("/api/v1/products/{id_or_slug}")
def product_detail(id_or_slug: str, request: Request, db: Session = Depends(get_db)):
    q = product_query(db)
    if id_or_slug.isdigit():
        q = q.where(Product.id == int(id_or_slug))
    else:
        q = q.where(Product.slug == id_or_slug)
    p = db.scalar(q)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    return product_out(p, db, base_url=request.base_url)


@router.get("/api/v1/stores")
def list_stores(request: Request, db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(SellerProfile).where(SellerProfile.status == "approved")
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(SellerProfile.store_name).offset((page - 1) * limit).limit(limit)).all()
    items = [{"id": s.id, "store_name": s.store_name, "slug": s.slug, "description": s.description, "logo_url": abs_url(s.logo_url, request.base_url), "cover_url": abs_url(s.cover_url, request.base_url), "wilaya": s.wilaya} for s in rows]
    return paged(items, total, page, limit)


@router.get("/api/v1/stores/{slug}")
def store_detail(slug: str, request: Request, db: Session = Depends(get_db), page: int = Query(default=1), limit: int = Query(default=20)):
    s = db.scalar(select(SellerProfile).where(SellerProfile.slug == slug, SellerProfile.status == "approved"))
    if not s:
        raise AppError(404, "store_not_found", "Store not found")
    page, limit = paginate_params(page, limit)
    q = product_query(db).where(Product.seller_id == s.id)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Product.created_at.desc()).offset((page - 1) * limit).limit(limit)).unique().all()
    return {"id": s.id, "store_name": s.store_name, "slug": s.slug, "description": s.description, "logo_url": abs_url(s.logo_url, request.base_url), "cover_url": abs_url(s.cover_url, request.base_url), "wilaya": s.wilaya, "products": paged([product_out(p, db, base_url=request.base_url) for p in rows], total, page, limit)}


@router.get("/api/v1/search/suggestions")
def suggestions(q: str = Query(default=""), db: Session = Depends(get_db)):
    if not q.strip():
        return {"items": []}
    like = f"%{q.strip()}%"
    rows = db.scalars(product_query(db).where(or_(cast(Product.title, String).ilike(like), Product.sku.ilike(like))).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    items = []
    for p in rows:
        items.append({"type": "product", "id": p.id, "title": p.title, "slug": p.slug})
    brands = db.scalars(select(Brand).where(Brand.name.ilike(like), Brand.is_active == True).limit(5)).all()
    for b in brands:
        items.append({"type": "brand", "id": b.id, "title": {"en": b.name}, "slug": b.slug})
    cats = db.scalars(select(Category).where(cast(Category.names, String).ilike(like), Category.is_active == True).limit(5)).all()
    for c in cats:
        items.append({"type": "category", "id": c.id, "title": c.names, "slug": c.slug})
    return {"items": items[:15]}


@router.get("/api/v1/search/popular")
def popular(request: Request, db: Session = Depends(get_db)):
    rows = db.scalars(product_query(db).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    terms = [localized(p.title) for p in rows if localized(p.title)]
    cats = db.scalars(select(Category).where(Category.is_active == True).order_by(Category.sort_order).limit(10)).all()
    return {"terms": terms, "categories": [{"id": c.id, "slug": c.slug, "names": c.names} for c in cats], "products": [product_out(p, db, base_url=request.base_url) for p in rows]}


@router.get("/api/v1/home")
def home(request: Request, db: Session = Depends(get_db), user=Depends(get_optional_user)):
    banners = db.scalars(select(Banner).where(Banner.is_active == True).order_by(Banner.sort_order)).all()
    featured = db.scalars(product_query(db).where(Product.is_featured == True).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    trending = db.scalars(product_query(db).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    # limited offers: variant compare_at > price
    offer_ids = db.scalars(select(ProductVariant.product_id).where(ProductVariant.compare_at_minor.is_not(None), ProductVariant.compare_at_minor > ProductVariant.price_minor).limit(50)).all()
    offers = []
    if offer_ids:
        offers = db.scalars(product_query(db).where(Product.id.in_(list(dict.fromkeys(offer_ids)))).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    collections = db.scalars(select(Collection).where(Collection.is_active == True).order_by(Collection.sort_order).limit(10)).all()
    coll_out = []
    for c in collections:
        prods = db.scalars(select(Product).options(selectinload(Product.variants), selectinload(Product.media), selectinload(Product.seller), selectinload(Product.category), selectinload(Product.brand)).join(CollectionItem, CollectionItem.product_id == Product.id).where(CollectionItem.collection_id == c.id, Product.status == "published").order_by(CollectionItem.sort_order).limit(10)).unique().all()
        coll_out.append({"id": c.id, "slug": c.slug, "title": c.title, "description": c.description, "image_url": abs_url(c.image_url, request.base_url), "products": [product_out(p, db, base_url=request.base_url) for p in prods]})
    recommended = db.scalars(product_query(db).order_by(Product.created_at.desc()).limit(10)).unique().all()
    picked = db.scalars(product_query(db).order_by(Product.rating_sum.desc(), Product.created_at.desc()).limit(10)).unique().all()
    return {
        "banners": [{"id": b.id, "title": b.title, "image_url": abs_url(b.image_url, request.base_url), "link_url": b.link_url, "starts_at": b.starts_at.isoformat() if b.starts_at else None, "ends_at": b.ends_at.isoformat() if b.ends_at else None} for b in banners],
        "categories": category_tree(db, base_url=request.base_url)[:20],
        "featured": [product_out(p, db, base_url=request.base_url) for p in featured],
        "trending": [product_out(p, db, base_url=request.base_url) for p in trending],
        "limited_offers": [product_out(p, db, base_url=request.base_url) for p in offers],
        "collections": coll_out,
        "recommended": [product_out(p, db, base_url=request.base_url) for p in recommended],
        "picked_for_you": [product_out(p, db, base_url=request.base_url) for p in picked],
    }
