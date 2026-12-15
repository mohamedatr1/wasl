import uuid
from conftest import H, register_user, make_admin, make_seller, make_product, make_address, make_category
from test_orders_reviews import place_cod_order


def test_seller_isolation_idor(client):
    s1 = make_seller(client); s2 = make_seller(client)
    buyer = register_user(client, "buyer")
    p1 = make_product(client, s1, title_en="Seller One Product")
    # seller2 cannot patch seller1 product
    r = client.patch(f"/api/v1/seller/products/{p1['id']}", headers=H(s2["token"]), json={"condition": "used"})
    assert r.status_code == 403
    # owner can patch
    r = client.patch(f"/api/v1/seller/products/{p1['id']}", headers=H(s1["token"]), json={"condition": "used"})
    assert r.status_code == 200 and r.json()["condition"] == "used"
    # seller2 cannot change seller1 order status
    _, order = place_cod_order(client, buyer, s1)
    r = client.patch(f"/api/v1/seller/orders/{order['id']}/status", headers=H(s2["token"]), json={"status": "confirmed"})
    assert r.status_code == 403
    # customer cannot use seller endpoints
    r = client.get("/api/v1/seller/products", headers=H(buyer["token"]))
    assert r.status_code == 403
    # seller analytics isolation: s2 sees 0 orders
    r = client.get("/api/v1/seller/analytics/summary", headers=H(s2["token"]))
    assert r.status_code == 200 and r.json()["orders_count"] == 0
    r = client.get("/api/v1/seller/analytics/summary", headers=H(s1["token"]))
    assert r.json()["orders_count"] == 1


def test_rbac_admin_only(client):
    buyer = register_user(client, "buyer")
    r = client.get("/api/v1/admin/users", headers=H(buyer["token"])); assert r.status_code == 403
    admin = make_admin(client)
    r = client.get("/api/v1/admin/users", headers=H(admin["token"]))
    assert r.status_code == 200 and r.json()["total"] >= 2
    r = client.get("/api/v1/admin/analytics/summary", headers=H(admin["token"])); assert r.status_code == 200 and "revenue_minor" in r.json()
    r = client.get("/api/v1/admin/audit-logs", headers=H(admin["token"])); assert r.status_code == 200


def test_admin_crud_and_moderation(client):
    admin = make_admin(client)
    # seller approve/suspend flow
    pending = make_seller(client, approved=False)
    r = client.get("/api/v1/admin/sellers", headers=H(admin["token"])); assert r.json()["total"] >= 1
    r = client.post(f"/api/v1/admin/sellers/{pending['seller_id']}/approve", headers=H(admin["token"])); assert r.status_code == 200 and r.json()["status"] == "approved"
    r = client.post(f"/api/v1/admin/sellers/{pending['seller_id']}/suspend", headers=H(admin["token"])); assert r.json()["status"] == "suspended"
    r = client.post(f"/api/v1/admin/sellers/{pending['seller_id']}/approve", headers=H(admin["token"])); assert r.json()["status"] == "approved"
    # product moderation
    p = make_product(client, pending, status="draft")
    r = client.patch(f"/api/v1/admin/products/{p['id']}", headers=H(admin["token"]), json={"status": "published"})
    assert r.status_code == 200 and r.json()["status"] == "published"
    # banners + collections + promotions CRUD
    r = client.post("/api/v1/admin/banners", headers=H(admin["token"]), json={"title": {"en": "Sale"}, "image_url": "https://example.test/b.jpg", "sort_order": 1})
    assert r.status_code == 201; bid = r.json()["id"]
    r = client.put(f"/api/v1/admin/banners/{bid}", headers=H(admin["token"]), json={"title": {"en": "Sale2"}, "image_url": "https://example.test/b2.jpg"})
    assert r.status_code == 200
    r = client.delete(f"/api/v1/admin/banners/{bid}", headers=H(admin["token"])); assert r.status_code == 200
    r = client.post("/api/v1/admin/collections", headers=H(admin["token"]), json={"slug": f"col-{uuid.uuid4().hex[:6]}", "title": {"en": "Best"}, "product_ids": [p["id"]]})
    assert r.status_code == 201
    r = client.post("/api/v1/admin/promotions", headers=H(admin["token"]), json={"kind": "promotion", "code": f"PROMO{uuid.uuid4().hex[:6].upper()}", "discount_type": "percent", "discount_bps": 1500})
    assert r.status_code == 201 and r.json()["discount_bps"] == 1500
    # category CRUD
    cat = make_category(client, admin["token"])
    r = client.put(f"/api/v1/admin/categories/{cat['id']}", headers=H(admin["token"]), json={"slug": cat["slug"], "names": {"en": "Updated"}, "sort_order": 2})
    assert r.status_code == 200 and r.json()["names"]["en"] == "Updated"


def test_wishlist_alerts_compare_notifications_addresses(client):
    user = register_user(client, "misc"); seller = make_seller(client)
    p = make_product(client, seller)
    p2 = make_product(client, seller)
    r = client.post("/api/v1/wishlist/items", headers=H(user["token"]), json={"product_id": p["id"]}); assert r.status_code == 201
    r = client.get("/api/v1/wishlist", headers=H(user["token"])); assert r.json()["total"] == 1
    r = client.delete(f"/api/v1/wishlist/items/{p['id']}", headers=H(user["token"])); assert r.status_code == 200
    r = client.post("/api/v1/alerts/price", headers=H(user["token"]), json={"product_id": p["id"], "target_price_minor": 90000}); assert r.status_code == 201
    r = client.post("/api/v1/alerts/stock", headers=H(user["token"]), json={"product_id": p2["id"]}); assert r.status_code == 201
    r = client.post("/api/v1/compare", json={"product_ids": [p["id"], p2["id"]]}); assert len(r.json()["items"]) == 2
    # addresses CRUD + isolation
    a = make_address(client, user["token"])
    r = client.get("/api/v1/users/me/addresses", headers=H(user["token"])); assert len(r.json()) == 1
    other = register_user(client, "other2")
    r = client.put(f"/api/v1/users/me/addresses/{a['id']}", headers=H(other["token"]), json={"full_name": "X", "phone": "1", "wilaya": "Oran", "commune": "Oran", "address_line": "x"})
    assert r.status_code == 404
    r = client.delete(f"/api/v1/users/me/addresses/{a['id']}", headers=H(user["token"])); assert r.status_code == 200
    # notification preferences default + update
    r = client.get("/api/v1/notifications/preferences", headers=H(user["token"])); assert r.status_code == 200
    r = client.put("/api/v1/notifications/preferences", headers=H(user["token"]), json={"marketing": True, "sms_enabled": True}); assert r.json()["marketing"] is True
    r = client.get("/api/v1/notifications", headers=H(user["token"])); assert r.status_code == 200 and "items" in r.json()
