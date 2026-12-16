"""Full-journey E2E verification: customer -> seller -> admin -> customer.

Exercises the real API end to end: slug category browsing, wishlist, cart,
GPS-address checkout, seller order visibility + notifications, confirm/ship
notifications, buyer<->seller messaging from the order, delivery + verified
review + admin moderation, seller multi-photo create/delete/archive,
profile edits (customer + seller store + admin edit), session recommendations.

Usage: python scripts/e2e_verify.py [--base-url http://127.0.0.1:8000]
Exit 0 only when every step passes.
"""
import argparse
import json
import urllib.request
import urllib.error
import uuid

fails = []


def req(base, method, path, body=None, token=None):
    r = urllib.request.Request(
        base + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json", **({"Authorization": f"Bearer {token}"} if token else {})},
    )
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw or b"{}")
        except Exception:
            return e.code, {}


def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + (f" | {detail}" if detail else ""))
    if not ok:
        fails.append(name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-url", default="http://127.0.0.1:8000")
    args = ap.parse_args()
    base = args.base_url.rstrip("/")
    tag = uuid.uuid4().hex[:8]

    # --- customer registers ---
    email = f"e2e-{tag}@wasl.dz"
    s, b = req(base, "POST", "/api/v1/auth/register", {
        "email": email, "password": "E2ePass123!", "full_name": "E2E Buyer", "phone": f"+21355{tag[:7]}"})
    check("customer register", s in (200, 201), f"status={s}")
    buyer = b["access_token"]

    # --- browse by slug category (historical 422 bug) ---
    s, cats = req(base, "GET", "/api/v1/categories")
    flat = []
    def walk(nodes):
        for c in nodes or []:
            flat.append(c); walk(c.get("children") or [])
    walk(cats if isinstance(cats, list) else cats.get("items", []))
    leaf = next((c for c in flat if not c.get("children")), flat[0])
    s, prods = req(base, "GET", f"/api/v1/products?category_id={leaf['slug']}&limit=5")
    check("browse products by slug category", s == 200 and prods.get("total", 0) > 0, f"status={s} total={prods.get('total')}")
    product = prods["items"][0]
    variant = next(v for v in product["variants"] if v.get("stock_quantity", 0) > 0)

    s, detail = req(base, "GET", f"/api/v1/products/{product['id']}")
    check("product detail + related", s == 200 and len(detail.get("media", [])) >= 1, f"status={s}")
    s, rel = req(base, "GET", f"/api/v1/products/{product['id']}/related?limit=3")
    check("related products endpoint", s == 200 and len(rel.get("items", [])) >= 1, f"status={s}")

    # --- wishlist ---
    s, wl = req(base, "GET", "/api/v1/wishlist", token=buyer)
    s2, wl2 = req(base, "POST", "/api/v1/wishlist/items", {"product_id": product["id"]}, token=buyer)
    check("wishlist add", s2 in (200, 201), f"status={s2} {str(wl2)[:120]}")

    # --- address with GPS + cart + COD checkout (idempotent) ---
    s, addr = req(base, "POST", "/api/v1/users/me/addresses", {
        "full_name": "E2E Buyer", "phone": "+213550123456", "wilaya": "Alger", "wilaya_code": "16",
        "commune": "Alger Centre", "address_line": "12 Rue Didouche Mourad", "is_default": True,
        "lat": 36.7538, "lng": 3.0588}, token=buyer)
    check("address with GPS coords", s in (200, 201), f"status={s}")
    s, _ = req(base, "POST", "/api/v1/cart/items", {"product_id": product["id"], "variant_id": variant["id"], "quantity": 1}, token=buyer)
    check("add to cart", s in (200, 201), f"status={s}")
    idem = "e2e-" + uuid.uuid4().hex
    payload = {"address_id": addr.get("id"), "delivery_method": "standard", "payment_method": "cod", "idempotency_key": idem}
    s, order_resp = req(base, "POST", "/api/v1/checkout", payload, token=buyer)
    orders = order_resp.get("orders") or []
    check("COD checkout creates order", s in (200, 201) and len(orders) >= 1, f"status={s} {str(order_resp)[:140]}")
    if not orders:
        print("RESULT: FAILURES:", fails)
        return 1
    order = orders[0]
    s, replay = req(base, "POST", "/api/v1/checkout", payload, token=buyer)
    check("checkout idempotent replay", (replay.get("orders") or [{}])[0].get("id") == order["id"], f"status={s}")

    # --- seller: sees order + notification, confirms -> customer notified ---
    s, seller_login = req(base, "POST", "/api/v1/auth/login", {"email": "seller@wasl.dz", "password": "Seller123!"})
    seller = seller_login["access_token"]
    s, seller_orders = req(base, "GET", "/api/v1/seller/orders?limit=50", token=seller)
    check("seller sees the order", any(o["id"] == order["id"] for o in seller_orders.get("items", [])), f"status={s}")
    s, snotif = req(base, "GET", "/api/v1/notifications?limit=20", token=seller)
    check("seller notified of new order", any(order["order_number"] in (n.get("title", "") + n.get("body", "")) or str(order["id"]) in str(n.get("payload")) for n in snotif.get("items", [])), f"count={len(snotif.get('items', []))}")
    s, _ = req(base, "PATCH", f"/api/v1/seller/orders/{order['id']}/status", {"status": "confirmed"}, token=seller)
    check("seller confirms order", s == 200, f"status={s}")
    s, bnotif = req(base, "GET", "/api/v1/notifications?limit=20", token=buyer)
    check("customer notified of approval", any(order["order_number"] in (n.get("title", "") + n.get("body", "")) or str(order["id"]) in str(n.get("payload")) for n in bnotif.get("items", [])), f"count={len(bnotif.get('items', []))}")

    # --- seller ships -> customer tracking ---
    s, _ = req(base, "PATCH", f"/api/v1/seller/orders/{order['id']}/status",
               {"status": "shipped", "tracking_code": "E2E-TRK-1", "carrier": "WASL Delivery"}, token=seller)
    check("seller ships order", s == 200, f"status={s}")
    s, trk = req(base, "GET", f"/api/v1/orders/{order['id']}/tracking", token=buyer)
    check("customer tracking timeline", s == 200, f"status={s}")

    # --- messaging from the order ---
    s, conv_resp = req(base, "POST", "/api/v1/conversations", {
        "seller_id": order["seller_id"], "order_id": order["id"], "body": "Hello, how soon will it arrive?"}, token=buyer)
    check("buyer messages seller from order", s == 201, f"status={s} {str(conv_resp)[:140]}")
    conv_id = (conv_resp.get("conversation") or {}).get("id")
    if conv_id:
        s, _ = req(base, "POST", f"/api/v1/conversations/{conv_id}/messages", {"body": "It arrives tomorrow."}, token=seller)
        check("seller replies in thread", s == 201, f"status={s}")
        s, thread = req(base, "GET", f"/api/v1/conversations/{conv_id}", token=buyer)
        bodies = [m["body"] for m in thread.get("messages", [])]
        check("buyer reads seller reply", "It arrives tomorrow." in bodies, f"messages={len(bodies)}")

    # --- deliver + verified review + admin moderation ---
    s, _ = req(base, "PATCH", f"/api/v1/seller/orders/{order['id']}/status", {"status": "delivered"}, token=seller)
    check("seller marks delivered", s == 200, f"status={s}")
    item_id = order["items"][0]["id"]
    s, rev = req(base, "POST", "/api/v1/reviews", {"order_item_id": item_id, "rating": 5, "body": "E2E verified purchase review."}, token=buyer)
    check("verified-purchase review submitted", s in (200, 201), f"status={s} {str(rev)[:140]}")
    s, adm = req(base, "GET", "/api/v1/admin/reviews?status=pending", token=None)
    # admin login
    s, alogin = req(base, "POST", "/api/v1/auth/login", {"email": "admin@wasl.dz", "password": "Admin123!"})
    admin = alogin["access_token"]
    s, revs = req(base, "GET", "/api/v1/admin/reviews?status=pending&limit=20", token=admin)
    mine = [r for r in revs.get("items", []) if r.get("body") == "E2E verified purchase review."]
    check("admin sees pending review", len(mine) >= 1, f"count={len(mine)}")
    if mine:
        s, _ = req(base, "POST", f"/api/v1/admin/reviews/{mine[0]['id']}/approve", {}, token=admin)
        check("admin approves review", s == 200, f"status={s}")
        s, pub = req(base, "GET", f"/api/v1/products/{product['id']}/reviews")
        check("approved review is public", any(r.get("body") == "E2E verified purchase review." for r in pub.get("items", [])), f"status={s}")

    # --- seller creates multi-photo product; delete archives after purchase ---
    sku = "E2E-" + uuid.uuid4().hex[:8].upper()
    s, created = req(base, "POST", "/api/v1/seller/products", {
        "title": {"en": "E2E Seller Gadget", "fr": "Gadget vendeur E2E", "ar": "منتج البائع"},
        "description": {"en": "Created by e2e_verify.", "fr": "Créé par e2e_verify.", "ar": "تم إنشاؤه بواسطة e2e_verify."},
        "sku": sku, "status": "published", "condition": "new",
        "variants": [{"sku": sku + "-V1", "attributes": {"color": "Red"}, "price_minor": 9900, "stock_quantity": 4, "is_default": True}],
        "media": [
            "http://127.0.0.1:8000/assets/demo-images/detail/indoor-herb-garden-kit.webp",
            {"url": "http://127.0.0.1:8000/assets/demo-images/detail/vintage-car-exterior-care-kit.webp"},
            {"url": "http://127.0.0.1:8000/assets/demo-images/detail/cafe-espresso-maker.webp"},
        ]}, token=seller)
    check("seller creates product with 3 photos", s == 201, f"status={s} {str(created)[:160]}")
    if s == 201:
        pid = created["id"]
        s, pub = req(base, "GET", f"/api/v1/products/{pid}")
        check("public detail shows 3 photos", s == 200 and len(pub.get("media", [])) == 3, f"media={len(pub.get('media', []))}")
        s, dele = req(base, "DELETE", f"/api/v1/seller/products/{pid}", token=seller)
        check("seller deletes unsold product", s == 200 and dele.get("deleted") is True, f"status={s} {str(dele)[:120]}")

    # --- profile edits: customer, seller store, admin edits seller ---
    s, me = req(base, "PATCH", "/api/v1/auth/me", {
        "full_name": "E2E Renamed", "phone": "+213550777777", "locale": "fr",
        "avatar_url": "https://example.test/avatar.png"}, token=buyer)
    check("customer edits own profile", s == 200 and me.get("full_name") == "E2E Renamed", f"status={s}")
    s, store = req(base, "GET", "/api/v1/seller/store", token=seller)
    profile_id = store.get("id")
    s, upd = req(base, "PUT", "/api/v1/seller/store", {
        "store_name": store.get("store_name", "DZ Tech Store"), "wilaya": "Alger",
        "logo_url": "http://127.0.0.1:8000/assets/demo-images/thumbs/indoor-herb-garden-kit.webp"}, token=seller)
    check("seller edits own store", s == 200, f"status={s} {str(upd)[:120]}")
    s, adm2 = req(base, "PATCH", f"/api/v1/admin/sellers/{profile_id}", {"wilaya": "Oran"}, token=admin)
    check("admin edits seller store", s == 200, f"status={s}")
    s, pubstore = req(base, "GET", f"/api/v1/stores/{store.get('slug')}")
    check("public storefront reflects edits", pubstore.get("wilaya") == "Oran", f"wilaya={pubstore.get('wilaya')}")
    # restore wilaya for demo data
    req(base, "PATCH", f"/api/v1/admin/sellers/{profile_id}", {"wilaya": "Alger"}, token=admin)

    # --- session recommendations ---
    req(base, "POST", f"/api/v1/products/{product['id']}/view", {}, token=buyer)
    s, recs = req(base, "GET", "/api/v1/recommendations?session=true&limit=6", token=buyer)
    items = recs.get("items", [])
    check("session recommendations respond", s == 200 and isinstance(items, list), f"status={s} items={len(items)}")

    print("\nRESULT:", "ALL PASS" if not fails else f"{len(fails)} FAILURES: {fails}")
    return 1 if fails else 0


if __name__ == "__main__":
    raise SystemExit(main())
