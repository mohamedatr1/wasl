import uuid

from conftest import H, register_user, make_admin, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart


def _promo(client, admin_token, **kw):
    payload = {"is_active": True}
    payload.update(kw)
    r = client.post("/api/v1/admin/promotions", headers=H(admin_token), json=payload)
    assert r.status_code == 201, r.text
    return r.json()


def test_free_shipping_discount_equals_delivery_fees_multiseller(client):
    admin = make_admin(client)
    buyer = register_user(client, "buyer")
    s1 = make_seller(client); s2 = make_seller(client)
    p1 = make_product(client, s1, price_minor=100000, stock=10)
    p2 = make_product(client, s2, price_minor=50000, stock=10)
    addr = make_address(client, buyer["token"])  # Alger zone: 40000 per seller
    code = f"FREESHIP{uuid.uuid4().hex[:4].upper()}"
    promo = _promo(client, admin["token"], kind="free_shipping", code=code, discount_type="percent", discount_bps=0)
    assert promo["kind"] == "free_shipping"
    # serializer exposes kind correctly in admin list
    lst = client.get("/api/v1/admin/promotions", headers=H(admin["token"])).json()
    assert any(p["code"] == code and p["kind"] == "free_shipping" for p in lst["items"])

    add_to_cart(client, buyer["token"], p1, qty=2)
    add_to_cart(client, buyer["token"], p2, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod", "coupon_code": code})
    assert r.status_code == 200, r.text
    prev = r.json()
    assert prev["subtotal_minor"] == 250000 and prev["delivery_fee_minor"] == 80000
    assert prev["discount_minor"] == 80000 and prev["total_minor"] == 250000
    assert all(g["discount_minor"] == g["delivery_fee_minor"] == 40000 for g in prev["groups"])

    # pickup: no fees -> discount 0
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code})
    assert r.status_code == 200 and r.json()["discount_minor"] == 0 and r.json()["total_minor"] == 250000

    # checkout applies it per seller order
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod", "coupon_code": code, "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["discount_minor"] == 80000 and body["total_minor"] == 250000
    assert all(o["discount_minor"] == 40000 and o["delivery_fee_minor"] == 40000 for o in body["orders"])


def test_first_order_only_enforced_preview_and_checkout(client):
    admin = make_admin(client)
    buyer = register_user(client, "buyer")
    seller = make_seller(client)
    p = make_product(client, seller, price_minor=100000, stock=10)
    addr = make_address(client, buyer["token"])
    code = f"WELCOME{uuid.uuid4().hex[:4].upper()}"
    promo = _promo(client, admin["token"], kind="coupon", code=code, discount_type="percent", discount_bps=1000, first_order_only=True)
    assert promo["first_order_only"] is True

    add_to_cart(client, buyer["token"], p, qty=1)
    # first order: preview + checkout succeed with coupon
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code})
    assert r.status_code == 200 and r.json()["discount_minor"] == 10000
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code, "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text

    # second order: rejected at preview AND checkout
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code})
    assert r.status_code == 400 and r.json()["error"]["code"] == "first_order_only", r.text
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code, "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 400 and r.json()["error"]["code"] == "first_order_only"
    # a brand-new buyer can still use it
    buyer2 = register_user(client, "buyer2")
    add_to_cart(client, buyer2["token"], p, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer2["token"]), json={"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code})
    # address belongs to buyer1 -> use buyer2 own address instead
    addr2 = make_address(client, buyer2["token"])
    r = client.post("/api/v1/checkout/preview", headers=H(buyer2["token"]), json={"address_id": addr2["id"], "delivery_method": "pickup", "payment_method": "cod", "coupon_code": code})
    assert r.status_code == 200 and r.json()["discount_minor"] == 10000
