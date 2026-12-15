from conftest import H, register_user, make_admin, make_seller
from test_orders_reviews import place_cod_order


def _setup_two_sellers_orders(client):
    buyer = register_user(client, "buyer")
    s1 = make_seller(client); s2 = make_seller(client)
    _, o1 = place_cod_order(client, buyer, s1)
    _, o2 = place_cod_order(client, buyer, s2)
    return buyer, s1, s2, o1, o2


def test_seller_orders_scoped_and_status_filter(client):
    buyer, s1, s2, o1, o2 = _setup_two_sellers_orders(client)
    r = client.get("/api/v1/seller/orders", headers=H(s1["token"]))
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["total"] == 1 and [o["id"] for o in body["items"]] == [o1["id"]]
    item = body["items"][0]
    # web dashboard fields
    assert item["order_number"] and item["status"] == "pending_payment" and item["fulfillment_status"] == "pending_payment"
    assert item["payment_status"] == "cod_pending" and item["total_minor"] > 0
    assert item["items"] and item["items"][0]["quantity"] == 1 and item["items"][0]["title"]
    assert item["customer_name"] == "Test User" and item["customer_email"] is None
    assert "email" not in item["user"]  # seller DTO never carries buyer email
    assert item["seller"]["store_name"] == s1["store_name"] and item["store_name"] == s1["store_name"]
    assert item["tracking_number"] and item["shipment"]["tracking_code"] == item["tracking_number"]
    assert item["delivery_address"] and "Alger" in item["delivery_address"]
    # other seller sees only own order
    r = client.get("/api/v1/seller/orders", headers=H(s2["token"]))
    assert r.json()["total"] == 1 and r.json()["items"][0]["id"] == o2["id"]
    # status filter: canonical + web alias 'pending'
    assert client.get("/api/v1/seller/orders", params={"status": "pending_payment"}, headers=H(s1["token"])).json()["total"] == 1
    assert client.get("/api/v1/seller/orders", params={"status": "pending"}, headers=H(s1["token"])).json()["total"] == 1
    assert client.get("/api/v1/seller/orders", params={"status": "shipped"}, headers=H(s1["token"])).json()["total"] == 0
    # pagination shape
    r = client.get("/api/v1/seller/orders", params={"page": 1, "limit": 1}, headers=H(s1["token"]))
    assert r.json()["page"] == 1 and r.json()["limit"] == 1 and len(r.json()["items"]) == 1


def test_admin_orders_all_seller_filter_and_rbac(client):
    buyer, s1, s2, o1, o2 = _setup_two_sellers_orders(client)
    admin = make_admin(client)
    r = client.get("/api/v1/admin/orders", headers=H(admin["token"]))
    assert r.status_code == 200 and r.json()["total"] == 2
    ids = {o["id"] for o in r.json()["items"]}
    assert ids == {o1["id"], o2["id"]}
    # seller_id filter
    r = client.get("/api/v1/admin/orders", params={"seller_id": s2["seller_id"]}, headers=H(admin["token"]))
    assert r.json()["total"] == 1 and r.json()["items"][0]["id"] == o2["id"]
    # status filter + web alias
    assert client.get("/api/v1/admin/orders", params={"status": "pending_payment"}, headers=H(admin["token"])).json()["total"] == 2
    assert client.get("/api/v1/admin/orders", params={"status": "pending"}, headers=H(admin["token"])).json()["total"] == 2
    assert client.get("/api/v1/admin/orders", params={"status": "delivered"}, headers=H(admin["token"])).json()["total"] == 0
    # RBAC: customer and seller forbidden on both lists
    assert client.get("/api/v1/admin/orders", headers=H(buyer["token"])).status_code == 403
    assert client.get("/api/v1/admin/orders", headers=H(s1["token"])).status_code == 403
    assert client.get("/api/v1/seller/orders", headers=H(buyer["token"])).status_code == 403
    assert client.get("/api/v1/seller/orders", headers=H(admin["token"])).status_code in (200, 403)  # admin without profile: 403 expected path below
    # admin token on seller list: no seller profile -> 403 seller_profile_required (documented pattern)
    r = client.get("/api/v1/seller/orders", headers=H(admin["token"]))
    assert r.status_code == 403
