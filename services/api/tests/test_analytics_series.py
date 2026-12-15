import uuid
from datetime import datetime, timedelta, timezone

from sqlalchemy import select, func

from app.database import SessionLocal
from app.models import Order, Refund
from conftest import H, register_user, make_admin, make_seller


def _today(db):
    return db.scalar(select(func.current_date()))


def _insert_order(db, user_id, seller_id, total, status, payment_status, payment_method, day):
    o = Order(
        user_id=user_id, seller_id=seller_id, order_number=f"VX-{uuid.uuid4().hex[:10].upper()}",
        checkout_group_id=uuid.uuid4().hex, status=status, payment_status=payment_status,
        payment_method=payment_method, delivery_method="standard",
        subtotal_minor=total, discount_minor=0, delivery_fee_minor=0, total_minor=total,
        address_snapshot={},
        created_at=datetime(day.year, day.month, day.day, 12, 0, tzinfo=timezone.utc),
        updated_at=datetime(day.year, day.month, day.day, 12, 0, tzinfo=timezone.utc),
    )
    db.add(o); db.flush()
    return o


def _seed(client):
    buyer = register_user(client, "buyer")
    s1 = make_seller(client); s2 = make_seller(client); admin = make_admin(client)
    db = SessionLocal()
    try:
        today = _today(db)
        d2 = today - timedelta(days=2)
        o_today = _insert_order(db, buyer["id"], s1["seller_id"], 100000, "confirmed", "paid_sandbox", "sandbox", today)
        o_cod = _insert_order(db, buyer["id"], s1["seller_id"], 50000, "delivered", "cod_pending", "cod", d2)
        _insert_order(db, buyer["id"], s2["seller_id"], 777000, "confirmed", "paid_sandbox", "sandbox", d2)
        # excluded from gross: cancelled sandbox + pending COD (not delivered)
        _insert_order(db, buyer["id"], s1["seller_id"], 999000, "cancelled", "refunded", "sandbox", today)
        _insert_order(db, buyer["id"], s1["seller_id"], 888000, "shipped", "cod_pending", "cod", today)
        # completed refund on the COD order, attributed to its created day (d2)
        db.add(Refund(order_id=o_cod.id, amount_minor=10000, reason="seeded", status="completed",
                      created_at=datetime(d2.year, d2.month, d2.day, 13, 0, tzinfo=timezone.utc)))
        db.commit()
        return buyer, s1, s2, admin, today, d2
    finally:
        db.close()


def test_admin_series_zero_fill_and_definitions(client):
    buyer, s1, s2, admin, today, d2 = _seed(client)
    r = client.get("/api/v1/admin/analytics/series", params={"days": 3}, headers=H(admin["token"]))
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["days"] == 3
    items = body["items"]
    assert [i["date"] for i in items] == [d2.isoformat(), (today - timedelta(days=1)).isoformat(), today.isoformat()]
    # day-2: s1 COD delivered (50000) + s2 sandbox (777000); revenue minus 10000 refund that day
    assert items[0] == {"date": d2.isoformat(), "orders": 2, "gross_minor": 827000, "revenue_minor": 817000}
    # zero-filled middle day
    assert items[1]["orders"] == 0 and items[1]["gross_minor"] == 0 and items[1]["revenue_minor"] == 0
    # today: only the paid sandbox order (cancelled + shipped-COD excluded)
    assert items[2]["orders"] == 1 and items[2]["gross_minor"] == 100000 and items[2]["revenue_minor"] == 100000


def test_seller_series_scoped_to_own_orders(client):
    buyer, s1, s2, admin, today, d2 = _seed(client)
    r = client.get("/api/v1/seller/analytics/series", params={"days": 3}, headers=H(s1["token"]))
    assert r.status_code == 200, r.text
    items = r.json()["items"]
    assert items[0]["orders"] == 1 and items[0]["gross_minor"] == 50000 and items[0]["revenue_minor"] == 40000
    assert items[2]["orders"] == 1 and items[2]["gross_minor"] == 100000
    # s2 sees only its own order
    r = client.get("/api/v1/seller/analytics/series", params={"days": 3}, headers=H(s2["token"]))
    items2 = r.json()["items"]
    assert items2[0]["orders"] == 1 and items2[0]["gross_minor"] == 777000
    assert all(i["gross_minor"] == 0 for i in items2[1:])


def test_series_days_clamp_and_default(client):
    buyer, s1, s2, admin, today, d2 = _seed(client)
    r = client.get("/api/v1/admin/analytics/series", params={"days": 0}, headers=H(admin["token"]))
    assert r.json()["days"] == 1 and len(r.json()["items"]) == 1 and r.json()["items"][0]["date"] == today.isoformat()
    r = client.get("/api/v1/admin/analytics/series", params={"days": 999}, headers=H(admin["token"]))
    assert r.json()["days"] == 90 and len(r.json()["items"]) == 90
    r = client.get("/api/v1/admin/analytics/series", headers=H(admin["token"]))
    assert r.json()["days"] == 30 and len(r.json()["items"]) == 30
    # ascending order
    dates = [i["date"] for i in r.json()["items"]]
    assert dates == sorted(dates)


def test_series_rbac_customer_403(client):
    buyer, s1, s2, admin, today, d2 = _seed(client)
    assert client.get("/api/v1/admin/analytics/series", headers=H(buyer["token"])).status_code == 403
    assert client.get("/api/v1/seller/analytics/series", headers=H(buyer["token"])).status_code == 403
    assert client.get("/api/v1/admin/analytics/series", headers=H(s1["token"])).status_code == 403
