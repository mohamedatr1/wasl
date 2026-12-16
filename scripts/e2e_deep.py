"""Deep E2E probes: returns, suspension visibility, coupon abuse, oversell,
pagination clamps, notification preferences, temp-seller lifecycle.
All probe accounts use e2e-deep-*@wasl.dz so cleanup_test_data.py removes them.
Exit 0 only if every check passes.
"""
import json
import urllib.request
import urllib.error
import uuid

BASE = "http://127.0.0.1:8000"
fails = []


def req(method, path, body=None, token=None):
    r = urllib.request.Request(
        BASE + path, method=method,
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


def register(tag, password="DeepPass123!"):
    email = f"e2e-deep-{tag}-{uuid.uuid4().hex[:8]}@wasl.dz"
    s, b = req("POST", "/api/v1/auth/register", {"email": email, "password": password, "full_name": f"Deep {tag}"})
    assert s in (200, 201), (s, b)
    return b["access_token"], email


def login(email, password):
    s, b = req("POST", "/api/v1/auth/login", {"email": email, "password": password})
    assert s == 200, (s, b)
    return b["access_token"]


def buy(buyer, product, variant, qty=1, coupon=None):
    s, addr = req("POST", "/api/v1/users/me/addresses", {
        "full_name": "Deep Buyer", "phone": "+213550123321", "wilaya": "Alger", "wilaya_code": "16",
        "commune": "Alger Centre", "address_line": "1 Deep Street", "is_default": True}, token=buyer)
    s, _ = req("POST", "/api/v1/cart/items", {"product_id": product["id"], "variant_id": variant["id"], "quantity": qty}, token=buyer)
    assert s in (200, 201), s
    payload = {"address_id": addr["id"], "delivery_method": "standard", "payment_method": "cod",
               "idempotency_key": "deep-" + uuid.uuid4().hex}
    if coupon:
        payload["coupon_code"] = coupon
    s, r = req("POST", "/api/v1/checkout", payload, token=buyer)
    return s, r


def main():
    # demo seller + a fresh in-stock product of theirs
    seller = login("seller@wasl.dz", "Seller123!")
    admin = login("admin@wasl.dz", "Admin123!")
    s, sprods = req("GET", "/api/v1/seller/products?limit=50", token=seller)
    product = variant = None
    for p in sprods.get("items", []):
        if p.get("status") != "published":
            continue
        vs = [v for v in p.get("variants", []) if (v.get("stock_quantity") or 0) > 3]
        priced = [v for v in vs if (v.get("price_minor") or 0) >= 600000]
        if priced:
            product, variant = p, priced[0]
            break
        if vs and product is None:
            product, variant = p, vs[0]
    assert product, "no in-stock demo-seller product"

    buyer, _ = register("buyer")

    # --- pagination clamp: limit=10000 must clamp to 100, not error/serve all
    s, r = req("GET", "/api/v1/products?limit=10000")
    check("pagination limit clamped", s == 200 and len(r.get("items", [])) <= 100, f"status={s} n={len(r.get('items', []))}")
    s, r = req("GET", "/api/v1/products?page=-5&limit=0")
    check("negative/zero pagination handled", s in (200, 422), f"status={s}")

    # --- oversell attempts ---
    s, r = req("POST", "/api/v1/cart/items", {"product_id": product["id"], "variant_id": variant["id"], "quantity": 99999}, token=buyer)
    check("cart rejects quantity beyond stock", s in (400, 409, 422), f"status={s} {str(r)[:120]}")
    s, r = req("POST", "/api/v1/cart/items", {"product_id": product["id"], "variant_id": variant["id"], "quantity": -2}, token=buyer)
    check("cart rejects negative quantity", s == 422, f"status={s}")

    # --- coupon abuse: FREESHIP zeroes delivery; WELCOME10 first-order only ---
    s, addr0 = req("POST", "/api/v1/users/me/addresses", {
        "full_name": "Deep Buyer", "phone": "+213550123322", "wilaya": "Alger", "wilaya_code": "16",
        "commune": "Alger Centre", "address_line": "2 Deep Street", "is_default": True}, token=buyer)
    addr_id = addr0.get("id")
    req("POST", "/api/v1/cart/items", {"product_id": product["id"], "variant_id": variant["id"], "quantity": 1}, token=buyer)
    s, prev = req("POST", "/api/v1/checkout/preview", {"address_id": addr_id, "delivery_method": "standard", "payment_method": "cod", "coupon_code": "FREESHIP"}, token=buyer)
    if (variant.get("price_minor") or 0) >= 500000:
        check("FREESHIP zeroes delivery cost in preview (fee offset by discount, total excludes delivery)",
              s == 200 and prev.get("discount_minor") == prev.get("delivery_fee_minor") and prev.get("total_minor") == prev.get("subtotal_minor"),
              f"status={s} fee={prev.get('delivery_fee_minor')} discount={prev.get('discount_minor')} total={prev.get('total_minor')} subtotal={prev.get('subtotal_minor')}")
    else:
        check("FREESHIP below minimum rejected correctly", s == 400, f"status={s} {str(prev)[:120]}")

    s, order_resp = buy(buyer, product, variant)
    order = (order_resp.get("orders") or [{}])[0]
    check("deep checkout #1 (WELCOME10 baseline order)", s in (200, 201) and bool(order), f"status={s}")
    # second buy reusing WELCOME10 must be rejected at preview
    req("POST", "/api/v1/cart/items", {"product_id": product["id"], "variant_id": variant["id"], "quantity": 1}, token=buyer)
    s, prev2 = req("POST", "/api/v1/checkout/preview", {"address_id": addr_id, "delivery_method": "standard", "payment_method": "cod", "coupon_code": "WELCOME10"}, token=buyer)
    rejected = s != 200 or (prev2.get("discount_minor") or 0) == 0
    check("WELCOME10 rejected on second order", rejected, f"preview status={s} discount={prev2.get('discount_minor')}")

    # --- notification preferences persist ---
    s, prefs = req("GET", "/api/v1/notifications/preferences", token=buyer)
    check("notification prefs readable", s == 200, f"status={s} {str(prefs)[:100]}")
    if s == 200:
        cur = prefs if isinstance(prefs, dict) else {}
        update = dict(cur)
        update["order_updates"] = False
        s, prefs2 = req("PUT", "/api/v1/notifications/preferences", update, token=buyer)
        s2, prefs3 = req("GET", "/api/v1/notifications/preferences", token=buyer)
        check("notification prefs round-trip", s in (200, 201) and (prefs3.get("order_updates") is False), f"put={s} val={prefs3.get('order_updates')}")
        # restore
        if isinstance(prefs3, dict):
            prefs3["order_updates"] = True
            req("PUT", "/api/v1/notifications/preferences", prefs3, token=buyer)

    # --- returns flow: deliver -> request -> admin approve -> stock restored ---
    s, _ = req("PATCH", f"/api/v1/seller/orders/{order['id']}/status", {"status": "confirmed"}, token=seller)
    s, _ = req("PATCH", f"/api/v1/seller/orders/{order['id']}/status", {"status": "processing"}, token=seller)
    s, _ = req("PATCH", f"/api/v1/seller/orders/{order['id']}/status", {"status": "shipped", "tracking_code": "DEEP-TRK", "carrier": "WASL Delivery"}, token=seller)
    s, before = req("GET", f"/api/v1/products/{product['id']}")
    stock_before = sum(v.get("stock_quantity", 0) for v in before.get("variants", []))
    s, _ = req("PATCH", f"/api/v1/seller/orders/{order['id']}/status", {"status": "delivered"}, token=seller)
    check("seller delivers deep order", s == 200, f"status={s}")
    s, ret = req("POST", f"/api/v1/orders/{order['id']}/returns", {"reason": "damaged"}, token=buyer)
    check("buyer requests return (order unchanged until approval)", s in (200, 201), f"status={s} {str(ret)[:140]}")
    s, mine = req("GET", f"/api/v1/orders/{order['id']}", token=buyer)
    check("order not auto-returned before approval", mine.get("status") == "delivered", f"status field={mine.get('status')}")
    s, rets = req("GET", "/api/v1/admin/returns?limit=20", token=admin)
    pending = [r for r in rets.get("items", []) if r.get("order_id") == order["id"]]
    check("admin sees pending return", len(pending) >= 1, f"status={s} found={len(pending)}")
    if pending:
        rid = pending[0]["id"]
        s, _ = req("POST", f"/api/v1/admin/returns/{rid}/approve", {}, token=admin)
        check("admin approves return", s == 200, f"status={s}")
        s, after = req("GET", f"/api/v1/products/{product['id']}")
        stock_after = sum(v.get("stock_quantity", 0) for v in after.get("variants", []))
        ret_qty = sum(i.get("quantity", 1) for i in order.get("items", []) if i.get("product_id") == product["id"])
        check("return restocks inventory", stock_after == stock_before + ret_qty, f"before={stock_before} after={stock_after} qty={ret_qty}")
        s, mine2 = req("GET", f"/api/v1/orders/{order['id']}", token=buyer)
        check("order becomes returned after approval", mine2.get("status") == "returned", f"status={mine2.get('status')}")

    # --- temp seller lifecycle: create product -> suspend -> hidden -> reactivate ---
    tseller, temail = register("tempseller")
    # promote to seller + store via seller API (PUT store creates profile pending-> use admin approve)
    s, store = req("PUT", "/api/v1/seller/store", {"store_name": f"Temp Store {tag}" if (tag := uuid.uuid4().hex[:6]) else "Temp", "wilaya": "Alger"}, token=tseller)
    check("temp seller store created", s in (200, 201), f"status={s} {str(store)[:140]}")
    profile_id = store.get("id")
    if profile_id:
        s, _ = req("POST", f"/api/v1/admin/sellers/{profile_id}/approve", {}, token=admin)
        check("admin approves temp seller", s == 200, f"status={s}")
        sku = "DEEP-" + uuid.uuid4().hex[:8].upper()
        s, created = req("POST", "/api/v1/seller/products", {
            "title": {"en": "Deep Probe Gadget", "fr": "Gadget sonde", "ar": "منتج فحص"},
            "description": {"en": "probe", "fr": "probe", "ar": "فحص"},
            "sku": sku, "status": "published", "condition": "new",
            "variants": [{"sku": sku + "-V1", "attributes": {"c": "x"}, "price_minor": 77700, "stock_quantity": 2, "is_default": True}],
            "media": [{"url": "http://127.0.0.1:8000/assets/demo-images/detail/indoor-herb-garden-kit.webp"}],
        }, token=tseller)
        check("temp seller creates product", s == 201, f"status={s} {str(created)[:140]}")
        if s == 201:
            pid = created["id"]
            s, pub = req("GET", f"/api/v1/products/{pid}")
            check("temp product publicly visible", s == 200, f"status={s}")
            s, _ = req("PATCH", f"/api/v1/admin/sellers/{profile_id}", {"status": "suspended"}, token=admin)
            check("admin suspends temp seller", s == 200, f"status={s}")
            s, pub2 = req("GET", f"/api/v1/products/{pid}")
            check("suspended seller product hidden publicly", s == 404, f"status={s}")
            s, _ = req("PATCH", f"/api/v1/admin/sellers/{profile_id}", {"status": "approved"}, token=admin)
            s, pub3 = req("GET", f"/api/v1/products/{pid}")
            check("reactivated seller product visible again", s == 200, f"status={s}")
            req("DELETE", f"/api/v1/seller/products/{pid}", token=tseller)

    print("\nRESULT:", "ALL PASS" if not fails else f"{len(fails)} FAILURES: {fails}")
    return 1 if fails else 0


if __name__ == "__main__":
    raise SystemExit(main())
