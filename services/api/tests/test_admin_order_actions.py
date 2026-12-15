import uuid

from conftest import H, register_user, make_admin, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart
from test_orders_reviews import deliver


def _place(client, buyer, seller, payment="cod", price=100000, qty=1, stock=10):
    p = make_product(client, seller, price_minor=price, stock=stock)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=qty)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={
        "address_id": addr["id"], "delivery_method": "standard", "payment_method": payment,
        "idempotency_key": f"k-{uuid.uuid4().hex}",
    })
    assert r.status_code == 201, r.text
    return p, r.json()["orders"][0]


def test_admin_order_status_patch_valid_invalid_and_alias(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    _, order = _place(client, buyer, seller)
    oid = order["id"]
    # invalid: pending_payment -> delivered (409 via shared transition rules)
    r = client.patch(f"/api/v1/admin/orders/{oid}/status", headers=H(admin["token"]), json={"status": "delivered"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "invalid_transition"
    # valid canonical
    r = client.patch(f"/api/v1/admin/orders/{oid}/status", headers=H(admin["token"]), json={"status": "confirmed"})
    assert r.status_code == 200 and r.json()["status"] == "confirmed" and r.json()["fulfillment_status"] == "confirmed"
    # web alias preparing -> processing, via PATCH /{id} spelling + fulfillment_status field
    r = client.patch(f"/api/v1/admin/orders/{oid}", headers=H(admin["token"]), json={"fulfillment_status": "preparing"})
    assert r.status_code == 200 and r.json()["status"] == "processing", r.text
    # shipped with tracking updates shipment
    r = client.patch(f"/api/v1/admin/orders/{oid}/status", headers=H(admin["token"]), json={"status": "out_for_delivery", "tracking_code": "TRK-ADMIN-1", "carrier": "VORIO"})
    assert r.status_code == 200 and r.json()["status"] == "shipped"
    assert r.json()["shipment"]["tracking_code"] == "TRK-ADMIN-1" and r.json()["tracking_number"] == "TRK-ADMIN-1"
    # invalid backwards transition
    r = client.patch(f"/api/v1/admin/orders/{oid}/status", headers=H(admin["token"]), json={"status": "confirmed"})
    assert r.status_code == 409
    # unknown order 404
    assert client.patch("/api/v1/admin/orders/999999/status", headers=H(admin["token"]), json={"status": "confirmed"}).status_code == 404


def test_admin_order_cancel_restores_stock(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    p, order = _place(client, buyer, seller, qty=3, stock=5)
    r = client.patch(f"/api/v1/admin/orders/{order['id']}/status", headers=H(admin["token"]), json={"status": "cancelled"})
    assert r.status_code == 200 and r.json()["status"] == "cancelled"
    detail = client.get(f"/api/v1/products/{p['id']}").json()
    assert detail["variants"][0]["stock_quantity"] == 5


def test_admin_refund_sandbox_partial_cap_and_double_full(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    _, order = _place(client, buyer, seller, payment="sandbox", price=100000)
    oid = order["id"]; total = order["total_minor"]; assert total == 100000 + 40000  # + Alger delivery fee
    # partial refund
    r = client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"amount_minor": 40000, "reason": "partial goodwill"})
    assert r.status_code == 201, r.text
    ref = r.json()
    assert ref["amount_minor"] == 40000 and ref["method"] == "sandbox" and ref["status"] == "completed"
    assert ref["order_id"] == oid and ref["refunded_total_minor"] == 40000 and ref["remaining_minor"] == total - 40000
    assert ref["payment_status"] == "paid_sandbox"  # partial: not fully refunded yet
    # excess over remaining -> 400
    r = client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"amount_minor": total})
    assert r.status_code == 400 and r.json()["error"]["code"] == "refund_exceeds_total"
    # refund remaining via POST /admin/refunds spelling (order_id in body), amount omitted later tested separately
    r = client.post("/api/v1/admin/refunds", headers=H(admin["token"]), json={"order_id": oid, "amount_minor": total - 40000, "reason": "rest"})
    assert r.status_code == 201 and r.json()["payment_status"] == "refunded"
    # order now fully refunded
    got = client.get(f"/api/v1/orders/{oid}", headers=H(buyer["token"])).json()
    assert got["payment_status"] == "refunded"
    # second identical full refund -> 409
    r = client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"amount_minor": total, "reason": "again"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "already_refunded"
    r = client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={})
    assert r.status_code == 409


def test_admin_refund_cod_reversal_full_default_and_list(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    _, order = _place(client, buyer, seller, payment="cod", price=50000)
    oid = order["id"]; total = order["total_minor"]
    # COD refund before delivery -> 409 (payout reversal only after delivery)
    r = client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"reason": "too early"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "refund_not_allowed"
    deliver(client, seller, order)
    # delivered COD: allowed as cod_reversal completed record, amount defaults to full total
    r = client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"reason": "payout reversal"})
    assert r.status_code == 201, r.text
    assert r.json()["method"] == "cod_reversal" and r.json()["amount_minor"] == total and r.json()["status"] == "completed"
    assert r.json()["payment_status"] == "refunded"
    # list endpoint: all + filtered by order_id
    r = client.get("/api/v1/admin/refunds", headers=H(admin["token"]))
    assert r.status_code == 200 and r.json()["total"] == 1
    item = r.json()["items"][0]
    assert item["order_id"] == oid and item["order_number"] == order["order_number"] and item["method"] == "cod_reversal"
    assert item["total_minor"] == total and item["refunded_total_minor"] == total and item["remaining_minor"] == 0
    r = client.get("/api/v1/admin/refunds", params={"order_id": oid}, headers=H(admin["token"]))
    assert r.json()["total"] == 1
    r = client.get("/api/v1/admin/refunds", params={"order_id": 999999}, headers=H(admin["token"]))
    assert r.json()["total"] == 0
    # double full refund -> 409
    assert client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={}).status_code == 409


def test_admin_order_actions_rbac(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    _, order = _place(client, buyer, seller, payment="sandbox")
    oid = order["id"]
    for tok in (buyer["token"], seller["token"]):
        assert client.patch(f"/api/v1/admin/orders/{oid}/status", headers=H(tok), json={"status": "confirmed"}).status_code == 403
        assert client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(tok), json={}).status_code == 403
        assert client.post("/api/v1/admin/refunds", headers=H(tok), json={"order_id": oid}).status_code == 403
        assert client.get("/api/v1/admin/refunds", headers=H(tok)).status_code == 403
    # missing order on refund
    admin = make_admin(client)
    assert client.post("/api/v1/admin/orders/999999/refund", headers=H(admin["token"]), json={}).status_code == 404
    assert client.post("/api/v1/admin/refunds", headers=H(admin["token"]), json={}).status_code == 422
    # invalid amount
    assert client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"amount_minor": -5}).status_code == 422
    assert client.post(f"/api/v1/admin/orders/{oid}/refund", headers=H(admin["token"]), json={"amount_minor": 1.5}).status_code == 422
