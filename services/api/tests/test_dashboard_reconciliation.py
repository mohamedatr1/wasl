import uuid

from conftest import H, register_user, make_admin, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart
from test_orders_reviews import place_cod_order, deliver
from app.database import SessionLocal
from app.models import User


def _promote_to_seller_without_profile(user_id):
    db = SessionLocal()
    try:
        u = db.get(User, user_id); u.role = "seller"; db.commit()
    finally:
        db.close()


def test_seller_store_get_and_put_web_payload(client):
    seller = make_seller(client)
    r = client.get("/api/v1/seller/store", headers=H(seller["token"]))
    assert r.status_code == 200, r.text
    store = r.json()
    assert store["slug"] == seller["slug"] and store["store_name"]

    payload = {
        "name": {"en": "My Store EN", "fr": "Ma Boutique", "ar": "متجري"},
        "name_en": "My Store EN", "name_fr": "Ma Boutique", "name_ar": "متجري",
        "store_name": "My Store EN",
        "description": {"en": "Great shop", "fr": "Belle boutique", "ar": "متجر جيد"},
        "slug": seller["slug"],
        "logo_url": "https://example.test/logo.png",
        "cover_url": "https://example.test/cover.jpg",
        "banner_url": "https://example.test/cover.jpg",
        "phone": "+213550000001", "phone_number": "+213550000001",
        "contact_email": "shop@example.test", "email": "shop@example.test",
        "address": "12 Rue Didouche", "city": "Alger", "country": "DZ",
        "website": "https://example.test",
    }
    r = client.put("/api/v1/seller/store", headers=H(seller["token"]), json=payload)
    assert r.status_code == 200, r.text
    out = r.json()
    assert out["store_name"] == "My Store EN"
    assert out["name"]["fr"] == "Ma Boutique" and out["name_ar"] == "متجري"
    assert out["description"]["en"] == "Great shop"
    assert out["contact_email"] == "shop@example.test" and out["email"] == "shop@example.test"
    assert out["phone_number"] == "+213550000001"
    assert out["cover_url"] == "https://example.test/cover.jpg"
    assert out["country"] == "DZ" and out["city"] == "Alger"
    # persisted
    r = client.get("/api/v1/seller/store", headers=H(seller["token"]))
    assert r.json()["store_name"] == "My Store EN"
    # PATCH alias works too
    r = client.patch("/api/v1/seller/store", headers=H(seller["token"]), json={"city": "Oran"})
    assert r.status_code == 200 and r.json()["city"] == "Oran"


def test_seller_store_upsert_creates_profile_and_customer_forbidden(client):
    u = register_user(client, "nostore")
    _promote_to_seller_without_profile(u["id"])
    r = client.get("/api/v1/seller/store", headers=H(u["token"]))
    assert r.status_code == 404 and r.json()["error"]["code"] == "seller_profile_not_found"
    r = client.put("/api/v1/seller/store", headers=H(u["token"]), json={"store_name": "Brand New Store", "description": {"en": "hi"}})
    assert r.status_code == 200 and r.json()["created"] is True and r.json()["slug"]
    r = client.get("/api/v1/seller/store", headers=H(u["token"]))
    assert r.status_code == 200 and r.json()["store_name"] == "Brand New Store"

    # Self-service onboarding: a customer creating their first store is
    # upgraded to seller with a PENDING profile (admin approval required
    # before anything can be published).
    customer = register_user(client, "cust")
    r = client.put("/api/v1/seller/store", headers=H(customer["token"]), json={"store_name": "Customer Store"})
    assert r.status_code == 200 and r.json()["created"] is True and r.json()["status"] == "pending"
    r = client.get("/api/v1/auth/me", headers=H(customer["token"]))
    assert r.json()["role"] == "seller"


def test_seller_promotions_crud_isolation_and_checkout_use(client):
    s1 = make_seller(client); s2 = make_seller(client)
    code = f"SHOP{uuid.uuid4().hex[:6].upper()}"
    r = client.post("/api/v1/seller/promotions", headers=H(s1["token"]), json={
        "code": code, "title": "Seller promo", "discount_type": "percent", "discount_bps": 1000,
        "min_order_minor": 0, "max_uses": 10, "is_active": True,
    })
    assert r.status_code == 201, r.text
    promo = r.json()
    assert promo["seller_id"] == s1["seller_id"] and promo["discount_bps"] == 1000
    # web select alias fixed_amount accepted, min_subtotal/usage_limit aliases accepted
    code2 = f"FIX{uuid.uuid4().hex[:6].upper()}"
    r = client.post("/api/v1/seller/promotions", headers=H(s1["token"]), json={
        "code": code2, "discount_type": "fixed_amount", "discount_amount_minor": 5000,
        "min_subtotal_minor": 20000, "usage_limit": 3,
    })
    assert r.status_code == 201 and r.json()["discount_type"] == "fixed_amount"
    assert r.json()["min_subtotal_minor"] == 20000 and r.json()["usage_limit"] == 3
    fixed_id = r.json()["id"]
    # isolation: s2 sees none, cannot patch/delete s1's
    r = client.get("/api/v1/seller/promotions", headers=H(s2["token"]))
    assert r.json()["total"] == 0
    assert client.patch(f"/api/v1/seller/promotions/{fixed_id}", headers=H(s2["token"]), json={"is_active": False}).status_code == 403
    assert client.delete(f"/api/v1/seller/promotions/{fixed_id}", headers=H(s2["token"])).status_code == 403
    # owner patch by alias, then delete
    r = client.patch(f"/api/v1/seller/promotions/{fixed_id}", headers=H(s1["token"]), json={"usage_limit": 7})
    assert r.status_code == 200 and r.json()["max_uses"] == 7
    assert client.delete(f"/api/v1/seller/promotions/{fixed_id}", headers=H(s1["token"])).status_code == 200
    # duplicate code rejected
    r = client.post("/api/v1/seller/promotions", headers=H(s1["token"]), json={"code": code, "discount_type": "percent", "discount_bps": 500})
    assert r.status_code == 409
    # customer forbidden
    cust = register_user(client, "custp")
    assert client.get("/api/v1/seller/promotions", headers=H(cust["token"])).status_code == 403

    # seller-scoped coupon actually applies at checkout preview
    buyer = register_user(client, "buyerp")
    p = make_product(client, s1, price_minor=100000, stock=5)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code})
    assert r.status_code == 200 and r.json()["discount_minor"] == 10000, r.text


def test_seller_reviews_isolation(client):
    buyer = register_user(client, "buyer"); s1 = make_seller(client); s2 = make_seller(client)
    p, order = place_cod_order(client, buyer, s1)
    deliver(client, s1, order)
    item_id = order["items"][0]["id"]
    r = client.post("/api/v1/reviews", headers=H(buyer["token"]), json={"order_item_id": item_id, "rating": 4, "body": "solid"})
    assert r.status_code == 201, r.text
    r = client.get("/api/v1/seller/reviews", headers=H(s1["token"]))
    assert r.status_code == 200 and r.json()["total"] == 1
    item = r.json()["items"][0]
    assert item["rating"] == 4 and item["body"] == "solid"
    assert item["product"]["title"]["en"] == p["title"]["en"]
    assert item["author_name"] and item["status"] == "pending" and item["is_visible"] is False
    assert "user_email" not in item and "email" not in str(item.get("user")) and "user_id" not in item
    r = client.get("/api/v1/seller/reviews", headers=H(s2["token"]))
    assert r.json()["total"] == 0
    assert client.get("/api/v1/seller/reviews", headers=H(buyer["token"])).status_code == 403


def test_admin_reviews_moderation_all_web_spellings(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    p, order = place_cod_order(client, buyer, seller)
    deliver(client, seller, order)
    r = client.post("/api/v1/reviews", headers=H(buyer["token"]), json={"order_item_id": order["items"][0]["id"], "rating": 5, "body": "nice"})
    rid = r.json()["id"]
    # non-admin cannot list/moderate
    assert client.get("/api/v1/admin/reviews", headers=H(buyer["token"])).status_code == 403
    assert client.post(f"/api/v1/admin/reviews/{rid}/hide", headers=H(buyer["token"]), json={}).status_code == 403
    r = client.get("/api/v1/admin/reviews", headers=H(admin["token"]))
    assert r.status_code == 200 and r.json()["total"] == 1 and r.json()["items"][0]["status"] == "pending"
    # pending reviews are not public and do not count yet
    assert client.get(f"/api/v1/products/{p['id']}/reviews").json()["total"] == 0
    assert client.get(f"/api/v1/products/{p['id']}").json()["rating_count"] == 0
    # approve first (web POST), then hide via web first choice POST /hide
    r = client.post(f"/api/v1/admin/reviews/{rid}/approve", headers=H(admin["token"]), json={})
    assert r.status_code == 200 and r.json()["status"] == "approved" and client.get(f"/api/v1/products/{p['id']}").json()["rating_count"] == 1
    r = client.post(f"/api/v1/admin/reviews/{rid}/hide", headers=H(admin["token"]), json={})
    assert r.status_code == 200 and r.json()["status"] == "hidden" and r.json()["is_visible"] is False
    assert client.get(f"/api/v1/products/{p['id']}").json()["rating_count"] == 0
    assert client.get(f"/api/v1/products/{p['id']}/reviews").json()["total"] == 0
    # helpful/report on hidden review -> 404
    assert client.post(f"/api/v1/reviews/{rid}/helpful", headers=H(buyer["token"])).status_code == 404
    # status filter
    assert client.get("/api/v1/admin/reviews", params={"status": "hidden"}, headers=H(admin["token"])).json()["total"] == 1
    assert client.get("/api/v1/admin/reviews", params={"status": "approved"}, headers=H(admin["token"])).json()["total"] == 0
    # approve via PATCH /status
    r = client.patch(f"/api/v1/admin/reviews/{rid}/status", headers=H(admin["token"]), json={"status": "approved"})
    assert r.status_code == 200 and client.get(f"/api/v1/products/{p['id']}").json()["rating_count"] == 1
    # hide via PATCH {is_visible}
    r = client.patch(f"/api/v1/admin/reviews/{rid}", headers=H(admin["token"]), json={"is_visible": False})
    assert r.status_code == 200 and r.json()["status"] == "hidden"
    # delete
    r = client.delete(f"/api/v1/admin/reviews/{rid}", headers=H(admin["token"]))
    assert r.status_code == 200
    assert client.get("/api/v1/admin/reviews", headers=H(admin["token"])).json()["total"] == 0
    assert client.post(f"/api/v1/admin/reviews/{rid}/approve", headers=H(admin["token"]), json={}).status_code == 404


def test_admin_delivery_zones_crud(client):
    admin = make_admin(client); cust = register_user(client, "custz")
    assert client.get("/api/v1/admin/delivery-zones", headers=H(cust["token"])).status_code == 403
    r = client.get("/api/v1/admin/delivery-zones", headers=H(admin["token"]))
    assert r.status_code == 200, r.text
    items = r.json()["items"]
    alger = next(z for z in items if z["wilaya_code"] == "16")
    assert alger["name_en"] == "Alger" and alger["wilaya"] == "16 — Alger" and alger["fee_minor"] == 40000
    assert alger["estimated_days_min"] == 1 and alger["estimated_days_max"] == 2
    # PUT by wilaya_code with fee_minor
    r = client.put("/api/v1/admin/delivery-zones/16", headers=H(admin["token"]), json={"fee_minor": 45000})
    assert r.status_code == 200 and r.json()["fee_minor"] == 45000 and r.json()["delivery_fee_minor"] == 45000
    # PATCH by numeric id (web AdminCrud) with delivery_fee_minor alias
    r = client.patch(f"/api/v1/admin/delivery-zones/{alger['id']}", headers=H(admin["token"]), json={"delivery_fee_minor": 46000, "free_over_minor": 500000})
    assert r.status_code == 200 and r.json()["fee_minor"] == 46000 and r.json()["free_over_minor"] == 500000
    # create via AdminCrud-style payload ('16 — Alger' style wilaya free text)
    r = client.post("/api/v1/admin/delivery-zones", headers=H(admin["token"]), json={
        "name": {"en": "Bejaia", "fr": "Bejaia", "ar": ""}, "name_en": "Bejaia",
        "wilaya": "06 — Bejaia", "fee_minor": 55000, "free_over_minor": 0,
        "estimated_days_min": 2, "estimated_days_max": 4, "is_active": True,
    })
    assert r.status_code == 201, r.text
    assert r.json()["wilaya_code"] == "06" and r.json()["estimated_days"] == "2-4 days"
    zid = r.json()["id"]
    assert client.delete(f"/api/v1/admin/delivery-zones/{zid}", headers=H(admin["token"])).status_code == 200
    assert client.put("/api/v1/admin/delivery-zones/99", headers=H(admin["token"]), json={"fee_minor": 1}).status_code == 404


def test_admin_settings_defaults_put_audit_and_rbac(client):
    admin = make_admin(client); cust = register_user(client, "custs"); seller = make_seller(client)
    assert client.get("/api/v1/admin/settings", headers=H(cust["token"])).status_code == 403
    r = client.get("/api/v1/admin/settings", headers=H(admin["token"]))
    assert r.status_code == 200, r.text
    s = r.json()
    assert s["platform_name"] == "WASL" and s["currency"] == "DZD"
    assert s["sandbox_payments_enabled"] is True and s["default_delivery_fee_minor"] == 50000
    # PUT flat dict (web shape), including a brand-new key and a typed number
    r = client.put("/api/v1/admin/settings", headers=H(admin["token"]), json={"platform_name": "WASL Markets", "commission_percent": 15, "sandbox_payments_enabled": False})
    assert r.status_code == 200 and r.json()["platform_name"] == "WASL Markets"
    assert r.json()["commission_percent"] == 15 and r.json()["sandbox_payments_enabled"] is False
    # persisted + PATCH alias
    r = client.patch("/api/v1/admin/settings", headers=H(admin["token"]), json={"tagline": "New tagline"})
    assert r.status_code == 200 and r.json()["tagline"] == "New tagline" and r.json()["platform_name"] == "WASL Markets"
    # RBAC: seller/customer cannot write
    assert client.put("/api/v1/admin/settings", headers=H(seller["token"]), json={"platform_name": "Hax"}).status_code == 403
    assert client.put("/api/v1/admin/settings", headers=H(cust["token"]), json={"platform_name": "Hax"}).status_code == 403
    # audit-logged
    r = client.get("/api/v1/admin/audit-logs", params={"action": "admin.settings_updated"}, headers=H(admin["token"]))
    assert r.json()["total"] >= 1
