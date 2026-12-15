import uuid
from datetime import datetime, timedelta, timezone

from sqlalchemy import select, func

from app.database import SessionLocal
from app.models import Order, OrderItem, Product, ProductView
from conftest import H, register_user, make_admin, make_seller, make_product, make_category


def _db_update_product(pid, **kw):
    db = SessionLocal()
    try:
        p = db.get(Product, pid)
        for k, v in kw.items():
            setattr(p, k, v)
        db.commit()
    finally:
        db.close()


def _insert_order(db, user_id, seller_id, items, status="delivered", payment_status="paid_sandbox", method="sandbox", when=None):
    total = sum(q * price for _, q, price in items)
    o = Order(user_id=user_id, seller_id=seller_id, order_number=f"VX-{uuid.uuid4().hex[:10].upper()}",
              checkout_group_id=uuid.uuid4().hex, status=status, payment_status=payment_status,
              payment_method=method, delivery_method="standard", subtotal_minor=total,
              discount_minor=0, delivery_fee_minor=0, total_minor=total, address_snapshot={},
              created_at=when or datetime.now(timezone.utc), updated_at=when or datetime.now(timezone.utc))
    db.add(o); db.flush()
    for pid, qty, price in items:
        db.add(OrderItem(order_id=o.id, product_id=pid, variant_id=1, seller_id=seller_id,
                         title_snapshot={}, variant_snapshot={}, sku_snapshot="X",
                         unit_price_minor=price, quantity=qty, total_minor=qty * price))
    db.flush()
    return o


def _cluster(client):
    """Phone cluster (P1+C1 bought together by 3 users) vs kitchen cluster (U1+U2)."""
    admin = make_admin(client)
    seller = make_seller(client)
    cats = {n: make_category(client, admin["token"], slug=f"{n}-{uuid.uuid4().hex[:6]}") for n in ("phones", "kitchen", "accessories")}
    p1 = make_product(client, seller, price_minor=5000000, stock=10, category_id=cats["phones"]["id"], title_en="Smartphone Alpha Phone")
    c1 = make_product(client, seller, price_minor=500000, stock=10, category_id=cats["accessories"]["id"], title_en="Smartphone Alpha Case Cover")
    h1 = make_product(client, seller, price_minor=2000000, stock=10, category_id=cats["phones"]["id"], title_en="Wireless Headphones Pro")
    u1 = make_product(client, seller, price_minor=300000, stock=10, category_id=cats["kitchen"]["id"], title_en="Kitchen Utensils Set")
    u2 = make_product(client, seller, price_minor=400000, stock=10, category_id=cats["kitchen"]["id"], title_en="Frying Pan")
    # filler phone products with real velocity (bought by all cluster users) so the
    # catalog is realistic and the unrelated kitchen cluster must earn top-3, not fill it
    fillers = [make_product(client, seller, price_minor=1000000 + i * 100000, stock=10, category_id=cats["phones"]["id"], title_en=f"Zone Phone Model {i}") for i in range(3)]
    target = register_user(client, "target")
    others = [register_user(client, f"cluster{i}") for i in range(3)]
    kitchen_user = register_user(client, "kitchen")
    db = SessionLocal()
    try:
        for u in others:
            _insert_order(db, u["id"], seller["seller_id"], [(p1["id"], 1, 5000000), (c1["id"], 1, 500000)])
            for f in fillers:
                _insert_order(db, u["id"], seller["seller_id"], [(f["id"], 1, f["price_minor"])])
        _insert_order(db, kitchen_user["id"], seller["seller_id"], [(u1["id"], 1, 300000), (u2["id"], 1, 400000)])
        _insert_order(db, target["id"], seller["seller_id"], [(p1["id"], 1, 5000000)])
        db.commit()
    finally:
        db.close()
    return {"admin": admin, "seller": seller, "target": target, "P1": p1, "C1": c1, "H1": h1, "U1": u1, "U2": u2}


def test_search_title_match_beats_popular_generic(client):
    seller = make_seller(client)
    generic = make_product(client, seller, price_minor=10000, stock=5, title_en="Generic Product")
    _db_update_product(generic["id"], sales_count=10000, description={"en": "great red shoes for everyone"})
    exact = make_product(client, seller, price_minor=10000, stock=5, title_en="Red Shoes Deluxe")
    _db_update_product(exact["id"], sales_count=0)
    r = client.get("/api/v1/products", params={"search": "red shoes", "limit": 10})
    assert r.status_code == 200, r.text
    ids = [i["id"] for i in r.json()["items"]]
    assert ids and ids[0] == exact["id"]


def test_search_fts_title_beats_description_only(client):
    seller = make_seller(client)
    title_p = make_product(client, seller, price_minor=10000, stock=5, title_en="Blue Hat")
    desc_p = make_product(client, seller, price_minor=10000, stock=5, title_en="Plain Cap")
    _db_update_product(title_p["id"], sales_count=5)
    _db_update_product(desc_p["id"], sales_count=5, description={"en": "looks like a blue hat in summer"})
    r = client.get("/api/v1/products", params={"search": "blue hat", "limit": 10})
    ids = [i["id"] for i in r.json()["items"]]
    assert ids[0] == title_p["id"]


def test_search_typo_finds_headphones(client):
    seller = make_seller(client)
    hp = make_product(client, seller, price_minor=2000000, stock=5, title_en="Wireless Headphones")
    r = client.get("/api/v1/products", params={"search": "headphonez", "limit": 10})
    assert r.status_code == 200
    assert hp["id"] in [i["id"] for i in r.json()["items"]]


def test_related_excludes_self_and_oos_token_overlap_first(client):
    admin = make_admin(client); seller = make_seller(client)
    cat = make_category(client, admin["token"])
    target = make_product(client, seller, price_minor=100000, stock=5, category_id=cat["id"], title_en="Smartphone Alpha Phone")
    overlap = make_product(client, seller, price_minor=110000, stock=5, category_id=cat["id"], title_en="Smartphone Alpha Max")
    generic = make_product(client, seller, price_minor=100000, stock=5, category_id=cat["id"], title_en="Plain Stand Holder")
    oos = make_product(client, seller, price_minor=100000, stock=0, category_id=cat["id"], title_en="Smartphone Alpha Ultra")
    r = client.get(f"/api/v1/products/{target['id']}/related", params={"limit": 10})
    assert r.status_code == 200, r.text
    ids = [i["id"] for i in r.json()["items"]]
    assert target["id"] not in ids and oos["id"] not in ids
    assert ids[0] == overlap["id"]


def test_product_view_throttle_and_guest(client):
    seller = make_seller(client); user = register_user(client, "viewer")
    p = make_product(client, seller, stock=5)
    r1 = client.post(f"/api/v1/products/{p['id']}/view", headers=H(user["token"]))
    assert r1.status_code == 200 and r1.json()["recorded"] is True
    r2 = client.post(f"/api/v1/products/{p['id']}/view", headers=H(user["token"]))
    assert r2.status_code == 200 and r2.json()["recorded"] is False and r2.json()["throttled"] is True
    r3 = client.post(f"/api/v1/products/{p['id']}/view", headers={"X-Guest-Token": "guest-abc-123"})
    assert r3.json()["recorded"] is True
    r4 = client.post(f"/api/v1/products/{p['id']}/view", headers={"X-Guest-Token": "guest-abc-123"})
    assert r4.json()["throttled"] is True
    db = SessionLocal()
    try:
        n = db.scalar(select(func.count()).select_from(select(ProductView).where(ProductView.product_id == p["id"]).subquery()))
        assert n == 2
    finally:
        db.close()


def test_recommendations_cluster_copurchase_top3_and_exclusions(client):
    fx = _cluster(client)
    r = client.get("/api/v1/recommendations", params={"limit": 12}, headers=H(fx["target"]["token"]))
    assert r.status_code == 200, r.text
    items = r.json()["items"]
    ids = [i["id"] for i in items]
    assert fx["C1"]["id"] in ids[:3], ids
    assert fx["U2"]["id"] not in ids[:3] and fx["U1"]["id"] not in ids[:3]
    assert fx["P1"]["id"] not in ids  # already purchased (delivered) excluded
    case = next(i for i in items if i["id"] == fx["C1"]["id"])
    assert case["reason"]["code"] == "co_purchase" and case["reason"].get("ref_product_id") == fx["P1"]["id"]
    assert 0 <= case["score"] <= 1 and set(case["signals"]) >= {"content", "collaborative", "popularity"}
    assert all("reason" in i and "score" in i for i in items)


def test_recommendations_cold_start_trending(client):
    fx = _cluster(client)
    r = client.get("/api/v1/recommendations", params={"limit": 5})
    assert r.status_code == 200, r.text
    items = r.json()["items"]
    assert items and items[0]["id"] == fx["P1"]["id"]  # highest 30d velocity (4 units)
    assert items[0]["reason"]["code"] in ("trending", "popular")


def test_popular_searches_from_logged_events(client):
    seller = make_seller(client)
    make_product(client, seller, title_en="Wireless Headphones", stock=5)
    u1 = register_user(client, "s1"); u2 = register_user(client, "s2")
    for tok in (u1["token"], u2["token"]):
        r = client.get("/api/v1/products", params={"search": "wireless headphones"}, headers=H(tok))
        assert r.status_code == 200
    r = client.get("/api/v1/search/popular")
    assert r.status_code == 200 and r.json()["terms"] and r.json()["terms"][0] == "wireless headphones"


def test_ranking_weights_validation(client):
    admin = make_admin(client)
    r = client.put("/api/v1/admin/settings", headers=H(admin["token"]), json={"ranking_weights": {"content": 5}})
    assert r.status_code == 422
    r = client.put("/api/v1/admin/settings", headers=H(admin["token"]), json={"ranking_weights": {"bogus": 0.5}})
    assert r.status_code == 422
    r = client.put("/api/v1/admin/settings", headers=H(admin["token"]), json={"ranking_weights": {"content": 0, "collaborative": 0}})
    # remaining defaults keep sum > 0 -> normalized full dict stored
    assert r.status_code == 200 and r.json()["ranking_weights"]["content"] == 0.0


def test_recommendations_history_without_cooccurrence_no_500(client):
    """Regression: history product with NO co-purchase neighbours crashed
    recommendations (dict.most_common). Mirror of the live ?limit=4 500."""
    seller = make_seller(client)
    lonely = make_product(client, seller, price_minor=10000, stock=5, title_en="Lonely Purchase")
    other = make_product(client, seller, price_minor=20000, stock=5, title_en="Lonely Purchase Accessory")
    user = register_user(client, "lonely")
    db = SessionLocal()
    try:
        _insert_order(db, user["id"], seller["seller_id"], [(lonely["id"], 1, 10000)])  # single-item order: no co-occurrence
        db.commit()
    finally:
        db.close()
    # wishlist + view history too (profile paths)
    assert client.post("/api/v1/wishlist/items", headers=H(user["token"]), json={"product_id": other["id"]}).status_code == 201
    assert client.post(f"/api/v1/products/{other['id']}/view", headers=H(user["token"])).json()["recorded"] is True
    r = client.get("/api/v1/recommendations", params={"limit": 4}, headers=H(user["token"]))
    assert r.status_code == 200, r.text
    assert lonely["id"] not in [i["id"] for i in r.json()["items"]]  # delivered-purchased excluded


def test_home_picked_for_you_personalized(client):
    fx = _cluster(client)
    r = client.get("/api/v1/home", headers=H(fx["target"]["token"]))
    assert r.status_code == 200
    picked_ids = [i["id"] for i in r.json()["picked_for_you"]]
    assert fx["C1"]["id"] in picked_ids or fx["H1"]["id"] in picked_ids
    guest = client.get("/api/v1/home")
    assert guest.status_code == 200 and isinstance(guest.json()["picked_for_you"], list)
