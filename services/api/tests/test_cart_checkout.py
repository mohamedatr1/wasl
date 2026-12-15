import uuid
from conftest import H, register_user, make_admin, make_seller, make_product, make_address


def add_to_cart(client, token, product, qty=1):
    r = client.post("/api/v1/cart/items", headers=H(token), json={"product_id": product["id"], "variant_id": product["_variant_id"], "quantity": qty})
    assert r.status_code == 201, r.text
    return r.json()


def make_coupon(client, admin_token, code, discount_type="percent", bps=1000, fixed=None, min_order=0, max_uses=None):
    payload = {"kind": "coupon", "code": code, "discount_type": discount_type, "min_order_minor": min_order, "is_active": True}
    if bps is not None:
        payload["discount_bps"] = bps
    if fixed is not None:
        payload["discount_amount_minor"] = fixed
    if max_uses is not None:
        payload["max_uses"] = max_uses
    r = client.post("/api/v1/admin/promotions", headers=H(admin_token), json=payload)
    assert r.status_code == 201, r.text
    return r.json()


def test_cart_crud_and_stock_guard(client):
    buyer = register_user(client, "buyer")
    seller = make_seller(client)
    p = make_product(client, seller, price_minor=100000, stock=3)
    cart = add_to_cart(client, buyer["token"], p, qty=2)
    assert cart["subtotal_minor"] == 200000 and cart["item_count"] == 2
    item_id = cart["items"][0]["id"]
    r = client.post("/api/v1/cart/items", headers=H(buyer["token"]), json={"product_id": p["id"], "variant_id": p["_variant_id"], "quantity": 5})
    assert r.status_code == 400 and r.json()["error"]["code"] == "insufficient_stock"
    r = client.patch(f"/api/v1/cart/items/{item_id}", headers=H(buyer["token"]), json={"quantity": 1}); assert r.status_code == 200 and r.json()["items"][0]["quantity"] == 1
    r = client.delete(f"/api/v1/cart/items/{item_id}", headers=H(buyer["token"])); assert r.status_code == 200 and r.json()["items"] == []


def test_checkout_multi_seller_grouping_and_inventory(client):
    buyer = register_user(client, "buyer")
    s1 = make_seller(client); s2 = make_seller(client)
    p1 = make_product(client, s1, price_minor=100000, stock=10)
    p2 = make_product(client, s2, price_minor=50000, stock=10)
    addr = make_address(client, buyer["token"])  # Alger zone fee 40000 per seller
    add_to_cart(client, buyer["token"], p1, qty=2)
    add_to_cart(client, buyer["token"], p2, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod"})
    assert r.status_code == 200, r.text
    prev = r.json(); assert prev["subtotal_minor"] == 250000 and len(prev["groups"]) == 2
    assert prev["delivery_fee_minor"] == 80000 and prev["total_minor"] == 330000
    key = f"idem-{uuid.uuid4().hex}"
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod", "idempotency_key": key})
    assert r.status_code == 201, r.text
    body = r.json(); assert len(body["orders"]) == 2 and body["total_minor"] == 330000 and body["is_sandbox_payment"] is False
    assert all(o["payment_status"] == "cod_pending" for o in body["orders"])
    # stock deducted: p1 variant now 8
    detail = client.get(f"/api/v1/products/{p1['id']}").json()
    assert detail["variants"][0]["stock_quantity"] == 8
    # cart cleared
    assert client.get("/api/v1/cart", headers=H(buyer["token"])).json()["items"] == []
    # idempotent replay returns same orders, no double deduction
    r2 = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod", "idempotency_key": key})
    assert r2.status_code == 201 and {o["id"] for o in r2.json()["orders"]} == {o["id"] for o in body["orders"]}
    detail2 = client.get(f"/api/v1/products/{p1['id']}").json()
    assert detail2["variants"][0]["stock_quantity"] == 8


def test_checkout_oversell_prevented_and_atomic(client):
    buyer = register_user(client, "buyer")
    buyer2 = register_user(client, "buyer2")
    seller = make_seller(client)
    p = make_product(client, seller, price_minor=10000, stock=2)
    a1 = make_address(client, buyer["token"]); a2 = make_address(client, buyer2["token"])
    add_to_cart(client, buyer["token"], p, qty=2)
    add_to_cart(client, buyer2["token"], p, qty=2)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": a1["id"], "delivery_method": "standard", "payment_method": "sandbox", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201 and r.json()["is_sandbox_payment"] is True and r.json()["orders"][0]["payment_status"] == "paid_sandbox", r.text
    r2 = client.post("/api/v1/checkout", headers=H(buyer2["token"]), json={"address_id": a2["id"], "delivery_method": "standard", "payment_method": "cod", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r2.status_code == 409 and r2.json()["error"]["code"] == "insufficient_stock"
    # no partial order created for buyer2
    assert client.get("/api/v1/orders", headers=H(buyer2["token"])).json()["total"] == 0


def test_coupon_rules(client):
    admin = make_admin(client)
    buyer = register_user(client, "buyer")
    seller = make_seller(client)
    p = make_product(client, seller, price_minor=100000, stock=10)
    addr = make_address(client, buyer["token"])
    make_coupon(client, admin["token"], "SAVE10", bps=1000)  # 10%
    make_coupon(client, admin["token"], "BIGMIN", bps=5000, min_order=500000)
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/cart/coupon", headers=H(buyer["token"]), json={"code": "SAVE10"})
    assert r.status_code == 200 and r.json()["discount_minor"] == 10000
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": "BIGMIN"})
    assert r.status_code == 400 and r.json()["error"]["code"] == "coupon_min_order"
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": "NOPE"})
    assert r.status_code == 400
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": "SAVE10"})
    assert r.status_code == 200 and r.json()["discount_minor"] == 10000 and r.json()["total_minor"] == 90000
    # max uses exhausted
    make_coupon(client, admin["token"], "ONCE", discount_type="fixed", fixed=5000, max_uses=1)
    def buy_once():
        add_to_cart(client, buyer["token"], p, qty=1)
        return client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": "ONCE", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert buy_once().status_code == 201
    assert buy_once().status_code == 400
