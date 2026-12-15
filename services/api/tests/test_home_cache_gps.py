import uuid

from conftest import H, register_user, make_admin, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart


def test_home_cache_hit_miss_and_banner_invalidation(client):
    r1 = client.get("/api/v1/home")
    assert r1.status_code == 200 and r1.headers.get("x-cache") == "MISS"
    r2 = client.get("/api/v1/home")
    assert r2.status_code == 200 and r2.headers.get("x-cache") == "HIT"
    assert r2.json() == r1.json()
    admin = make_admin(client)
    r = client.post("/api/v1/admin/banners", headers=H(admin["token"]), json={"title": {"en": "CacheBust"}, "image_url": "https://example.test/cb.jpg"})
    assert r.status_code == 201
    r3 = client.get("/api/v1/home")
    assert r3.headers.get("x-cache") == "MISS"
    assert any(b["image_url"].endswith("cb.jpg") for b in r3.json()["banners"])
    # and cached again afterwards
    assert client.get("/api/v1/home").headers.get("x-cache") == "HIT"


def test_home_cache_invalidated_by_seller_product_create(client):
    assert client.get("/api/v1/home").headers.get("x-cache") == "MISS"
    assert client.get("/api/v1/home").headers.get("x-cache") == "HIT"
    seller = make_seller(client)
    make_product(client, seller, title_en="Cache Invalidator")
    assert client.get("/api/v1/home").headers.get("x-cache") == "MISS"


def test_address_coords_roundtrip_and_validation(client):
    u = register_user(client, "geo")
    r = client.post("/api/v1/users/me/addresses", headers=H(u["token"]), json={
        "full_name": "Geo User", "phone": "+213550000000", "wilaya": "Alger", "wilaya_code": "16",
        "commune": "Hydra", "address_line": "1 Rue GPS", "lat": 36.7538, "lng": 3.0588,
    })
    assert r.status_code == 201, r.text
    assert r.json()["lat"] == 36.7538 and r.json()["lng"] == 3.0588
    lst = client.get("/api/v1/users/me/addresses", headers=H(u["token"])).json()
    assert lst[0]["lat"] == 36.7538 and lst[0]["lng"] == 3.0588
    # invalid coords -> 422
    for bad in ({"lat": 91.0}, {"lat": -91.0}, {"lng": 181.0}, {"lng": -180.5}):
        payload = {"full_name": "Bad", "phone": "1", "wilaya": "Alger", "commune": "X", "address_line": "Y", **bad}
        assert client.post("/api/v1/users/me/devices", headers=H(u["token"]), json={"token": "t"}).status_code == 201
        r = client.post("/api/v1/users/me/addresses", headers=H(u["token"]), json=payload)
        assert r.status_code == 422, (bad, r.text)
    # boundary values accepted
    r = client.post("/api/v1/users/me/addresses", headers=H(u["token"]), json={
        "full_name": "Edge", "phone": "1", "wilaya": "Alger", "commune": "X", "address_line": "Y", "lat": -90, "lng": 180})
    assert r.status_code == 201 and r.json()["lat"] == -90 and r.json()["lng"] == 180


def test_checkout_snapshot_carries_coords(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=10000, stock=3)
    addr = make_address(client, buyer["token"])  # helper address has no coords
    # update the address with coords via PUT
    r = client.put(f"/api/v1/users/me/addresses/{addr['id']}", headers=H(buyer["token"]), json={
        "full_name": "Buyer One", "phone": "+213550000000", "wilaya": "Alger", "wilaya_code": "16",
        "commune": "Alger Centre", "address_line": "1 Rue Test", "lat": 36.8, "lng": 3.05, "is_default": True})
    assert r.status_code == 200 and r.json()["lat"] == 36.8
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={
        "address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod",
        "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text
    order = r.json()["orders"][0]
    assert order["address"]["lat"] == 36.8 and order["address"]["lng"] == 3.05
    got = client.get(f"/api/v1/orders/{order['id']}", headers=H(buyer["token"])).json()
    assert got["lat"] == 36.8 and got["lng"] == 3.05
    assert got["address"]["lat"] == 36.8
    assert got["shipment"]["lat"] == 36.8


def test_checkout_inline_address_coords_and_no_coords_ok(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=10000, stock=3)
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={
        "address": {"full_name": "Inline", "phone": "1", "wilaya": "Alger", "wilaya_code": "16", "commune": "Hydra", "address_line": "2 Rue", "lat": 36.7, "lng": 3.0},
        "delivery_method": "standard", "payment_method": "cod", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text
    assert r.json()["orders"][0]["address"]["lat"] == 36.7
    # invalid inline coords -> 422
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={
        "address": {"full_name": "Inline", "phone": "1", "wilaya": "Alger", "commune": "Hydra", "address_line": "2 Rue", "lat": 200},
        "delivery_method": "standard", "payment_method": "cod"})
    assert r.status_code == 422
