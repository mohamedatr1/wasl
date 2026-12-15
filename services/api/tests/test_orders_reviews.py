import uuid
from conftest import H, register_user, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart


def place_cod_order(client, buyer, seller, qty=1, price=100000, stock=10):
    p = make_product(client, seller, price_minor=price, stock=stock)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=qty)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text
    order = r.json()["orders"][0]
    return p, order


def seller_set_status(client, seller_token, order_id, status):
    return client.patch(f"/api/v1/seller/orders/{order_id}/status", headers=H(seller_token), json={"status": status, "tracking_code": "TRK123", "carrier": "VORIO"})


def deliver(client, seller, order):
    # pending_payment -> confirmed -> shipped -> delivered
    assert seller_set_status(client, seller["token"], order["id"], "confirmed").status_code == 200
    assert seller_set_status(client, seller["token"], order["id"], "shipped").status_code == 200
    r = seller_set_status(client, seller["token"], order["id"], "delivered")
    assert r.status_code == 200, r.text
    return r.json()


def test_order_transitions_valid_and_invalid(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    _, order = place_cod_order(client, buyer, seller)
    oid = order["id"]
    # invalid: pending_payment -> delivered
    r = seller_set_status(client, seller["token"], oid, "delivered")
    assert r.status_code == 409 and r.json()["error"]["code"] == "invalid_transition"
    r = client.get(f"/api/v1/orders/{oid}/tracking", headers=H(buyer["token"]))
    assert r.status_code == 200 and r.json()["shipment"]["tracking_code"]
    delivered = deliver(client, seller, order)
    assert delivered["status"] == "delivered"
    # invalid: delivered -> shipped
    r = seller_set_status(client, seller["token"], oid, "shipped")
    assert r.status_code == 409
    # owner can see order, other user cannot (IDOR)
    other = register_user(client, "other")
    r = client.get(f"/api/v1/orders/{oid}", headers=H(other["token"]))
    assert r.status_code == 403


def test_cancel_restores_stock(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p, order = place_cod_order(client, buyer, seller, qty=3, stock=5)
    r = client.post(f"/api/v1/orders/{order['id']}/cancel", headers=H(buyer["token"]))
    assert r.status_code == 200 and r.json()["status"] == "cancelled", r.text
    detail = client.get(f"/api/v1/products/{p['id']}").json()
    assert detail["variants"][0]["stock_quantity"] == 5
    # second cancel rejected
    r = client.post(f"/api/v1/orders/{order['id']}/cancel", headers=H(buyer["token"]))
    assert r.status_code == 409


def test_return_flow(client):
    from conftest import make_admin
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    _, order = place_cod_order(client, buyer, seller)
    deliver(client, seller, order)
    # customer REQUEST only: order stays delivered until admin approves
    r = client.post(f"/api/v1/orders/{order['id']}/returns", headers=H(buyer["token"]), json={"reason": "damaged"})
    assert r.status_code == 201, r.text
    assert r.json()["status"] == "delivered" and r.json()["return_request_status"] == "pending"
    rid = r.json()["return_request_id"]
    # duplicate pending request rejected
    r2 = client.post(f"/api/v1/orders/{order['id']}/returns", headers=H(buyer["token"]), json={"reason": "again"})
    assert r2.status_code == 409
    # admin approves -> order returned
    r = client.post(f"/api/v1/admin/returns/{rid}/approve", headers=H(admin["token"]))
    assert r.status_code == 200 and r.json()["status"] == "approved", r.text
    got = client.get(f"/api/v1/orders/{order['id']}", headers=H(buyer["token"])).json()
    assert got["status"] == "returned"
    # deciding twice -> 409
    assert client.post(f"/api/v1/admin/returns/{rid}/reject", headers=H(admin["token"])).status_code == 409


def test_review_verified_purchase_only(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p, order = place_cod_order(client, buyer, seller)
    item_id = order["items"][0]["id"]
    # not delivered yet
    r = client.post("/api/v1/reviews", headers=H(buyer["token"]), json={"order_item_id": item_id, "rating": 5, "body": "great"})
    assert r.status_code == 400 and r.json()["error"]["code"] == "verified_purchase_required"
    deliver(client, seller, order)
    # other user cannot review buyer's item
    other = register_user(client, "other")
    r = client.post("/api/v1/reviews", headers=H(other["token"]), json={"order_item_id": item_id, "rating": 1, "body": "fake"})
    assert r.status_code == 403
    r = client.post("/api/v1/reviews", headers=H(buyer["token"]), json={"order_item_id": item_id, "rating": 5, "body": "great"})
    assert r.status_code == 201, r.text
    rid = r.json()["id"]
    assert r.json()["status"] == "pending"
    # duplicate rejected
    r = client.post("/api/v1/reviews", headers=H(buyer["token"]), json={"order_item_id": item_id, "rating": 4, "body": "again"})
    assert r.status_code == 409
    # pending review is not public and does not count toward rating yet
    det = client.get(f"/api/v1/products/{p['id']}").json()
    assert det["rating_count"] == 0
    assert client.get(f"/api/v1/products/{p['id']}/reviews").json()["total"] == 0
    assert client.post(f"/api/v1/reviews/{rid}/helpful", headers=H(other["token"])).status_code == 404
    # admin approves -> aggregated + listable
    from conftest import make_admin
    admin = make_admin(client)
    r = client.post(f"/api/v1/admin/reviews/{rid}/approve", headers=H(admin["token"]), json={})
    assert r.status_code == 200 and r.json()["status"] == "approved"
    det = client.get(f"/api/v1/products/{p['id']}").json()
    assert det["rating"] == 5.0 and det["rating_count"] == 1
    lst = client.get(f"/api/v1/products/{p['id']}/reviews").json()
    assert lst["total"] == 1
    assert lst["items"][0]["author_name"] == "Test User"
    assert "user_email" not in lst["items"][0] and "user_id" not in lst["items"][0] and "email" not in str(lst["items"][0].get("user"))
    # helpful toggles, report works
    r = client.post(f"/api/v1/reviews/{rid}/helpful", headers=H(other["token"])); assert r.json()["helpful_count"] == 1
    r = client.post(f"/api/v1/reviews/{rid}/helpful", headers=H(other["token"])); assert r.json()["helpful_count"] == 0
    r = client.post(f"/api/v1/reviews/{rid}/report", headers=H(other["token"]), json={"reason": "spam"}); assert r.status_code == 201
