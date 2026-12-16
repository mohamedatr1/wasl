"""Part 6: uploads/storage, variant media, payout lifecycle, realtime, cache/metrics."""
import uuid

from conftest import H, make_admin, make_seller, register_user
from test_orders_reviews import place_cod_order

PNG_BYTES = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


def _deliver_unique(client, seller, order):
    tracking = f"TRK-{uuid.uuid4().hex[:10].upper()}"
    for status in ("confirmed", "shipped", "delivered"):
        r = client.patch(
            f"/api/v1/seller/orders/{order['id']}/status",
            headers=H(seller["token"]),
            json={"status": status, "tracking_code": tracking, "carrier": "WASL Delivery"},
        )
        assert r.status_code == 200, r.text
    return r.json()


def _upload(client, token, data=PNG_BYTES, kind="product", filename="photo.png", content_type="image/png"):
    return client.post(
        "/api/v1/uploads/image",
        headers=H(token),
        files={"file": (filename, data, content_type)},
        data={"kind": kind},
    )


def test_upload_image_stores_file_and_serves_it(client):
    from app.storage import get_storage

    seller = make_seller(client)
    r = _upload(client, seller["token"])
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["path"].startswith("/uploads/product/") and body["path"].endswith(".png")
    assert body["url"].endswith(body["path"]) and body["size"] == len(PNG_BYTES)
    # Served back by the static /uploads mount
    r2 = client.get(body["path"])
    assert r2.status_code == 200 and r2.content == PNG_BYTES
    # persist the uploaded URL on a product media row
    p = client.post("/api/v1/seller/products", headers=H(seller["token"]), json={
        "title": {"en": "Uploaded Pic Product"}, "sku": f"SKU-{uuid.uuid4().hex[:8].upper()}",
        "variants": [{"sku": f"SKU-{uuid.uuid4().hex[:8].upper()}", "price_minor": 5000, "stock_quantity": 1}],
        "media": [{"url": body["path"]}],
    })
    assert p.status_code == 201, p.text
    assert p.json()["media"][0]["url"].endswith(body["path"])
    try:
        get_storage().delete(body["path"])
    except Exception:
        pass


def test_upload_rejects_bad_inputs_and_roles(client):
    seller = make_seller(client)
    buyer = register_user(client, "upbuyer")
    assert _upload(client, seller["token"], data=b"not an image at all", kind="product").status_code == 422
    assert _upload(client, buyer["token"], kind="product").status_code == 403
    r_avatar = _upload(client, buyer["token"], kind="avatar")
    assert r_avatar.status_code == 201
    assert _upload(client, buyer["token"], data=b"", kind="avatar").status_code == 422
    r = client.post("/api/v1/uploads/image", files={"file": ("p.png", PNG_BYTES, "image/png")})
    assert r.status_code == 401
    r = _upload(client, seller["token"], kind="nonsense")
    assert r.status_code == 422
    from app.storage import get_storage
    try:
        get_storage().delete(r_avatar.json()["path"])
    except Exception:
        pass


def test_variant_level_media_primary_and_reorder(client):
    seller = make_seller(client)
    v1, v2 = f"VAR-{uuid.uuid4().hex[:8].upper()}", f"VAR-{uuid.uuid4().hex[:8].upper()}"
    payload = {
        "title": {"en": "Gallery Product"}, "sku": f"GAL-{uuid.uuid4().hex[:8].upper()}", "status": "published",
        "variants": [
            {"sku": v1, "attributes": {"color": "red"}, "price_minor": 1000, "stock_quantity": 5},
            {"sku": v2, "attributes": {"color": "blue"}, "price_minor": 1200, "stock_quantity": 5},
        ],
        "media": [
            {"url": "https://example.test/a.jpg", "alt_text": "Red", "sort_order": 0},
            {"url": "https://example.test/b.jpg", "alt_text": "Blue", "sort_order": 1},
        ],
    }
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json=payload)
    assert r.status_code == 201, r.text
    p = r.json()
    media = p["media"]
    # No primary requested -> first becomes cover; order preserved via sort_order
    assert media[0]["url"].startswith("https://example.test/a.jpg")
    assert media[0]["is_primary"] is True and media[1]["is_primary"] is False
    assert media[0]["variant_id"] is None
    assert p["cover_url"] == media[0]["url"]
    red_id, blue_id = p["variants"][0]["id"], p["variants"][1]["id"]

    # Reorder + assign variant + move cover to second image
    r = client.patch(f"/api/v1/seller/products/{p['id']}", headers=H(seller["token"]), json={
        "media": [
            {"url": "https://example.test/b.jpg", "alt_text": "Blue", "variant_id": blue_id, "is_primary": False, "sort_order": 0},
            {"url": "https://example.test/a.jpg", "alt_text": "Red", "variant_id": red_id, "is_primary": True, "sort_order": 1},
            {"url": "https://example.test/c.jpg", "alt_text": "Shared", "sort_order": 2},
        ],
    })
    assert r.status_code == 200, r.text
    media = r.json()["media"]
    # primary floats to the front in serialized output
    assert media[0]["alt_text"] == "Red" and media[0]["variant_id"] == red_id and media[0]["is_primary"] is True
    by_alt = {m["alt_text"]: m for m in media}
    assert by_alt["Blue"]["variant_id"] == blue_id and by_alt["Blue"]["is_primary"] is False
    assert by_alt["Shared"]["variant_id"] is None
    # public product detail exposes the same variant/primary metadata
    r = client.get(f"/api/v1/products/{p['slug']}")
    assert r.status_code == 200
    det = r.json()
    assert det["cover_url"] == det["media"][0]["url"] and det["media"][0]["alt_text"] == "Red"

    # Media pointing at another product's variant is rejected
    other = client.post("/api/v1/seller/products", headers=H(seller["token"]), json={
        "title": {"en": "Other Product"}, "sku": f"OTH-{uuid.uuid4().hex[:8].upper()}",
        "variants": [{"sku": f"OV-{uuid.uuid4().hex[:8].upper()}", "price_minor": 500, "stock_quantity": 1}],
    })
    other_vid = other.json()["variants"][0]["id"]
    bad = client.patch(f"/api/v1/seller/products/{p['id']}", headers=H(seller["token"]), json={
        "media": [{"url": "https://example.test/x.jpg", "variant_id": other_vid}],
    })
    assert bad.status_code == 400 and bad.json()["error"]["code"] == "variant_not_found"


def test_payout_details_and_lifecycle(client):
    admin = make_admin(client)
    seller = make_seller(client)
    buyer = register_user(client, "paybuyer")
    # details: validation + upsert
    assert client.put("/api/v1/seller/payout-details", headers=H(seller["token"]), json={
        "method": "crypto", "account_name": "Store Owner", "account_number": "12345678901234567890"}).status_code == 422
    r = client.put("/api/v1/seller/payout-details", headers=H(seller["token"]), json={
        "method": "ccp", "account_name": "Store Owner", "account_number": "0012345678 12", "notes": "Baridimob"})
    assert r.status_code == 200 and r.json()["configured"] is True and r.json()["method"] == "ccp"
    assert client.get("/api/v1/seller/payout-details", headers=H(seller["token"])).json()["account_name"] == "Store Owner"

    # customer cannot see admin payouts; seller cannot use admin endpoints
    assert client.get("/api/v1/admin/payouts", headers=H(buyer["token"])).status_code == 403
    assert client.get("/api/v1/admin/payouts", headers=H(seller["token"])).status_code == 403

    _, order = place_cod_order(client, buyer, seller)
    _deliver_unique(client, seller, order)
    seller_list = client.get("/api/v1/seller/payouts", headers=H(seller["token"]))
    assert seller_list.status_code == 200
    sj = seller_list.json()
    assert sj["total"] == 1 and sj["summary"]["pending_minor"] == sj["items"][0]["amount_minor"]
    assert sj["items"][0]["order_number"] == order.get("order_number")
    assert sj["payout_details"]["configured"] is True
    pid = sj["items"][0]["id"]

    al = client.get("/api/v1/admin/payouts", headers=H(admin["token"]), params={"status": "pending"})
    assert al.status_code == 200 and al.json()["total"] >= 1
    row = next(x for x in al.json()["items"] if x["id"] == pid)
    assert row["payout_details"]["account_name"] == "Store Owner" and row["order_number"] == order.get("order_number")

    # approve -> approved, cannot approve twice
    r = client.post(f"/api/v1/admin/payouts/{pid}/approve", headers=H(admin["token"]))
    assert r.status_code == 200 and r.json()["status"] == "approved" and r.json()["approved_at"]
    assert client.post(f"/api/v1/admin/payouts/{pid}/approve", headers=H(admin["token"])).status_code == 400
    # mark-paid requires reference
    assert client.post(f"/api/v1/admin/payouts/{pid}/mark-paid", headers=H(admin["token"]), json={"reference": ""}).status_code == 422
    r = client.post(f"/api/v1/admin/payouts/{pid}/mark-paid", headers=H(admin["token"]), json={
        "reference": "TX-9988", "method": "ccp", "notes": "Paid via CCP"})
    assert r.status_code == 200, r.text
    paid = r.json()
    assert paid["status"] == "paid" and paid["reference"] == "TX-9988" and paid["paid_at"] and paid["method"] == "ccp"
    assert client.post(f"/api/v1/admin/payouts/{pid}/mark-paid", headers=H(admin["token"]), json={"reference": "X2"}).status_code == 400
    # seller summary reflects paid and item fields exposed
    sj2 = client.get("/api/v1/seller/payouts", headers=H(seller["token"])).json()
    assert sj2["summary"]["paid_minor"] == sj["items"][0]["amount_minor"]
    assert sj2["items"][0]["status"] == "paid" and sj2["items"][0]["reference"] == "TX-9988"

    # second payout rejected
    _, order2 = place_cod_order(client, buyer, seller)
    _deliver_unique(client, seller, order2)
    sj3 = client.get("/api/v1/seller/payouts", headers=H(seller["token"])).json()
    assert sj3["total"] == 2
    pid2 = next(x["id"] for x in sj3["items"] if x["id"] != pid)
    r = client.post(f"/api/v1/admin/payouts/{pid2}/reject", headers=H(admin["token"]), json={"reason": "Invalid details"})
    assert r.status_code == 200 and r.json()["status"] == "rejected" and r.json()["notes"] == "Invalid details"
    # seller notified about payout status changes
    notifs = client.get("/api/v1/notifications", headers=H(seller["token"])).json()
    titles = [n.get("title") for n in notifs.get("items", notifs if isinstance(notifs, list) else [])]
    assert any("Payout" in (t or "") for t in titles)


def test_realtime_broker_typing_message_read_events(client):
    from app.realtime import broker

    seller = make_seller(client)
    buyer = register_user(client, "rtbuyer")
    r = client.post("/api/v1/conversations", headers=H(buyer["token"]), json={"seller_id": seller["seller_id"]})
    assert r.status_code == 201, r.text
    cid = r.json()["conversation"]["id"]

    buyer_q = broker.subscribe(buyer["id"])
    seller_q = broker.subscribe(seller["id"])
    try:
        # typing from buyer reaches seller only
        assert client.post(f"/api/v1/conversations/{cid}/typing", headers=H(buyer["token"])).status_code == 200
        ev = seller_q.get_nowait()
        assert ev["type"] == "typing" and ev["conversation_id"] == cid and ev["user_id"] == buyer["id"]
        assert buyer_q.empty()

        # buyer sends a message -> seller gets message event
        r = client.post(f"/api/v1/conversations/{cid}/messages", headers=H(buyer["token"]), json={"body": "Realtime hello"})
        assert r.status_code == 201, r.text
        ev = seller_q.get_nowait()
        assert ev["type"] == "message" and ev["message"]["body"] == "Realtime hello"
        assert buyer_q.get_nowait()["type"] == "message"

        # seller reads the thread -> buyer receives read receipt with message ids
        r = client.post(f"/api/v1/conversations/{cid}/read", headers=H(seller["token"]))
        assert r.status_code == 200
        ev = buyer_q.get_nowait()
        assert ev["type"] == "read" and ev["conversation_id"] == cid and ev["reader_id"] == seller["id"]
        assert isinstance(ev["message_ids"], list) and ev["message_ids"]
    finally:
        broker.unsubscribe(buyer["id"], buyer_q)
        broker.unsubscribe(seller["id"], seller_q)

    # SSE auth failures
    assert client.get("/api/v1/conversations/stream").status_code == 401
    assert client.get("/api/v1/conversations/stream", params={"token": "bad"}).status_code == 401
    # unread_total is exposed (buyer has 0 after seller read)
    lst = client.get("/api/v1/conversations", headers=H(buyer["token"]))
    assert lst.status_code == 200 and "unread_total" in lst.json()


def test_hot_endpoint_cache_headers_and_metrics_histogram(client):
    admin = make_admin(client)
    r1 = client.get("/api/v1/categories")
    assert r1.status_code == 200
    r2 = client.get("/api/v1/categories")
    assert r2.status_code == 200 and r2.headers.get("X-Cache") == "HIT"
    # admin mutation invalidates the cache
    r = client.post("/api/v1/admin/categories", headers=H(admin["token"]), json={
        "slug": f"cache-cat-{uuid.uuid4().hex[:6]}", "names": {"en": "Cache Cat"}, "sort_order": 1})
    assert r.status_code == 201
    r3 = client.get("/api/v1/categories")
    assert r3.headers.get("X-Cache") == "MISS"
    # product detail caching (miss then hit)
    seller = make_seller(client)
    prod = client.post("/api/v1/seller/products", headers=H(seller["token"]), json={
        "title": {"en": "Cache Product"}, "sku": f"CACHE-{uuid.uuid4().hex[:8].upper()}", "status": "published",
        "variants": [{"sku": f"CV-{uuid.uuid4().hex[:8].upper()}", "price_minor": 1000, "stock_quantity": 1}],
    }).json()
    a = client.get(f"/api/v1/products/{prod['slug']}")
    b = client.get(f"/api/v1/products/{prod['slug']}")
    assert a.headers.get("X-Cache") == "MISS" and b.headers.get("X-Cache") == "HIT"
    # metrics expose latency histograms
    m = client.get("/metrics")
    assert m.status_code == 200
    assert "wasl_http_request_duration_seconds_bucket" in m.text and "wasl_http_request_duration_seconds_sum" in m.text
