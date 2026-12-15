import uuid

from conftest import H, register_user, make_admin, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart


def test_cors_dev_ports_echoed(client):
    for origin in ("http://localhost:3100", "http://127.0.0.1:3100", "http://localhost:3200", "http://127.0.0.1:3200", "http://localhost:3000"):
        r = client.get("/health", headers={"Origin": origin})
        assert r.status_code == 200
        assert r.headers.get("access-control-allow-origin") == origin, origin
    # unknown origin gets no ACAO header
    r = client.get("/health", headers={"Origin": "http://evil.example.com"})
    assert "access-control-allow-origin" not in r.headers or r.headers.get("access-control-allow-origin") != "http://evil.example.com"


def test_banner_out_includes_starts_ends_admin_and_home(client):
    admin = make_admin(client)
    r = client.post("/api/v1/admin/banners", headers=H(admin["token"]), json={
        "title": {"en": "Windowed"}, "image_url": "https://example.test/b.jpg",
        "starts_at": "2026-01-01T00:00:00Z", "ends_at": "2026-12-31T23:59:59Z",
    })
    assert r.status_code == 201, r.text
    assert "starts_at" in r.json() and "ends_at" in r.json()
    from datetime import datetime, timezone
    assert r.json()["starts_at"] is not None and "2026-01-01" in r.json()["starts_at"]
    assert r.json()["ends_at"] is not None
    assert datetime.fromisoformat(r.json()["ends_at"]).astimezone(timezone.utc) == datetime(2026, 12, 31, 23, 59, 59, tzinfo=timezone.utc)
    # admin list
    lst = client.get("/api/v1/admin/banners", headers=H(admin["token"])).json()
    assert lst["items"] and lst["items"][0]["starts_at"] is not None and lst["items"][0]["ends_at"] is not None
    # home/public serialization carries the same keys
    home = client.get("/api/v1/home").json()
    banner = next((b for b in home["banners"] if b["image_url"].endswith("b.jpg")), None)
    assert banner is not None and "starts_at" in banner and "ends_at" in banner
    assert banner["starts_at"] is not None
    # a banner without a window serializes nulls, not missing keys
    r = client.post("/api/v1/admin/banners", headers=H(admin["token"]), json={"title": {"en": "Open"}, "image_url": "https://example.test/open.jpg"})
    assert r.status_code == 201 and r.json()["starts_at"] is None and r.json()["ends_at"] is None


def test_analytics_gross_unchanged_by_refund_net_reduced(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    p = make_product(client, seller, price_minor=100000, stock=5)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={
        "address_id": addr["id"], "delivery_method": "standard", "payment_method": "sandbox",
        "idempotency_key": f"k-{uuid.uuid4().hex}",
    })
    assert r.status_code == 201, r.text
    order = r.json()["orders"][0]
    total = order["total_minor"]  # 100000 + 40000 Alger fee

    seller_a = client.get("/api/v1/seller/analytics/summary", headers=H(seller["token"])).json()
    assert seller_a["gross_minor"] == total and seller_a["revenue_minor"] == total
    admin_a = client.get("/api/v1/admin/analytics/summary", headers=H(admin["token"])).json()
    assert admin_a["gross_minor"] == total and admin_a["revenue_minor"] == total

    # full refund: gross unchanged, net drops to zero, gross >= net
    r = client.post(f"/api/v1/admin/orders/{order['id']}/refund", headers=H(admin["token"]), json={"reason": "closure test"})
    assert r.status_code == 201, r.text

    seller_a = client.get("/api/v1/seller/analytics/summary", headers=H(seller["token"])).json()
    assert seller_a["gross_minor"] == total, seller_a
    assert seller_a["revenue_minor"] == 0 and seller_a["refunded_minor"] == total
    assert seller_a["gross_minor"] >= seller_a["revenue_minor"]

    admin_a = client.get("/api/v1/admin/analytics/summary", headers=H(admin["token"])).json()
    assert admin_a["gross_minor"] == total and admin_a["revenue_minor"] == 0
    assert admin_a["gross_minor"] >= admin_a["revenue_minor"]


def test_analytics_gross_includes_delivered_cod_net_after_refund(client):
    from test_orders_reviews import place_cod_order, deliver
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    _, order = place_cod_order(client, buyer, seller)
    total = order["total_minor"]
    # COD confirmed (not delivered) -> gross 0
    client.patch(f"/api/v1/seller/orders/{order['id']}/status", headers=H(seller["token"]), json={"status": "confirmed"})
    a = client.get("/api/v1/seller/analytics/summary", headers=H(seller["token"])).json()
    assert a["gross_minor"] == 0 and a["revenue_minor"] == 0
    # delivered COD counts toward gross even though payment_status stays cod_pending
    client.patch(f"/api/v1/seller/orders/{order['id']}/status", headers=H(seller["token"]), json={"status": "shipped"})
    client.patch(f"/api/v1/seller/orders/{order['id']}/status", headers=H(seller["token"]), json={"status": "delivered"})
    a = client.get("/api/v1/seller/analytics/summary", headers=H(seller["token"])).json()
    assert a["gross_minor"] == total and a["revenue_minor"] == total
    # COD reversal refund: gross unchanged, net zero
    r = client.post(f"/api/v1/admin/orders/{order['id']}/refund", headers=H(admin["token"]), json={"reason": "cod reversal"})
    assert r.status_code == 201, r.text
    a = client.get("/api/v1/seller/analytics/summary", headers=H(seller["token"])).json()
    assert a["gross_minor"] == total and a["revenue_minor"] == 0
