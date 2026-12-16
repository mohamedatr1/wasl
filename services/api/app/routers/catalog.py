import secrets as _secrets
from datetime import timedelta

from fastapi import APIRouter, Depends, Query, Request, Response
from sqlalchemy import select, func, or_, cast, String, text
from sqlalchemy.orm import Session, selectinload
from app.database import get_db
from app.errors import AppError
from app.helpers import paged, paginate_params, product_out, product_rating, localized, abs_url
from app.models import Brand, Category, Product, ProductVariant, SellerProfile, Banner, Collection, CollectionItem, ProductView, SearchEvent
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


def _log_search_event(db, request, user, query, results_count, clicked_product_id=None):
    """Fire-and-forget search analytics (never fails the request)."""
    try:
        from app.ranking import normalize_text
        guest = request.headers.get("x-guest-token")
        db.add(SearchEvent(user_id=user.id if user else None, guest_token=guest if not user else None,
                           query_normalized=normalize_text(query)[:255], results_count=int(results_count or 0),
                           clicked_product_id=clicked_product_id))
        db.commit()
    except Exception:
        try:
            db.rollback()
        except Exception:
            pass


def _hybrid_search(request, db, user, search, category_id, brand_id, seller_id, min_price_minor, max_price_minor, min_rating, in_stock, page, limit):
    """FTS (weighted ts_rank_cd) + pg_trgm similarity + deterministic relevance blend.
    Final score = 10*ts_rank + 5*trigram_similarity + 0.1*search_relevance (see ranking.py)."""
    from app.ranking import normalize_text, tokenize, search_relevance, text_hit
    page, limit = paginate_params(page, limit)
    phrase = normalize_text(search)
    tokens = tokenize(search)
    cand_q = apply_filters(product_query(db), db, None, category_id, brand_id, seller_id, min_price_minor, max_price_minor, min_rating, in_stock)
    candidates = db.scalars(cand_q.order_by(Product.sales_count.desc()).limit(300)).unique().all()
    ids = [p.id for p in candidates]
    # Long-tail expansion: FTS-best matches outside the popularity top-300
    # must still be findable (otherwise niche exact matches are invisible).
    if phrase:
        try:
            with db.begin_nested():
                extra_ids = db.scalars(text(
                    "SELECT id FROM products WHERE search_tsv @@ plainto_tsquery('simple', :q) "
                    "ORDER BY ts_rank_cd(search_tsv, plainto_tsquery('simple', :q)) DESC LIMIT 200"
                ), {"q": phrase}).all()
                missing = [i for i in extra_ids if i not in set(ids)]
                if missing:
                    extra_q = apply_filters(product_query(db), db, None, category_id, brand_id, seller_id, min_price_minor, max_price_minor, min_rating, in_stock)
                    extra = db.scalars(extra_q.where(Product.id.in_(missing))).unique().all()
                    candidates = list(candidates) + list(extra)
                    ids = [p.id for p in candidates]
        except Exception:
            pass
    fts_map = {}
    tri_map = {}
    if ids and phrase:
        try:
            with db.begin_nested():
                for pid, r in db.execute(text(
                    "SELECT id, (ts_rank_cd(search_tsv, plainto_tsquery('simple', :q)) "
                    "+ 0.5 * ts_rank_cd(search_tsv, phraseto_tsquery('simple', :q))) AS r "
                    "FROM products WHERE id = ANY(:ids) AND search_tsv @@ plainto_tsquery('simple', :q)"
                ), {"q": phrase, "ids": ids}).all():
                    fts_map[pid] = float(r)
        except Exception:
            pass
        try:
            with db.begin_nested():
                for pid, s in db.execute(text(
                    "SELECT id, similarity(search_text, :q) AS s FROM products "
                    "WHERE id = ANY(:ids) AND search_text IS NOT NULL AND similarity(search_text, :q) > 0.05 ORDER BY s DESC LIMIT 100"
                ), {"q": phrase, "ids": ids}).all():
                    tri_map[pid] = float(s)
        except Exception:
            pass
    click_map = {}
    if phrase:
        try:
            with db.begin_nested():
                for pid, cnt in db.execute(text(
                    "SELECT clicked_product_id, count(*) FROM search_events "
                    "WHERE query_normalized = :q AND clicked_product_id IS NOT NULL GROUP BY clicked_product_id"
                ), {"q": phrase}).all():
                    click_map[pid] = float(cnt)
        except Exception:
            pass
    scored = []
    for p in candidates:
        hit = p.id in fts_map or p.id in tri_map or text_hit(p, tokens, phrase)
        if not hit:
            continue
        final = 10.0 * fts_map.get(p.id, 0.0) + 5.0 * tri_map.get(p.id, 0.0) + 0.1 * search_relevance(p, tokens, phrase) + min(2.0, click_map.get(p.id, 0.0) * 0.25)
        scored.append((final, p.sales_count or 0, -p.id, p))
    scored.sort(key=lambda x: (x[0], x[1], x[2]), reverse=True)
    total = len(scored)
    rows = [p for _, _, _, p in scored[(page - 1) * limit:(page - 1) * limit + limit]]
    _log_search_event(db, request, user, search, total)
    return paged([product_out(p, db, base_url=request.base_url) for p in rows], total, page, limit)


@router.get("/api/v1/categories")
def list_categories(request: Request, response: Response, db: Session = Depends(get_db)):
    from app.config import get_settings
    from app.home_cache import get_home_cache, set_home_cache, home_cache_key
    ttl = get_settings().home_cache_ttl_seconds
    key = home_cache_key(f"categories|{request.base_url}", request.query_params)
    if ttl and ttl > 0:
        cached = get_home_cache(key)
        if cached is not None:
            response.headers["X-Cache"] = "HIT"
            return cached
    payload = category_tree(db, base_url=request.base_url)
    if ttl and ttl > 0:
        set_home_cache(key, payload, ttl)
        response.headers["X-Cache"] = "MISS"
    return payload


@router.get("/api/v1/brands")
def list_brands(request: Request, response: Response, db: Session = Depends(get_db)):
    from app.config import get_settings
    from app.home_cache import get_home_cache, set_home_cache, home_cache_key
    ttl = get_settings().home_cache_ttl_seconds
    key = home_cache_key(f"brands|{request.base_url}", request.query_params)
    if ttl and ttl > 0:
        cached = get_home_cache(key)
        if cached is not None:
            response.headers["X-Cache"] = "HIT"
            return cached
    brands = db.scalars(select(Brand).where(Brand.is_active == True).order_by(Brand.name)).all()
    payload = [{"id": b.id, "name": b.name, "slug": b.slug, "logo_url": abs_url(b.logo_url, request.base_url)} for b in brands]
    if ttl and ttl > 0:
        set_home_cache(key, payload, ttl)
        response.headers["X-Cache"] = "MISS"
    return payload


def _resolve_id(db, value, model):
    """Accept numeric id or slug for filter params (banner links carry slugs)."""
    if value is None or value == "":
        return None, True
    if str(value).isdigit():
        return int(value), True
    row = db.scalar(select(model.id).where(model.slug == str(value)))
    return row, row is not None


@router.get("/api/v1/products")
def list_products(request: Request, db: Session = Depends(get_db), user=Depends(get_optional_user), search: str = Query(default=None), category_id: str = Query(default=None), brand_id: str = Query(default=None), seller_id: str = Query(default=None), min_price_minor: int = Query(default=None), max_price_minor: int = Query(default=None), min_rating: float = Query(default=None), in_stock: bool = Query(default=None), sort: str = Query(default="relevance"), page: int = Query(default=1), limit: int = Query(default=20)):
    category_id, _okc = _resolve_id(db, category_id, Category)
    brand_id, _okb = _resolve_id(db, brand_id, Brand)
    seller_id, _oks = _resolve_id(db, seller_id, SellerProfile)
    if not (_okc and _okb and _oks):
        return paged([], 0, page, limit)
    if search and search.strip() and (sort is None or sort == "relevance"):
        return _hybrid_search(request, db, user, search, category_id, brand_id, seller_id, min_price_minor, max_price_minor, min_rating, in_stock, page, limit)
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
    if search and search.strip():
        _log_search_event(db, request, user, search, total)
    return paged([product_out(p, db, base_url=request.base_url) for p in rows], total, page, limit)


@router.get("/api/v1/products/{id_or_slug}")
def product_detail(id_or_slug: str, request: Request, response: Response, db: Session = Depends(get_db)):
    from app.config import get_settings
    from app.home_cache import get_home_cache, set_home_cache, home_cache_key
    ttl = get_settings().home_cache_ttl_seconds
    key = home_cache_key(f"product|{request.base_url}|{id_or_slug}", request.query_params)
    if ttl and ttl > 0:
        cached = get_home_cache(key)
        if cached is not None:
            response.headers["X-Cache"] = "HIT"
            return cached
    q = product_query(db)
    if id_or_slug.isdigit():
        q = q.where(Product.id == int(id_or_slug))
    else:
        q = q.where(Product.slug == id_or_slug)
    p = db.scalar(q)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    payload = product_out(p, db, base_url=request.base_url)
    if ttl and ttl > 0:
        set_home_cache(key, payload, ttl)
        response.headers["X-Cache"] = "MISS"
    return payload


@router.get("/api/v1/products/{id_or_slug}/related")
def product_related(id_or_slug: str, request: Request, db: Session = Depends(get_db), limit: int = Query(default=12)):
    from app.ranking import related_products
    q = product_query(db)
    if id_or_slug.isdigit():
        q = q.where(Product.id == int(id_or_slug))
    else:
        q = q.where(Product.slug == id_or_slug)
    p = db.scalar(q)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    related = related_products(db, p, limit=max(1, min(50, limit)))
    return {"items": [product_out(x, db, base_url=request.base_url) for x in related]}


@router.post("/api/v1/products/{id_or_slug}/view")
def track_product_view(id_or_slug: str, request: Request, response: Response, db: Session = Depends(get_db), user=Depends(get_optional_user)):
    from app.services import now_utc
    q = product_query(db)
    if id_or_slug.isdigit():
        q = q.where(Product.id == int(id_or_slug))
    else:
        q = q.where(Product.slug == id_or_slug)
    p = db.scalar(q)
    if not p:
        raise AppError(404, "product_not_found", "Product not found")
    guest_token = request.headers.get("x-guest-token")
    if not user and not guest_token:
        guest_token = _secrets.token_urlsafe(24)
        response.headers["X-Guest-Token"] = guest_token
    cutoff = now_utc() - timedelta(minutes=5)
    dup_q = select(ProductView.id).where(ProductView.product_id == p.id, ProductView.created_at >= cutoff)
    if user:
        dup_q = dup_q.where(ProductView.user_id == user.id)
    else:
        dup_q = dup_q.where(ProductView.guest_token == guest_token)
    if db.scalar(dup_q):
        return {"recorded": False, "throttled": True}
    db.add(ProductView(user_id=user.id if user else None, guest_token=None if user else guest_token, product_id=p.id))
    db.commit()
    from app.ranking import bump_history_version
    bump_history_version()
    return {"recorded": True, "throttled": False}


@router.get("/api/v1/recommendations")
def recommendations_ep(request: Request, db: Session = Depends(get_db), user=Depends(get_optional_user), limit: int = Query(default=12), session: bool = Query(default=False)):
    if session:
        from app.models import Order, OrderItem, ProductView
        from app.ranking import related_products
        guest_token = request.headers.get("x-guest-token")
        vq = select(ProductView).order_by(ProductView.created_at.desc())
        if user:
            vq = vq.where(ProductView.user_id == user.id)
        elif guest_token:
            vq = vq.where(ProductView.guest_token == guest_token)
        else:
            vq = None
        last = db.scalar(vq) if vq is not None else None
        if last:
            base_prod = db.get(Product, last.product_id)
            if base_prod:
                rel = related_products(db, base_prod, limit=limit * 2)
                purchased = set()
                if user:
                    purchased = set(db.scalars(select(OrderItem.product_id).join(Order).where(Order.user_id == user.id)).all())
                items = []
                for rel_p in rel:
                    if rel_p.id in purchased:
                        continue
                    out = product_out(rel_p, db, base_url=request.base_url)
                    out["reason"] = {"code": "session_similar", "ref_product_id": last.product_id}
                    out["score"] = round(max(0.0, 1 - len(items) / max(1, limit)), 4)
                    items.append(out)
                    if len(items) >= limit:
                        break
                if items:
                    return {"items": items}

    from app.ranking import recommendations as _recommendations
    guest_token = request.headers.get("x-guest-token")
    items = _recommendations(db, user=user, guest_token=guest_token, limit=max(1, min(50, limit)), base_url=str(request.base_url))
    return {"items": items}


@router.post("/api/v1/search/events/click", status_code=201)
def search_click_event(body: dict, request: Request, db: Session = Depends(get_db), user=Depends(get_optional_user)):
    pid = body.get("product_id")
    if pid is None or not db.get(Product, int(pid)):
        raise AppError(404, "product_not_found", "Product not found")
    _log_search_event(db, request, user, body.get("query") or "", 0, clicked_product_id=int(pid))
    return {"ok": True}


@router.get("/api/v1/stores")
def list_stores(request: Request, db: Session = Depends(get_db), user=Depends(get_optional_user), page: int = Query(default=1), limit: int = Query(default=20)):
    page, limit = paginate_params(page, limit)
    q = select(SellerProfile).where(SellerProfile.status == "approved")
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(SellerProfile.store_name).offset((page - 1) * limit).limit(limit)).all()
    counts = {}
    if rows:
        counts = dict(db.execute(select(Product.seller_id, func.count(Product.id)).where(Product.seller_id.in_([r.id for r in rows]), Product.status == "published").group_by(Product.seller_id)).all())
    from app.models import Follow as _Follow
    fcounts = {}
    if rows:
        fcounts = dict(db.execute(select(_Follow.seller_profile_id, func.count(_Follow.id)).where(_Follow.seller_profile_id.in_([r.id for r in rows])).group_by(_Follow.seller_profile_id)).all())
    _uid = user.id if user else None
    followed = set()
    if _uid:
        followed = set(db.scalars(select(_Follow.seller_profile_id).where(_Follow.follower_id == _uid)).all())
    items = [{"id": s.id, "store_name": s.store_name, "slug": s.slug, "description": s.description, "logo_url": abs_url(s.logo_url, request.base_url), "cover_url": abs_url(s.cover_url, request.base_url), "wilaya": s.wilaya, "product_count": counts.get(s.id, 0), "follower_count": fcounts.get(s.id, 0), "is_following": s.id in followed} for s in rows]
    return paged(items, total, page, limit)


@router.get("/api/v1/stores/{slug}")
def store_detail(slug: str, request: Request, db: Session = Depends(get_db), user=Depends(get_optional_user), page: int = Query(default=1), limit: int = Query(default=20)):
    from app.models import Follow as _Follow
    s = db.scalar(select(SellerProfile).where(SellerProfile.slug == slug, SellerProfile.status == "approved"))
    if not s:
        raise AppError(404, "store_not_found", "Store not found")
    page, limit = paginate_params(page, limit)
    q = product_query(db).where(Product.seller_id == s.id)
    total = db.scalar(select(func.count()).select_from(q.subquery())) or 0
    rows = db.scalars(q.order_by(Product.created_at.desc()).offset((page - 1) * limit).limit(limit)).unique().all()
    return {"id": s.id, "store_name": s.store_name, "slug": s.slug, "description": s.description, "logo_url": abs_url(s.logo_url, request.base_url), "cover_url": abs_url(s.cover_url, request.base_url), "wilaya": s.wilaya, "product_count": total, "follower_count": db.scalar(select(func.count(_Follow.id)).where(_Follow.seller_profile_id == s.id)) or 0, "is_following": bool(user and db.scalar(select(_Follow.id).where(_Follow.follower_id == user.id, _Follow.seller_profile_id == s.id))), "products": paged([product_out(p, db, base_url=request.base_url) for p in rows], total, page, limit)}


@router.get("/api/v1/search/suggestions")
def suggestions(request: Request, q: str = Query(default=""), db: Session = Depends(get_db), user=Depends(get_optional_user)):
    if not q.strip():
        return {"items": []}
    from app.ranking import normalize_text, tokenize, search_relevance
    like = f"%{q.strip()}%"
    rows = db.scalars(product_query(db).where(or_(cast(Product.title, String).ilike(like), Product.sku.ilike(like))).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    # trigram typo-tolerant additions (pg_trgm over maintained search_text)
    try:
        have = {p.id for p in rows}
        with db.begin_nested():
            tri_ids = db.scalars(text(
                "SELECT id FROM products WHERE search_text IS NOT NULL AND similarity(search_text, :q) > 0.08 "
                "ORDER BY similarity(search_text, :q) DESC LIMIT 10"
            ), {"q": normalize_text(q)}).all()
        extra = []
        for pid in tri_ids:
            if pid not in have:
                rows.append(db.scalar(product_query(db).where(Product.id == pid)))
        rows = [p for p in rows if p]
    except Exception:
        pass
    tokens = tokenize(q)
    rows.sort(key=lambda p: (search_relevance(p, tokens, normalize_text(q)), p.sales_count or 0), reverse=True)
    _log_search_event(db, request, user, q, len(rows))
    items = []
    for p in rows[:10]:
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
    from app.services import now_utc
    rows = db.scalars(product_query(db).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    # Real popular searches from logged search_events (last 30 days, count>=2);
    # curated fallback (top product titles) only when no event data exists.
    cutoff = now_utc() - timedelta(days=30)
    real = db.execute(
        select(SearchEvent.query_normalized, func.count().label("n"))
        .where(SearchEvent.created_at >= cutoff, SearchEvent.query_normalized != "")
        .group_by(SearchEvent.query_normalized).having(func.count() >= 2).order_by(func.count().desc()).limit(10)
    ).all()
    if real:
        terms = [q for q, _n in real]
    else:
        terms = [localized(p.title) for p in rows if localized(p.title)]
    cats = db.scalars(select(Category).where(Category.is_active == True).order_by(Category.sort_order).limit(10)).all()
    return {"terms": terms, "categories": [{"id": c.id, "slug": c.slug, "names": c.names} for c in cats], "products": [product_out(p, db, base_url=request.base_url) for p in rows]}


@router.get("/api/v1/home")
def home(request: Request, response: Response, db: Session = Depends(get_db), user=Depends(get_optional_user)):
    # Short-TTL in-process cache (HOME_CACHE_TTL_SECONDS). Key includes base URL
    # (absolutized media URLs vary by host) + all query params + cache version;
    # admin/seller mutations bump the version via invalidate_home_cache().
    from app.config import get_settings
    from app.home_cache import get_home_cache, set_home_cache, home_cache_key
    ttl = get_settings().home_cache_ttl_seconds
    # picked_for_you varies by authenticated user -> user segment in the key
    cache_key = home_cache_key(f"{request.base_url}|u{user.id if user else 0}", request.query_params)
    if ttl and ttl > 0:
        cached = get_home_cache(cache_key)
        if cached is not None:
            response.headers["X-Cache"] = "HIT"
            return cached
    response.headers["X-Cache"] = "MISS"
    banners = db.scalars(select(Banner).where(Banner.is_active == True).order_by(Banner.sort_order)).all()
    featured = db.scalars(product_query(db).where(Product.is_featured == True).order_by(Product.sales_count.desc()).limit(10)).unique().all()
    # Trending = 30-day velocity (units sold), tie-break total sales (see ranking.velocity_map)
    from app.ranking import trending_products
    trending = trending_products(db, limit=10)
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
    if user:
        # Authenticated: personalized hybrid recommendations (reason/score kept, harmless extras)
        from app.ranking import recommendations as _recs
        picked_for_you = _recs(db, user=user, limit=8, base_url=str(request.base_url))
    else:
        picked_q = db.scalars(product_query(db).order_by(Product.rating_sum.desc(), Product.created_at.desc()).limit(10)).unique().all()
        picked_for_you = [product_out(p, db, base_url=request.base_url) for p in picked_q]
    payload = {
        "banners": [{"id": b.id, "title": b.title, "image_url": abs_url(b.image_url, request.base_url), "link_url": b.link_url, "starts_at": b.starts_at.isoformat() if b.starts_at else None, "ends_at": b.ends_at.isoformat() if b.ends_at else None} for b in banners],
        "categories": category_tree(db, base_url=request.base_url)[:20],
        "featured": [product_out(p, db, base_url=request.base_url) for p in featured],
        "trending": [product_out(p, db, base_url=request.base_url) for p in trending],
        "limited_offers": [product_out(p, db, base_url=request.base_url) for p in offers],
        "collections": coll_out,
        "recommended": [product_out(p, db, base_url=request.base_url) for p in recommended],
        "picked_for_you": picked_for_you,
    }
    set_home_cache(cache_key, payload, ttl)
    return payload
