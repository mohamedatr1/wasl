import uuid

import pytest

from app.config import Settings, get_settings
from app.database import SessionLocal
from app.models import User, SellerProfile
from conftest import H, register_user, make_admin, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart
from test_orders_reviews import place_cod_order, deliver


def _db_set(user_id, **kw):
    db = SessionLocal()
    try:
        u = db.get(User, user_id)
        for k, v in kw.items():
            setattr(u, k, v)
        db.commit()
    finally:
        db.close()


def test_prod_config_fail_closed(monkeypatch):
    monkeypatch.setenv("APP_ENV", "production")
    monkeypatch.setenv("JWT_SECRET", "short")
    with pytest.raises(Exception):
        Settings()
    monkeypatch.setenv("JWT_SECRET", "vorio-dev-only-change-in-production-please-rotate")
    with pytest.raises(Exception):
        Settings()
    monkeypatch.setenv("JWT_SECRET", "x" * 48)
    assert Settings().app_env == "production"
    monkeypatch.setenv("APP_ENV", "bogus-env")
    with pytest.raises(Exception):
        Settings()


def test_sandbox_gating_env_and_platform_setting(client, monkeypatch):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=10000, stock=5)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=1)
    body = {"address_id": addr["id"], "delivery_method": "pickup", "payment_method": "sandbox"}
    assert client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json=body).status_code == 200
    # env kill-switch off
    monkeypatch.setattr(get_settings(), "sandbox_payments_enabled_env", False)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json=body)
    assert r.status_code == 400 and r.json()["error"]["code"] == "payment_method_unavailable"
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={**body, "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 400 and r.json()["error"]["code"] == "payment_method_unavailable"
    monkeypatch.undo()
    # platform setting off
    admin = make_admin(client)
    r = client.put("/api/v1/admin/settings", headers=H(admin["token"]), json={"sandbox_payments_enabled": False})
    assert r.status_code == 200
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json=body)
    assert r.status_code == 400 and r.json()["error"]["code"] == "payment_method_unavailable"


def test_reset_token_gated_by_dev_flag(client, monkeypatch):
    u = register_user(client, "resetgate")
    monkeypatch.setattr(get_settings(), "dev_expose_reset_token", False)
    r = client.post("/api/v1/auth/password-reset/request", json={"email": u["email"]})
    assert r.status_code == 200 and "reset_token" not in r.json()
    monkeypatch.setattr(get_settings(), "dev_expose_reset_token", True)
    r = client.post("/api/v1/auth/password-reset/request", json={"email": u["email"]})
    assert r.status_code == 200 and r.json().get("reset_token")


def test_role_hierarchy_and_seller_profile_no_downgrade(client):
    super1 = make_admin(client)
    plain = register_user(client, "plainadmin")
    _db_set(plain["id"], role="admin")
    target = register_user(client, "target")
    # plain admin cannot grant super_admin / admin
    assert client.patch(f"/api/v1/admin/users/{target['id']}", headers=H(plain["token"]), json={"role": "super_admin"}).status_code == 403
    assert client.patch(f"/api/v1/admin/users/{target['id']}", headers=H(plain["token"]), json={"role": "admin"}).status_code == 403
    # plain admin cannot change role of another admin (demote super1 is also covered)
    assert client.patch(f"/api/v1/admin/users/{super1['id']}", headers=H(plain["token"]), json={"role": "customer"}).status_code == 403
    # super_admin can grant admin; plain admin can change customer->seller
    r = client.patch(f"/api/v1/admin/users/{target['id']}", headers=H(super1["token"]), json={"role": "admin"})
    assert r.status_code == 200 and r.json()["role"] == "admin"
    # self role change + self deactivate forbidden (even for super_admin)
    assert client.patch(f"/api/v1/admin/users/{super1['id']}", headers=H(super1["token"]), json={"role": "admin"}).status_code == 403
    assert client.patch(f"/api/v1/admin/users/{super1['id']}", headers=H(super1["token"]), json={"is_active": False}).status_code == 403
    # seller-profile creation must not downgrade admins
    r = client.post(f"/api/v1/admin/users/{target['id']}/seller-profile", headers=H(super1["token"]), json={"store_name": "Nope"})
    assert r.status_code == 409


def test_refresh_omitted_for_browser_requests_and_security_headers(client):
    u = register_user(client, "browser")
    r = client.post("/api/v1/auth/login", headers={"Origin": "http://localhost:3000"}, json={"email": u["email"], "password": "password123"})
    assert r.status_code == 200
    assert "refresh_token" not in r.json()  # cookie-only for browsers
    assert r.json()["access_token"]
    assert r.headers.get("cache-control") == "no-store"
    # mobile shape (no Origin, no cookie) keeps body token
    client.cookies.clear()
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "password123"})
    assert r.json()["refresh_token"]
    headers = client.get("/health").headers
    assert headers.get("x-content-type-options") == "nosniff"
    assert headers.get("referrer-policy") == "no-referrer"
    assert headers.get("x-frame-options") == "DENY"


def test_is_featured_admin_only(client):
    seller = make_seller(client); admin = make_admin(client)
    # seller payloads with is_featured are ignored
    from conftest import H as _H
    import uuid as _uuid
    sku = f"SKU-{_uuid.uuid4().hex[:8].upper()}"
    r = client.post("/api/v1/seller/products", headers=_H(seller["token"]), json={
        "title": {"en": "Feat"}, "sku": sku, "status": "published", "is_featured": True,
        "variants": [{"sku": sku + "-V", "price_minor": 1000, "stock_quantity": 1, "is_default": True}],
    })
    assert r.status_code == 201 and r.json()["is_featured"] is False
    pid = r.json()["id"]
    r = client.patch(f"/api/v1/seller/products/{pid}", headers=_H(seller["token"]), json={"is_featured": True})
    assert r.json()["is_featured"] is False
    r = client.patch(f"/api/v1/admin/products/{pid}", headers=_H(admin["token"]), json={"status": "published", "is_featured": True})
    assert r.status_code == 200 and r.json()["is_featured"] is True


def test_free_over_threshold_and_default_fee_setting(client):
    admin = make_admin(client); buyer = register_user(client, "buyer"); seller = make_seller(client)
    r = client.put("/api/v1/admin/delivery-zones/16", headers=H(admin["token"]), json={"free_over_minor": 100000, "fee_minor": 40000})
    assert r.status_code == 200 and r.json()["free_over_minor"] == 100000
    addr = make_address(client, buyer["token"])
    small = make_product(client, seller, price_minor=50000, stock=5)
    add_to_cart(client, buyer["token"], small, qty=1)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod"})
    assert r.status_code == 200 and r.json()["delivery_fee_minor"] == 40000  # below threshold
    big = make_product(client, seller, price_minor=60000, stock=5)
    add_to_cart(client, buyer["token"], big, qty=1)  # subtotal now 110000 >= threshold
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod"})
    assert r.status_code == 200 and r.json()["delivery_fee_minor"] == 0
    # default fee from platform settings for unknown wilaya
    assert client.put("/api/v1/admin/settings", headers=H(admin["token"]), json={"default_delivery_fee_minor": 70000}).status_code == 200
    addr2 = make_address(client, buyer["token"], wilaya="Nowhere", wilaya_code="99")
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr2["id"], "delivery_method": "standard", "payment_method": "cod"})
    assert r.status_code == 200 and r.json()["delivery_fee_minor"] == 70000


def test_analytics_revenue_and_sales_decrement_on_cancel(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); admin = make_admin(client)
    p, order = place_cod_order(client, buyer, seller, qty=2, stock=10)
    assert client.get(f"/api/v1/products/{p['id']}").json()["sales_count"] == 2
    # move to confirmed so order is paid-like? COD confirmed is not paid-like (cod_pending) -> revenue 0 until delivered? definition: payment_status cod_pending excluded.
    r = client.patch(f"/api/v1/seller/orders/{order['id']}/status", headers=H(seller["token"]), json={"status": "confirmed"})
    assert r.status_code == 200
    a = client.get("/api/v1/seller/analytics/summary", headers=H(seller["token"])).json()
    assert a["revenue_minor"] == 0 and a["orders_count"] == 1
    # cancel -> sales_count decremented back
    r = client.post(f"/api/v1/orders/{order['id']}/cancel", headers=H(buyer["token"]))
    assert r.status_code == 200
    assert client.get(f"/api/v1/products/{p['id']}").json()["sales_count"] == 0


def test_suspended_seller_blocked_writes_reads_ok(client):
    seller = make_seller(client)
    p = make_product(client, seller)
    db = SessionLocal()
    try:
        sp = db.get(SellerProfile, seller["seller_id"]); sp.status = "suspended"; db.commit()
    finally:
        db.close()
    assert client.get("/api/v1/seller/products", headers=H(seller["token"])).status_code == 200
    assert client.get("/api/v1/seller/store", headers=H(seller["token"])).status_code == 200
    r = client.patch(f"/api/v1/seller/products/{p['id']}", headers=H(seller["token"]), json={"condition": "used"})
    assert r.status_code == 403 and r.json()["error"]["code"] == "seller_suspended"
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json={"title": {"en": "X"}, "sku": f"S-{uuid.uuid4().hex[:6]}", "variants": []})
    assert r.status_code == 403


def test_seller_cannot_confirm_unpaid_card(client, monkeypatch):
    class _Stub:
        def create_checkout_session(self, amount_minor, currency="DZD", metadata=None, product_name="", success_url=None, cancel_url=None):
            return {"id": "cs_stub_9", "provider_ref": "cs_stub_9", "url": "https://checkout.stripe.com/x", "status": "open"}
    monkeypatch.setattr("app.routers.cart_checkout.get_provider_for_method", lambda method, settings=None: _Stub())
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=10000, stock=5)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "card", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text
    oid = r.json()["orders"][0]["id"]
    r = client.patch(f"/api/v1/seller/orders/{oid}/status", headers=H(seller["token"]), json={"status": "confirmed"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "payment_required"
    # COD confirm still allowed (existing flows) — sanity via cod order
    _, cod_order = place_cod_order(client, buyer, seller)
    r = client.patch(f"/api/v1/seller/orders/{cod_order['id']}/status", headers=H(seller["token"]), json={"status": "confirmed"})
    assert r.status_code == 200


def test_alerts_triggers_and_merged_endpoints(client):
    user = register_user(client, "watcher"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=100000, stock=0)
    vid = p["_variant_id"]
    r = client.post("/api/v1/alerts/stock", headers=H(user["token"]), json={"product_id": p["id"], "variant_id": vid})
    assert r.status_code == 201
    r = client.post("/api/v1/alerts/price", headers=H(user["token"]), json={"product_id": p["id"], "variant_id": vid, "target_price_minor": 90000})
    assert r.status_code == 201
    # seller restocks + drops price in one patch
    variant = {"id": vid, "sku": p["variants"][0]["sku"], "price_minor": 80000, "compare_at_minor": p["variants"][0]["compare_at_minor"], "stock_quantity": 10, "is_default": True}
    r = client.patch(f"/api/v1/seller/products/{p['id']}", headers=H(seller["token"]), json={"variants": [variant]})
    assert r.status_code == 200, r.text
    r = client.get("/api/v1/alerts", headers=H(user["token"]))
    assert r.status_code == 200 and r.json()["total"] == 2
    by_kind = {i["kind"]: i for i in r.json()["items"]}
    assert by_kind["stock"]["notified_at"] and by_kind["stock"]["is_active"] is False
    assert by_kind["price"]["notified_at"] and by_kind["price"]["is_active"] is False
    # notifications were created
    assert client.get("/api/v1/notifications", headers=H(user["token"])).json()["total"] >= 2
    # delete merged endpoint (kind disambiguates ids)
    sid = by_kind["stock"]["id"]
    assert client.delete(f"/api/v1/alerts/{sid}", params={"kind": "stock"}, headers=H(user["token"])).status_code == 200
    assert client.get("/api/v1/alerts", headers=H(user["token"])).json()["total"] == 1


def test_payouts_lazy_generation_idempotent(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client); other = make_seller(client)
    db = SessionLocal()
    try:
        sp = db.get(SellerProfile, seller["seller_id"]); sp.commission_bps = 1000; db.commit()  # 10%
    finally:
        db.close()
    _, order = place_cod_order(client, buyer, seller)
    deliver(client, seller, order)
    total = order["total_minor"]
    r = client.get("/api/v1/seller/payouts", headers=H(seller["token"]))
    assert r.status_code == 200 and r.json()["total"] == 1, r.text
    row = r.json()["items"][0]
    assert row["order_id"] == order["id"] and row["amount_minor"] == total - (total * 1000 // 10000)
    r2 = client.get("/api/v1/seller/payouts", headers=H(seller["token"]))
    assert r2.json()["total"] == 1  # idempotent, no duplicate row
    assert client.get("/api/v1/seller/payouts", headers=H(other["token"])).json()["total"] == 0


def test_admin_brands_partial_patch_and_delete_guards(client):
    admin = make_admin(client); seller = make_seller(client)
    r = client.post("/api/v1/admin/brands", headers=H(admin["token"]), json={"name": "Acme", "slug": f"acme-{uuid.uuid4().hex[:6]}", "logo_url": "https://x.test/l.png"})
    assert r.status_code == 201, r.text
    brand = r.json()
    r = client.post("/api/v1/admin/brands", headers=H(admin["token"]), json={"name": "Dup", "slug": brand["slug"]})
    assert r.status_code == 409
    r = client.patch(f"/api/v1/admin/brands/{brand['id']}", headers=H(admin["token"]), json={"name": "Acme2"})
    assert r.status_code == 200 and r.json()["name"] == "Acme2" and r.json()["logo_url"] == "https://x.test/l.png"
    # delete with products -> 409 (attach product via seller create with brand)
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json={
        "title": {"en": "Branded"}, "sku": f"BR-{uuid.uuid4().hex[:6]}", "brand_id": brand["id"], "status": "draft",
        "variants": [{"sku": f"BRV-{uuid.uuid4().hex[:6]}", "price_minor": 1000, "stock_quantity": 1}],
    })
    assert r.status_code == 201, r.text
    assert client.delete(f"/api/v1/admin/brands/{brand['id']}", headers=H(admin["token"])).status_code == 409
    # category with products cannot be deleted; partial patch retains unset fields
    from conftest import make_category
    cat = make_category(client, admin["token"])
    r = client.patch(f"/api/v1/admin/categories/{cat['id']}", headers=H(admin["token"]), json={"sort_order": 99})
    assert r.status_code == 200 and r.json()["sort_order"] == 99 and r.json()["slug"] == cat["slug"]
    p = make_product(client, seller, category_id=cat["id"])
    assert client.delete(f"/api/v1/admin/categories/{cat['id']}", headers=H(admin["token"])).status_code == 409
    # promotion partial patch + duplicate code on update
    code1 = f"P1-{uuid.uuid4().hex[:5].upper()}"; code2 = f"P2-{uuid.uuid4().hex[:5].upper()}"
    r1 = client.post("/api/v1/admin/promotions", headers=H(admin["token"]), json={"kind": "coupon", "code": code1, "discount_type": "percent", "discount_bps": 500})
    r2 = client.post("/api/v1/admin/promotions", headers=H(admin["token"]), json={"kind": "coupon", "code": code2, "discount_type": "percent", "discount_bps": 700})
    assert r1.status_code == 201 and r2.status_code == 201
    r = client.patch(f"/api/v1/admin/promotions/{r2.json()['id']}", headers=H(admin["token"]), json={"is_active": False})
    assert r.status_code == 200 and r.json()["is_active"] is False and r.json()["discount_bps"] == 700
    r = client.patch(f"/api/v1/admin/promotions/{r2.json()['id']}", headers=H(admin["token"]), json={"code": code1})
    assert r.status_code == 409


def test_phone_duplicate_body_too_large_and_ready_generic(client, monkeypatch):
    u1 = register_user(client, "ph1")
    # register second account with same phone via direct API (helper doesn't send phone)
    import uuid as _u
    email2 = f"ph2-{_u.uuid4().hex[:8]}@vorio.test"
    r = client.post("/api/v1/auth/register", json={"email": email2, "password": "password123", "phone": "+213770000000"})
    assert r.status_code == 201
    email3 = f"ph3-{_u.uuid4().hex[:8]}@vorio.test"
    r = client.post("/api/v1/auth/register", json={"email": email3, "password": "password123", "phone": "+213770000000"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "phone_taken"
    # >1MB body rejected 413 before downstream handling
    big = {"email": "a@b.c", "password": "x" * (1024 * 1024)}
    r = client.post("/api/v1/auth/login", json=big)
    assert r.status_code == 413 and r.json()["error"]["code"] == "payload_too_large"
    # /ready leaks no exception details
    from app import main as main_module

    class _Boom:
        def connect(self):
            raise RuntimeError("secret-marker-xyz")

    monkeypatch.setattr(main_module, "engine", _Boom())
    r = client.get("/ready")
    assert r.status_code == 503
    assert r.json()["error"]["message"] == "database unavailable"
    assert "secret-marker-xyz" not in r.text
