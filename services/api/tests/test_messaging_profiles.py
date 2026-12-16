"""Messaging, profile editing, product delete/media, admin seller edit, session recs."""
import uuid

from conftest import H, make_admin, make_address, make_product, make_seller, register_user


def _checkout(client, buyer, seller, product):
    addr = make_address(client, buyer["token"])
    r = client.post("/api/v1/cart/items", headers=H(buyer["token"]), json={
        "product_id": product["id"], "variant_id": product["_variant_id"], "quantity": 1})
    assert r.status_code in (200, 201), r.text
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={
        "address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod",
        "idempotency_key": "msg-" + uuid.uuid4().hex})
    assert r.status_code in (200, 201), r.text
    return r.json()["orders"][0]


def test_patch_me_updates_fields_and_phone_clash(client):
    u = register_user(client, "prof")
    r = client.patch("/api/v1/auth/me", headers=H(u["token"]), json={
        "full_name": "New Name", "phone": "+213550777001", "locale": "fr",
        "avatar_url": "https://example.test/avatar.png"})
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["full_name"] == "New Name" and body["phone"] == "+213550777001"
    assert body["locale"] == "fr" and "avatar" in body["avatar_url"]
    other = register_user(client, "prof2")
    r = client.patch("/api/v1/auth/me", headers=H(other["token"]), json={"phone": "+213550777001"})
    assert r.status_code == 409
    r = client.patch("/api/v1/auth/me", headers=H(u["token"]), json={"locale": "xx"})
    assert r.status_code == 422


def test_seller_delete_product_and_string_media(client):
    seller = make_seller(client)
    # string-style media entries are accepted (forms may send plain URLs)
    payload = {
        "title": {"en": "String Media Prod", "fr": "Prod media str", "ar": "منتج"},
        "description": {"en": "d", "fr": "d", "ar": "d"},
        "sku": "STRMED-" + uuid.uuid4().hex[:8].upper(), "status": "published", "condition": "new",
        "variants": [{"sku": "STRMED-V1-" + uuid.uuid4().hex[:6], "attributes": {"c": "x"}, "price_minor": 5000, "stock_quantity": 3, "is_default": True}],
        "media": ["https://example.test/a.jpg", {"url": "https://example.test/b.jpg"}],
    }
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json=payload)
    assert r.status_code == 201, r.text
    pid = r.json()["id"]
    r = client.delete(f"/api/v1/seller/products/{pid}", headers=H(seller["token"]))
    assert r.status_code == 200 and r.json().get("deleted") is True
    r = client.get(f"/api/v1/products/{pid}")
    assert r.status_code == 404


def test_messaging_flow_order_scoped_and_roles(client):
    buyer = register_user(client, "buyer")
    seller = make_seller(client)
    product = make_product(client, seller)
    order = _checkout(client, buyer, seller, product)

    # buyer starts thread from the order
    r = client.post("/api/v1/conversations", headers=H(buyer["token"]), json={
        "seller_id": seller["seller_id"], "order_id": order["id"], "body": "Hello, when will it ship?"})
    assert r.status_code == 201, r.text
    conv = r.json()["conversation"]
    assert conv["order_number"] == order["order_number"]

    # seller sees it in their inbox and replies
    r = client.get("/api/v1/conversations", headers=H(seller["token"]))
    assert r.status_code == 200
    assert any(c["id"] == conv["id"] for c in r.json()["items"])
    r = client.post(f"/api/v1/conversations/{conv['id']}/messages", headers=H(seller["token"]), json={"body": "Ships tomorrow!"})
    assert r.status_code == 201, r.text

    # buyer reads the thread (reply visible)
    r = client.get(f"/api/v1/conversations/{conv['id']}", headers=H(buyer["token"]))
    assert r.status_code == 200
    bodies = [m["body"] for m in r.json()["messages"]]
    assert "Ships tomorrow!" in bodies

    # outsider cannot access the thread
    outsider = register_user(client, "outsider")
    r = client.get(f"/api/v1/conversations/{conv['id']}", headers=H(outsider["token"]))
    assert r.status_code == 404

    # seller cannot message their own store
    r = client.post("/api/v1/conversations", headers=H(seller["token"]), json={
        "seller_id": seller["seller_id"], "body": "hi self"})
    assert r.status_code == 400

    # buyer gets a message notification
    r = client.get("/api/v1/notifications?limit=20", headers=H(buyer["token"]))
    assert r.status_code == 200
    assert any(n.get("type") == "message" for n in r.json().get("items", []))


def test_seller_confirm_notifies_customer(client):
    buyer = register_user(client, "buyer2")
    seller = make_seller(client)
    product = make_product(client, seller)
    order = _checkout(client, buyer, seller, product)
    r = client.patch(f"/api/v1/seller/orders/{order['id']}/status", headers=H(seller["token"]), json={"status": "confirmed"})
    assert r.status_code == 200, r.text
    r = client.get("/api/v1/notifications?limit=20", headers=H(buyer["token"]))
    assert r.status_code == 200
    items = r.json().get("items", [])
    assert any(order["order_number"] in (n.get("title", "") + n.get("body", "")) or str(order["id"]) in str(n.get("payload")) for n in items), items


def test_admin_patch_seller_store(client):
    seller = make_seller(client)
    admin = make_admin(client)
    r = client.patch(f"/api/v1/admin/sellers/{seller['seller_id']}", headers=H(admin["token"]),
                     json={"store_name": "Renamed Store", "wilaya": "Oran"})
    assert r.status_code == 200, r.text
    r = client.get(f"/api/v1/stores/{seller['slug']}")
    assert r.status_code == 200 and r.json()["store_name"] == "Renamed Store"


def test_session_recommendations_use_last_view(client):
    buyer = register_user(client, "sess")
    seller = make_seller(client)
    cat_admin = make_admin(client)
    from conftest import make_category
    cat = make_category(client, cat_admin["token"])
    a = make_product(client, seller, category_id=cat["id"], title_en="Alpha Phone")
    b = make_product(client, seller, category_id=cat["id"], title_en="Beta Phone")
    r = client.post(f"/api/v1/products/{a['id']}/view", headers=H(buyer["token"]))
    assert r.status_code in (200, 201), r.text
    r = client.get("/api/v1/recommendations?session=true&limit=6", headers=H(buyer["token"]))
    assert r.status_code == 200, r.text
    items = r.json().get("items", [])
    assert items, "expected session recommendations"
    assert all(i.get("reason", {}).get("code") == "session_similar" for i in items)
