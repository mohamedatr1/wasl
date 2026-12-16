"""Deterministic ranking / recommendation / search layer. NO ML models, no
external services — every score is an explainable weighted sum of documented
signals (see README "Algorithms" section for the full table).

Signals (all deterministic, computed from Postgres rows):
  * search_relevance  — token/phrase/brand/category/description matches + popularity
  * FTS rank (ts_rank_cd, weights A/B/C) and pg_trgm similarity as SQL fallbacks/boosts
  * TF-IDF cosine over normalized title+brand+category tokens (+ price bucket)
  * item-item co-occurrence cosine over purchase orders (collaborative)
  * category affinity (purchases 3 / wishlist 2 / views 1, views decayed 30d half-life)
  * trending velocity (units sold in last 30 days) and raw popularity (log sales)

Blend weights are runtime-tunable via the platform setting `ranking_weights`
(children: content, collaborative, popularity, velocity, affinity), validated
on read (fallback to defaults) and on admin write (422 on bad shape).
"""
import copy
import difflib
import math
import re
import threading
import time
import unicodedata
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone

from sqlalchemy import select, func, text

from app.models import (
    Order, OrderItem, Product, ProductVariant, ProductView, SellerProfile,
    WishlistItem,
)

DEFAULT_WEIGHTS = {"content": 0.30, "collaborative": 0.30, "popularity": 0.15, "velocity": 0.15, "affinity": 0.10}

STOPWORDS = {
    "the", "a", "an", "and", "or", "for", "with", "of", "le", "la", "les", "des", "de",
    "et", "pour", "avec", "au", "aux", "un", "une", "في", "من", "إلى", "على",
}


# ---------------------------------------------------------------- text utils

def normalize_text(value) -> str:
    s = unicodedata.normalize("NFKD", str(value or "").lower())
    s = "".join(c for c in s if not unicodedata.combining(c))
    return " ".join(re.findall(r"[a-z0-9\u0600-\u06ff]+", s))


def tokenize(value) -> list:
    return normalize_text(value).split()


def _loc_texts(value) -> list:
    if isinstance(value, dict):
        return [normalize_text(v) for v in value.values() if v]
    if value:
        return [normalize_text(value)]
    return []


def _now():
    return datetime.now(timezone.utc)


def product_rating(p) -> float:
    return (p.rating_sum / p.rating_count) if p.rating_count else 0.0


def product_min_price(p):
    prices = [v.price_minor for v in (p.variants or []) if v.is_active]
    return min(prices) if prices else None


def product_in_stock(p) -> bool:
    return any(v.is_active and v.stock_quantity > 0 for v in (p.variants or []))


# ---------------------------------------------------------------- search text maintenance

def _ts_parts(product):
    title = " ".join(_loc_texts(product.title))
    brand_name = normalize_text(product.brand.name) if getattr(product, "brand", None) else ""
    cat_names = " ".join(_loc_texts(product.category.names)) if getattr(product, "category", None) else ""
    b_part = " ".join(x for x in (brand_name, cat_names) if x)
    desc = " ".join(_loc_texts(product.description))
    return title, b_part, desc


def refresh_search_tsv(db, product):
    """Maintain products.search_text (trigram) + search_tsv (A=title, B=brand/category, C=description)."""
    if product is None or product.id is None:
        return
    # relationships may be unloaded on flush-only instances; load explicitly
    brand = product.brand
    category = product.category
    title, b_part, desc = _ts_parts(product)
    full = " ".join(x for x in (title, b_part, desc) if x)
    db.execute(text(
        "UPDATE products SET search_text = :full, "
        "search_tsv = setweight(to_tsvector('simple', :a), 'A') "
        "|| setweight(to_tsvector('simple', :b), 'B') "
        "|| setweight(to_tsvector('simple', :c), 'C') "
        "WHERE id = :id"
    ), {"full": full, "a": title or " ", "b": b_part or " ", "c": desc or " ", "id": product.id})


# ---------------------------------------------------------------- relevance (brief weights)

def search_relevance(product, tokens, phrase="") -> float:
    """Documented relevance score:
    title token +5/token (fuzzy token ratio>=0.8: +3), exact phrase in title +8,
    brand match +3/token, category-name match +2/token, description +1/token,
    popularity log1p(sales)*0.5, rating*0.5, freshness 0.5^(days/90) in [0,1],
    in-stock +1, out-of-stock -3."""
    if not tokens:
        return 0.0
    title_texts = _loc_texts(product.title)
    title_joined = " ".join(title_texts)
    desc_joined = " ".join(_loc_texts(product.description))
    brand_text = normalize_text(product.brand.name) if getattr(product, "brand", None) else ""
    cat_text = " ".join(_loc_texts(product.category.names)) if getattr(product, "category", None) else ""
    score = 0.0
    if phrase and len(phrase) > 2 and phrase in title_joined:
        score += 8.0
    title_words = title_joined.split()
    for tok in tokens:
        if tok in title_words or tok in title_joined:
            score += 5.0
        elif title_words and difflib.get_close_matches(tok, title_words, n=1, cutoff=0.8):
            score += 3.0  # typo tolerance (fuzzy token)
        if tok and tok in brand_text:
            score += 3.0
        if tok and tok in cat_text:
            score += 2.0
        if tok and tok in desc_joined:
            score += 1.0
    score += math.log1p(product.sales_count or 0) * 0.5
    score += product_rating(product) * 0.5
    if product.created_at:
        created = product.created_at if product.created_at.tzinfo else product.created_at.replace(tzinfo=timezone.utc)
        days = max(0.0, (_now() - created).total_seconds() / 86400.0)
        score += 0.5 ** (days / 90.0)  # in (0, 1]
    score += 1.0 if product_in_stock(product) else -3.0
    return score


def text_hit(product, tokens, phrase="") -> bool:
    """True when any token/phrase textually hits title/brand/category/description."""
    if not tokens:
        return False
    title_joined = " ".join(_loc_texts(product.title))
    if phrase and len(phrase) > 2 and phrase in title_joined:
        return True
    brand_text = normalize_text(product.brand.name) if getattr(product, "brand", None) else ""
    cat_text = " ".join(_loc_texts(product.category.names)) if getattr(product, "category", None) else ""
    all_text = " ".join([title_joined, brand_text, cat_text, " ".join(_loc_texts(product.description))])
    words = all_text.split()
    for tok in tokens:
        if tok in all_text:
            return True
        if words and difflib.get_close_matches(tok, words, n=1, cutoff=0.8):
            return True
    return False


# ---------------------------------------------------------------- TF-IDF content vectors

_tfidf_lock = threading.Lock()
_tfidf_cache = {"version": -1, "vectors": {}, "idf": {}}
_tfidf_version = 0


def invalidate_tfidf():
    global _tfidf_version
    with _tfidf_lock:
        _tfidf_version += 1
        _tfidf_cache["vectors"] = {}
        _tfidf_cache["idf"] = {}
        _tfidf_cache["version"] = -1


def _content_tokens(product) -> Counter:
    counts = Counter()
    for t in _loc_texts(product.title):
        for tok in t.split():
            if tok not in STOPWORDS:
                counts[tok] += 2  # title terms weighted double
    if getattr(product, "brand", None):
        for tok in tokenize(product.brand.name):
            if tok not in STOPWORDS:
                counts[tok] += 1
    if getattr(product, "category", None):
        for t in _loc_texts(product.category.names):
            for tok in t.split():
                if tok not in STOPWORDS:
                    counts[tok] += 1
    price = product_min_price(product)
    if price is not None:
        counts[f"pb{price // 500000}"] += 1  # 5000 DZD price bucket
    return counts


def _published_query(db):
    from sqlalchemy.orm import selectinload
    return (select(Product).options(selectinload(Product.variants), selectinload(Product.brand), selectinload(Product.category), selectinload(Product.seller))
            .join(SellerProfile, SellerProfile.id == Product.seller_id)
            .where(Product.status == "published", SellerProfile.status == "approved"))


def get_tfidf(db):
    with _tfidf_lock:
        if _tfidf_cache["version"] == _tfidf_version and _tfidf_cache["vectors"]:
            return _tfidf_cache["vectors"], _tfidf_cache["idf"]
    products = db.scalars(_published_query(db).order_by(Product.id).limit(5000)).unique().all()
    n = max(1, len(products))
    df = Counter()
    token_counts = {}
    for p in products:
        c = _content_tokens(p)
        token_counts[p.id] = c
        for tok in c:
            df[tok] += 1
    idf = {tok: math.log((1 + n) / (1 + cnt)) + 1.0 for tok, cnt in df.items()}
    vectors = {}
    for pid, c in token_counts.items():
        vec = {tok: (1.0 + math.log(cnt)) * idf[tok] for tok, cnt in c.items() if cnt > 0}
        norm = math.sqrt(sum(v * v for v in vec.values())) or 1.0
        vectors[pid] = {tok: v / norm for tok, v in vec.items()}
    with _tfidf_lock:
        _tfidf_cache["vectors"] = vectors
        _tfidf_cache["idf"] = idf
        _tfidf_cache["version"] = _tfidf_version
    return vectors, idf


def _product_vector(db, product, vectors, idf):
    if product.id in vectors:
        return vectors[product.id]
    # product not in published index (e.g. just created): build on the fly with current idf
    c = _content_tokens(product)
    vec = {tok: (1.0 + math.log(cnt)) * idf.get(tok, 1.0) for tok, cnt in c.items() if cnt > 0}
    norm = math.sqrt(sum(v * v for v in vec.values())) or 1.0
    return {tok: v / norm for tok, v in vec.items()}


def cosine(a: dict, b: dict) -> float:
    if not a or not b:
        return 0.0
    if len(a) > len(b):
        a, b = b, a
    return sum(v * b.get(tok, 0.0) for tok, v in a.items())


def related_products(db, product, limit=12):
    """Content-based related: TF-IDF cosine over same/sibling-category candidates (cap 500)."""
    limit = max(1, min(50, int(limit)))
    vectors, idf = get_tfidf(db)
    target_vec = _product_vector(db, product, vectors, idf)
    if not target_vec:
        return []
    q = _published_query(db).where(Product.id != product.id)
    if product.category_id:
        parent_id = product.category.parent_id if getattr(product, "category", None) else None
        sibling_ids = []
        if parent_id is not None:
            from app.models import Category
            sibling_ids = db.scalars(select(Category.id).where(Category.parent_id == parent_id)).all()
        from sqlalchemy import or_
        conds = [Product.category_id == product.category_id]
        if sibling_ids:
            conds.append(Product.category_id.in_(sibling_ids))
        q = q.where(or_(*conds))
    elif product.brand_id:
        q = q.where(Product.brand_id == product.brand_id)
    candidates = db.scalars(q.order_by(Product.sales_count.desc()).limit(500)).unique().all()
    candidates = [p for p in candidates if product_in_stock(p)]
    scored = []
    for cand in candidates:
        cv = _product_vector(db, cand, vectors, idf)
        scored.append((cosine(target_vec, cv), cand.sales_count or 0, -cand.id, cand))
    scored.sort(key=lambda x: (x[0], x[1], x[2]), reverse=True)
    result = [c for _, _, _, c in scored[:limit]]
    # Co-view blend: shoppers who viewed this product also viewed X (30d).
    try:
        from app.models import ProductView
        from app.services import now_utc as _now_utc
        cutoff = _now_utc() - timedelta(days=30)
        viewers = db.execute(
            select(ProductView.user_id, ProductView.guest_token)
            .where(ProductView.product_id == product.id, ProductView.created_at >= cutoff)
            .limit(300)
        ).all()
        co_counts = {}
        seen_pairs = set()
        for uid, gt in viewers:
            if uid:
                cond = ProductView.user_id == uid
                who = ("u", uid)
            elif gt:
                cond = ProductView.guest_token == gt
                who = ("g", gt)
            else:
                continue
            for other_id in db.scalars(
                select(ProductView.product_id).where(
                    cond, ProductView.product_id != product.id, ProductView.created_at >= cutoff)
            ).all():
                key = (who, other_id)
                if key in seen_pairs:
                    continue
                seen_pairs.add(key)
                co_counts[other_id] = co_counts.get(other_id, 0) + 1
        have = {p.id for p in result}
        for other_id, _cnt in sorted(co_counts.items(), key=lambda kv: (-kv[1], kv[0])):
            if len(result) >= limit:
                break
            if other_id in have:
                continue
            cand = db.scalar(_published_query(db).where(Product.id == other_id))
            if cand and product_in_stock(cand):
                result.append(cand)
                have.add(other_id)
    except Exception:
        pass
    return result


# ---------------------------------------------------------------- velocity

def velocity_map(db, days=30):
    from app.services import now_utc as _now_utc  # local to avoid cycles at import time
    cutoff = _now_utc() - timedelta(days=days)
    rows = db.execute(
        select(OrderItem.product_id, func.coalesce(func.sum(OrderItem.quantity), 0))
        .join(Order, Order.id == OrderItem.order_id)
        .where(Order.created_at >= cutoff, Order.status.notin_(("cancelled", "returned", "pending_payment")))
        .group_by(OrderItem.product_id)
    ).all()
    return {pid: int(q) for pid, q in rows}


def trending_products(db, limit=10, days=30):
    vel = velocity_map(db, days=days)
    products = db.scalars(_published_query(db).limit(5000)).unique().all()
    products.sort(key=lambda p: (vel.get(p.id, 0), p.sales_count or 0, -p.id), reverse=True)
    return products[:limit]


# ---------------------------------------------------------------- weights

def validate_ranking_weights(value):
    """Validate/normalize a ranking_weights setting value. Raises ValueError on bad shape."""
    if not isinstance(value, dict):
        raise ValueError("ranking_weights must be an object")
    unknown = set(value) - set(DEFAULT_WEIGHTS)
    if unknown:
        raise ValueError(f"ranking_weights has unknown keys: {sorted(unknown)}")
    out = dict(DEFAULT_WEIGHTS)
    for k, v in value.items():
        if isinstance(v, bool) or not isinstance(v, (int, float)):
            raise ValueError(f"ranking_weights.{k} must be a number")
        if not (0 <= float(v) <= 1):
            raise ValueError(f"ranking_weights.{k} must be within 0..1")
        out[k] = float(v)
    if sum(out.values()) <= 0:
        raise ValueError("ranking_weights must sum to > 0")
    return out


def get_ranking_weights(db) -> dict:
    from app.services import get_effective_settings
    try:
        raw = get_effective_settings(db).get("ranking_weights")
        if raw is None:
            return dict(DEFAULT_WEIGHTS)
        return validate_ranking_weights(raw)
    except Exception:
        return dict(DEFAULT_WEIGHTS)


# ---------------------------------------------------------------- recommendations

_history_lock = threading.Lock()
_history_version = 0
_rec_cache = {}
REC_CACHE_TTL = 300


def bump_history_version():
    global _history_version
    with _history_lock:
        _history_version += 1


def _history(db, user_id, guest_token):
    delivered_purchased = set()
    purchase_counts = Counter()
    if user_id:
        rows = db.execute(
            select(OrderItem.product_id, func.count(func.distinct(OrderItem.order_id)))
            .join(Order, Order.id == OrderItem.order_id)
            .where(Order.user_id == user_id, Order.status == "delivered")
            .group_by(OrderItem.product_id)
        ).all()
        for pid, _cnt in rows:
            delivered_purchased.add(pid)
            purchase_counts[pid] += 1
    wishlist_ids = []
    if user_id:
        wishlist_ids = db.scalars(select(WishlistItem.product_id).where(WishlistItem.user_id == user_id)).all()
    view_weights = Counter()
    viewed_ids = []
    vq = select(ProductView.product_id, ProductView.created_at)
    if user_id:
        vq = vq.where(ProductView.user_id == user_id)
    elif guest_token:
        vq = vq.where(ProductView.guest_token == guest_token)
    else:
        vq = None
    if vq is not None:
        now = _now()
        for pid, created in db.execute(vq).all():
            age_days = max(0.0, (now - (created if created.tzinfo else created.replace(tzinfo=timezone.utc))).total_seconds() / 86400.0) if created else 0.0
            view_weights[pid] += 0.5 ** (age_days / 30.0)
            if pid not in viewed_ids:
                viewed_ids.append(pid)
    return delivered_purchased, purchase_counts, set(wishlist_ids), view_weights, viewed_ids


def _cooccurrence(db):
    """Item-item co-purchase cosine inputs from confirmed/shipped/delivered orders."""
    rows = db.execute(
        select(Order.user_id, OrderItem.product_id)
        .join(OrderItem, OrderItem.order_id == Order.id)
        .where(Order.status.in_(("confirmed", "shipped", "delivered")))
    ).all()
    product_users = defaultdict(set)
    order_products = defaultdict(set)  # (user_id, frozenset?) -> use per-order below instead
    # per-order product sets for co-counts
    rows2 = db.execute(
        select(OrderItem.order_id, Order.user_id, OrderItem.product_id)
        .join(Order, Order.id == OrderItem.order_id)
        .where(Order.status.in_(("confirmed", "shipped", "delivered")))
    ).all()
    per_order = defaultdict(set)
    for oid, uid, pid in rows2:
        product_users[pid].add(uid)
        per_order[oid].add(pid)
    co_counts = defaultdict(Counter)  # pid -> Counter(other_pid -> shared users count approximated by shared orders)
    for pids in per_order.values():
        for a in pids:
            for b in pids:
                if a != b:
                    co_counts[a][b] += 1
    return product_users, co_counts


def recommendations(db, user=None, guest_token=None, limit=12, base_url=None):
    """Hybrid recommendations with explainable reasons/scores. Deterministic."""
    from app.helpers import product_out
    limit = max(1, min(50, int(limit)))
    user_id = user.id if user else None
    weights = get_ranking_weights(db)
    cache_key = None
    if user_id or guest_token:
        viewer = f"u{user_id}" if user_id else f"g{guest_token}"
        import json as _json
        cache_key = f"{viewer}|{limit}|{base_url}|{_json.dumps(weights, sort_keys=True)}|h{_history_version}"
        with _history_lock:
            hit = _rec_cache.get(cache_key)
            if hit and hit[0] > time.monotonic():
                return copy.deepcopy(hit[1])

    delivered_purchased, purchase_counts, wishlist_ids, view_weights, viewed_ids = _history(db, user_id, guest_token)
    history_ids = set(purchase_counts) | wishlist_ids | set(view_weights)
    vectors, idf = get_tfidf(db)

    # user profile vector: purchases 3 (distinct), wishlist 2, views decayed (capped 3/product)
    profile = Counter()
    hist_weight = {}
    for pid in history_ids:
        w = 0.0
        if pid in purchase_counts:
            w += 3.0
        if pid in wishlist_ids:
            w += 2.0
        if pid in view_weights:
            w += min(3.0, view_weights[pid])
        hist_weight[pid] = w
    hist_products = {}
    if history_ids:
        for p in db.scalars(_published_query(db).where(Product.id.in_(history_ids))).unique().all():
            hist_products[p.id] = p
    for pid, w in hist_weight.items():
        p = hist_products.get(pid)
        if not p:
            continue
        vec = _product_vector(db, p, vectors, idf)
        for tok, v in vec.items():
            profile[tok] += w * v
    norm = math.sqrt(sum(v * v for v in profile.values())) or 1.0
    profile = {k: v / norm for k, v in profile.items()}

    # category affinity (weighted): purchases 3/cat, wishlist 2/cat, views 1*decay/cat
    aff = Counter()
    purch_aff = Counter()
    view_aff = Counter()

    def _cat_of(p):
        return p.category_id if p else None

    for pid in purchase_counts:
        c = _cat_of(hist_products.get(pid))
        if c:
            aff[c] += 3.0; purch_aff[c] += 3.0
    for pid in wishlist_ids:
        c = _cat_of(hist_products.get(pid))
        if c:
            aff[c] += 2.0; purch_aff[c] += 2.0
    for pid, w in view_weights.items():
        c = _cat_of(hist_products.get(pid))
        if c:
            aff[c] += w; view_aff[c] += w
    max_aff = max(aff.values()) if aff else 0.0
    purchase_prices = [product_min_price(hist_products[pid]) for pid in purchase_counts if pid in hist_products]
    purchase_prices = [x for x in purchase_prices if x is not None]
    avg_price = (sum(purchase_prices) / len(purchase_prices)) if purchase_prices else None

    product_users, co_counts = _cooccurrence(db)
    vel = velocity_map(db, days=30)
    max_vel = max(vel.values()) if vel else 0
    max_sales = db.scalar(select(func.max(Product.sales_count))) or 0

    # candidate generation (union, capped ~200)
    candidate_ids = []

    def _add(ids):
        for pid in ids:
            if pid not in candidate_ids and pid not in delivered_purchased:
                candidate_ids.append(pid)

    # co-purchase neighbors of history items
    for pid in history_ids:
        neigh = co_counts.get(pid, Counter())
        for other, _cnt in neigh.most_common(50):
            _add([other])
    # content-similar to profile
    if profile:
        scored = []
        for cand in db.scalars(_published_query(db).order_by(Product.sales_count.desc()).limit(500)).unique().all():
            if cand.id in delivered_purchased:
                continue
            cv = _product_vector(db, cand, vectors, idf)
            s = cosine(profile, cv)
            if s > 0:
                scored.append((s, cand.id))
        scored.sort(reverse=True)
        _add([pid for _, pid in scored[:100]])
    # category-affinity bestsellers
    for cat_id, _w in aff.most_common(3):
        rows = db.scalars(_published_query(db).where(Product.category_id == cat_id).order_by(Product.sales_count.desc()).limit(30)).unique().all()
        _add([p.id for p in rows])
    # trending velocity + popularity fill (also cold-start backbone)
    vel_sorted = sorted(vel.items(), key=lambda kv: (-kv[1], kv[0]))
    _add([pid for pid, _q in vel_sorted[:50]])
    _add([p.id for p in db.scalars(_published_query(db).order_by(Product.sales_count.desc()).limit(100)).unique().all()])
    candidate_ids = candidate_ids[:200]

    candidates = []
    if candidate_ids:
        fetched = db.scalars(_published_query(db).where(Product.id.in_(candidate_ids))).unique().all()
        by_id = {p.id: p for p in fetched}
        candidates = [by_id[pid] for pid in candidate_ids if pid in by_id and product_in_stock(by_id[pid]) and pid not in delivered_purchased]

    def _signals(cand):
        cv = _product_vector(db, cand, vectors, idf)
        content = cosine(profile, cv) if profile else 0.0
        collab = 0.0
        collab_ref = None
        for hid in history_ids:
            if hid == cand.id:
                continue
            both = product_users.get(cand.id, set()) & product_users.get(hid, set())
            denom = math.sqrt(len(product_users.get(cand.id, set())) * len(product_users.get(hid, set())))
            c = (len(both) / denom) if denom else 0.0
            if c > collab:
                collab = c; collab_ref = hid
        popularity = (math.log1p(cand.sales_count or 0) / math.log1p(max_sales)) if max_sales else 0.0
        velocity_n = (vel.get(cand.id, 0) / max_vel) if max_vel else 0.0
        cat = cand.category_id
        affinity = (aff.get(cat, 0.0) / max_aff) if (cat and max_aff) else 0.0
        # price-band affinity: small bonus folded into affinity signal presentation via content? keep separate internal
        price_bonus = 0.0
        if avg_price:
            cp = product_min_price(cand)
            if cp:
                price_bonus = max(0.0, 1.0 - abs(math.log((cp + 1) / (avg_price + 1))) / 2.0)
        return content, collab, collab_ref, popularity, velocity_n, affinity, price_bonus

    total_w = sum(weights.values()) or 1.0
    scored_items = []
    for cand in candidates:
        content, collab, collab_ref, popularity, velocity_n, affinity, price_bonus = _signals(cand)
        blended = (weights["content"] * content + weights["collaborative"] * collab + weights["popularity"] * popularity
                   + weights["velocity"] * velocity_n + weights["affinity"] * affinity) / total_w
        # price-band affinity nudges blended score slightly (documented in README)
        blended = blended * 0.95 + 0.05 * price_bonus * (weights["affinity"] / total_w if total_w else 0)
        score = max(0.0, min(1.0, blended))
        cat = cand.category_id
        if collab > 0 and collab >= content and collab >= affinity:
            reason = {"code": "co_purchase", "ref_product_id": collab_ref}
        elif affinity > 0:
            if cat and purch_aff.get(cat, 0) > 0:
                reason = {"code": "category_affinity"}
            elif cat and view_aff.get(cat, 0) > 0:
                reason = {"code": "recently_viewed_similar"}
            else:
                reason = {"code": "category_affinity"}
        elif velocity_n > 0:
            reason = {"code": "trending"}
        else:
            reason = {"code": "popular"}
        out = product_out(cand, db, base_url=base_url)
        out["reason"] = reason
        out["score"] = round(score, 4)
        out["signals"] = {
            "content": round(content, 4), "collaborative": round(collab, 4),
            "popularity": round(popularity, 4), "velocity": round(velocity_n, 4), "affinity": round(affinity, 4),
        }
        scored_items.append({"score": score, "cand": cand, "out": out})

    # MMR diversity re-rank: -0.3 per already-selected same brand, -0.15 same category
    selected = []
    remaining = list(scored_items)
    while remaining and len(selected) < limit:
        best = None
        best_adj = None
        for it in remaining:
            cand = it["cand"]
            adj = it["score"]
            for s in selected:
                if cand.brand_id and s["cand"].brand_id == cand.brand_id:
                    adj -= 0.3
                if cand.category_id and s["cand"].category_id == cand.category_id:
                    adj -= 0.15
            key = (adj, cand.sales_count or 0, -cand.id)
            if best_adj is None or key > best_adj:
                best_adj = key; best = it
        selected.append(best)
        remaining.remove(best)

    results = [s["out"] for s in selected]
    if cache_key:
        with _history_lock:
            _rec_cache[cache_key] = (time.monotonic() + REC_CACHE_TTL, copy.deepcopy(results))
    return results
