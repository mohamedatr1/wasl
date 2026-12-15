import json, urllib.request, urllib.error, uuid, sys

BASE = "http://127.0.0.1:8000"
fails = []
def req(method, path, body=None, token=None):
    r = urllib.request.Request(BASE + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json", **({"Authorization": f"Bearer {token}"} if token else {})})
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, json.loads(resp.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")
def check(name, cond, extra=""):
    print(("PASS " if cond else "FAIL ") + name + (f" | {extra}" if extra else ""))
    if not cond: fails.append(name)

s, h = req("GET", "/health"); check("health", s == 200 and h.get("status") == "ok", str(h))

def login(email, pw):
    s, b = req("POST", "/api/v1/auth/login", {"email": email, "password": pw})
    assert s == 200, (s, b)
    return b["access_token"]

cust = login("customer@vorio.dz", "Customer123!"); check("customer login", bool(cust))
seller = login("seller@vorio.dz", "Seller123!"); check("seller login", bool(seller))
admin = login("admin@vorio.dz", "Admin123!"); check("admin login", bool(admin))

s, prods = req("GET", "/api/v1/products?limit=5&in_stock=true")
items = prods.get("items", [])
check("catalog published products", s == 200 and prods.get("total", 0) >= 120, f"total={prods.get('total')}")
media_url = ""
if items:
    for m in items[0].get("media", []) or []:
        u = m.get("url", "")
        if u: media_url = u; break
check("media url absolute", media_url.startswith("http"), media_url[:90])
if media_url.startswith("http"):
    try:
        with urllib.request.urlopen(media_url, timeout=30) as resp:
            data = resp.read()
        check("product image serves 200 jpeg", resp.status == 200 and len(data) > 10000, f"{len(data)} bytes {resp.headers.get('Content-Type')}")
    except Exception as e:
        check("product image serves 200 jpeg", False, repr(e))

s, sp = req("GET", "/api/v1/seller/products?limit=1", token=seller)
sprod = (sp.get("items") or [{}])[0]
s, detail = req("GET", f"/api/v1/products/{sprod.get('id') or sprod.get('slug')}")
variants = [v for v in detail.get("variants", []) if (v.get("stock_quantity") or v.get("stock") or 0) > 0]
check("seller product detail + in-stock variant", s == 200 and len(variants) > 0, f"product={detail.get('id')}")
var = variants[0] if variants else {}

s, addr = req("POST", "/api/v1/users/me/addresses", {"full_name": "Smoke Buyer", "phone": "+213550111222", "wilaya": "Alger", "wilaya_code": "16", "commune": "Alger Centre", "address_line": "12 Rue Didouche Mourad", "is_default": True}, token=cust)
check("create address", s in (200, 201), f"status={s} {str(addr)[:120]}")

s, cart = req("POST", "/api/v1/cart/items", {"product_id": detail.get("id"), "variant_id": var.get("id"), "quantity": 1}, token=cust)
check("add to cart", s in (200, 201) and len(cart.get("items", [])) >= 1, f"status={s}")

payload = {"address_id": addr.get("id"), "delivery_method": "standard", "payment_method": "cod"}
s, prev = req("POST", "/api/v1/checkout/preview", payload, token=cust)
check("checkout preview totals", s == 200 and any(k in json.dumps(prev) for k in ("total", "subtotal")), f"status={s} {str(prev)[:160]}")

key = "smoke-" + uuid.uuid4().hex
s, order_resp = req("POST", "/api/v1/checkout", {**payload, "idempotency_key": key}, token=cust)
orders = order_resp.get("orders") or ([order_resp] if order_resp.get("id") else [])
check("COD checkout creates order(s)", s in (200, 201) and len(orders) >= 1, f"status={s} {str(order_resp)[:160]}")
oid = orders[0].get("id") if orders else None

s2, replay = req("POST", "/api/v1/checkout", {**payload, "idempotency_key": key}, token=cust)
replay_orders = replay.get("orders") or ([replay] if replay.get("id") else [])
check("idempotent replay same order", s2 in (200, 201) and replay_orders and replay_orders[0].get("id") == oid, f"status={s2}")

s, so = req("GET", "/api/v1/seller/orders?limit=50", token=seller)
sids = [o.get("id") for o in (so.get("items") or [])]
check("seller sees own order", oid in sids, f"seller orders={len(sids)}")

s, patched = req("PATCH", f"/api/v1/seller/orders/{oid}/status", {"status": "confirmed"}, token=seller)
check("seller confirms order", s == 200, f"status={s} {str(patched)[:140]}")

s, mine = req("GET", f"/api/v1/orders/{oid}", token=cust)
check("customer sees updated status", s == 200 and (mine.get("status") in ("confirmed", "processing")), f"status={mine.get('status')}")

s, trk = req("GET", f"/api/v1/orders/{oid}/tracking", token=cust)
check("customer tracking timeline", s == 200, f"status={s} {str(trk)[:120]}")

s, home = req("GET", "/api/v1/home")
check("home sections", s == 200 and isinstance(home, dict) and len(home) >= 4, f"keys={list(home)[:8]}")

s, adm = req("GET", "/api/v1/admin/analytics/summary", token=admin)
check("admin analytics", s == 200, f"status={s}")
s, sett = req("GET", "/api/v1/admin/settings", token=admin)
check("admin settings VORIO", s == 200 and sett.get("platform_name") == "VORIO", str(sett)[:120])
s, zones = req("GET", "/api/v1/admin/delivery-zones?limit=100", token=admin)
check("58 wilaya zones", s == 200 and zones.get("total", 0) >= 58, f"total={zones.get('total')}")

print("\nRESULT:", "ALL PASS" if not fails else f"{len(fails)} FAILURES: {fails}")
sys.exit(1 if fails else 0)
