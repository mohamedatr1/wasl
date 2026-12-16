"""Ultimate pass: URL-scheme validation, CORS methods, click boost, co-view."""
import uuid

from conftest import H, make_admin, make_category, make_product, make_seller, register_user


def test_media_url_scheme_validated(client):
    seller = make_seller(client)
    sku = "URLCHK-" + uuid.uuid4().hex[:8].upper()
    payload = {
        "title": {"en": "Scheme Test", "fr": "Test", "ar": "منتج"},
        "description": {"en": "d", "fr": "d", "ar": "d"},
        "sku": sku, "status": "draft", "condition": "new",
        "variants": [{"sku": sku + "-V1", "attributes": {"c": "x"}, "price_minor": 1000, "stock_quantity": 1, "is_default": True}],
        "media": [{"url": "javascript:alert(1)"}],
    }
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json=payload)
    assert r.status_code == 422, r.text
    payload["media"] = [{"url": "/assets/demo-images/detail/x.webp"}]
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json=payload)
    assert r.status_code == 201, r.text


def test_avatar_url_scheme_validated(client):
    u = register_user(client, "avatar")
    r = client.patch("/api/v1/auth/me", headers=H(u["token"]), json={"avatar_url": "ftp://bad.example/x.png"})
    assert r.status_code == 422, r.text
    r = client.patch("/api/v1/auth/me", headers=H(u["token"]), json={"avatar_url": "/assets/demo-images/thumbs/x.webp"})
    assert r.status_code == 200, r.text


def test_cors_rejects_trace_method(client):
    r = client.options(
        "/api/v1/products",
        headers={"Origin": "http://localhost:3000", "Access-Control-Request-Method": "TRACE"},
    )
    allowed = r.headers.get("access-control-allow-methods", "")
    assert "TRACE" not in allowed.upper()


def test_search_click_boost_and_coview(client):
    from app.database import SessionLocal
    from app.models import SearchEvent
    from app.services import now_utc

    admin = make_admin(client)
    seller = make_seller(client)
    cat_a = make_category(client, admin["token"])
    cat_b = make_category(client, admin["token"])
    a = make_product(client, seller, category_id=cat_a["id"], title_en="Alpha Gadget Deluxe")
    b = make_product(client, seller, category_id=cat_b["id"], title_en="Alpha Gadget")

    # Logged clicks for the exact normalized query boost B.
    db = SessionLocal()
    try:
        for _ in range(6):
            db.add(SearchEvent(user_id=None, guest_token="boost-test", query_normalized="alpha gadget",
                                results_count=2, clicked_product_id=b["id"], created_at=now_utc()))
        db.commit()
    finally:
        db.close()

    r = client.get("/api/v1/products?search=" + "alpha gadget" + "&limit=5")
    assert r.status_code == 200, r.text
    ids = [p["id"] for p in r.json()["items"]]
    assert b["id"] in ids
    assert ids.index(b["id"]) < ids.index(a["id"])

    # Co-view: same buyer views A (cat A) and B (cat B); related(A) must
    # surface B via co-view even though categories differ.
    buyer = register_user(client, "coview")
    assert client.post(f"/api/v1/products/{a['id']}/view", headers=H(buyer["token"])).status_code in (200, 201)
    assert client.post(f"/api/v1/products/{b['id']}/view", headers=H(buyer["token"])).status_code in (200, 201)
    r = client.get(f"/api/v1/products/{a['id']}/related?limit=12")
    assert r.status_code == 200, r.text
    related_ids = [p["id"] for p in r.json()["items"]]
    assert b["id"] in related_ids, related_ids
