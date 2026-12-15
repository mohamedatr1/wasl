"""Live security smoke checks against a running WASL API.

Usage:
  python scripts/security_check.py [--base-url http://127.0.0.1:8000] [--prod-base-url http://127.0.0.1:8010]

Checks (each prints PASS/FAIL with evidence):
 1. Unauthenticated admin access is rejected.
 2. Customer token cannot access admin endpoints (403).
 3. Seller cannot access another seller's order (IDOR, full mini-flow).
 4. Unknown CORS origin receives no Access-Control-Allow-Origin.
 5. Security headers present (nosniff, frame deny) on API responses.
 6. Password-reset request never returns a token (default config).
 7. SQL-injection-shaped search input is handled safely (200 or 400, never 500).
 8. (prod instance) Sandbox checkout is rejected in production mode.
Exit code 0 only if every enabled check passes. Requires the server's
rate limits to tolerate a handful of auth calls (default dev limits fine).
"""
import argparse
import json
import sys
import urllib.request
import urllib.error
import uuid


def req(base, method, path, body=None, token=None, headers=None):
    h = {"Content-Type": "application/json"}
    if token:
        h["Authorization"] = f"Bearer {token}"
    if headers:
        h.update(headers)
    r = urllib.request.Request(
        base + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers=h,
    )
    try:
        with urllib.request.urlopen(r, timeout=20) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw else {}), resp.headers
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw or b"{}"), e.headers
        except Exception:
            return e.code, {}, e.headers


def register(base, tag):
    email = f"seccheck-{tag}-{uuid.uuid4().hex[:8]}@wasl.dz"
    s, b, _ = req(base, "POST", "/api/v1/auth/register", {
        "email": email, "password": "CheckPass123!", "full_name": f"SecCheck {tag}",
    })
    assert s in (200, 201), (s, b)
    return b["access_token"], email


fails = []


def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + (f" | {detail}" if detail else ""))
    if not ok:
        fails.append(name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-url", default="http://127.0.0.1:8000")
    ap.add_argument("--prod-base-url", default="")
    args = ap.parse_args()
    base = args.base_url.rstrip("/")

    s, _, h = req(base, "GET", "/health")
    check("health endpoint", s == 200, f"status={s}")

    s, b, hdrs = req(base, "GET", "/api/v1/admin/users", headers={"Origin": "http://evil.example.com"})
    check("unauthenticated admin rejected", s in (401, 403), f"status={s}")
    check("evil CORS origin not echoed", hdrs.get("Access-Control-Allow-Origin") != "http://evil.example.com",
          f"ACAO={hdrs.get('Access-Control-Allow-Origin')}")

    tok_a, email_a = register(base, "a")
    s, b, hdrs = req(base, "GET", "/api/v1/admin/users", token=tok_a)
    check("customer token blocked from admin", s == 403, f"status={s}")
    check("security headers present", hdrs.get("X-Content-Type-Options") == "nosniff" and hdrs.get("X-Frame-Options") == "DENY",
          f"nosniff={hdrs.get('X-Content-Type-Options')} frame={hdrs.get('X-Frame-Options')}")

    s, b, _ = req(base, "POST", "/api/v1/auth/password-reset/request", {"email": email_a})
    leaked = isinstance(b, dict) and "reset_token" in json.dumps(b)
    check("password-reset token not exposed", s == 200 and not leaked, f"status={s} leaked={leaked}")

    s, b, _ = req(base, "GET", "/api/v1/products?search=" + urllib.parse.quote("' OR 1=1 --") + "&limit=1")
    check("sqli-shaped search handled safely", s in (200, 400, 422), f"status={s}")

    # IDOR mini-flow: A buys a COD item; B must not read A's order.
    tok_b, _ = register(base, "b")
    s, prods, _ = req(base, "GET", "/api/v1/products?in_stock=true&limit=5")
    item = None
    for p in prods.get("items", []):
        vs = [v for v in p.get("variants", []) if (v.get("stock_quantity") or 0) > 0]
        if vs:
            item = (p, vs[0])
            break
    if not item:
        check("idor setup (in-stock product)", False, "no product found")
    else:
        p, v = item
        s, addr, _ = req(base, "POST", "/api/v1/users/me/addresses", {
            "full_name": "Sec Check", "phone": "+213550999000", "wilaya": "Alger",
            "wilaya_code": "16", "commune": "Alger Centre", "address_line": "1 Rue Test", "is_default": True,
        }, token=tok_a)
        s, cart, _ = req(base, "POST", "/api/v1/cart/items", {"product_id": p["id"], "variant_id": v["id"], "quantity": 1}, token=tok_a)
        s, order_resp, _ = req(base, "POST", "/api/v1/checkout", {
            "address_id": addr.get("id"), "delivery_method": "standard", "payment_method": "cod",
            "idempotency_key": "seccheck-" + uuid.uuid4().hex,
        }, token=tok_a)
        orders = order_resp.get("orders") or []
        check("idor setup checkout", s in (200, 201) and len(orders) >= 1, f"status={s}")
        if orders:
            oid = orders[0]["id"]
            s2, _, _ = req(base, "GET", f"/api/v1/orders/{oid}", token=tok_b)
            check("cross-user order IDOR blocked", s2 in (403, 404), f"status={s2}")
            s3, _, _ = req(base, "GET", f"/api/v1/orders/{oid}", token=tok_a)
            check("owner can read own order", s3 == 200, f"status={s3}")

    if args.prod_base_url:
        pbase = args.prod_base_url.rstrip("/")
        ptok, _ = register(pbase, "prod")
        s, prods, _ = req(pbase, "GET", "/api/v1/products?in_stock=true&limit=5")
        pitem = None
        for p in prods.get("items", []):
            vs = [v for v in p.get("variants", []) if (v.get("stock_quantity") or 0) > 0]
            if vs:
                pitem = (p, vs[0]); break
        if pitem:
            p, v = pitem
            s, addr, _ = req(pbase, "POST", "/api/v1/users/me/addresses", {
                "full_name": "Prod Check", "phone": "+213550999001", "wilaya": "Alger",
                "wilaya_code": "16", "commune": "Alger Centre", "address_line": "1 Rue Test", "is_default": True,
            }, token=ptok)
            req(pbase, "POST", "/api/v1/cart/items", {"product_id": p["id"], "variant_id": v["id"], "quantity": 1}, token=ptok)
            s, b, _ = req(pbase, "POST", "/api/v1/checkout/preview", {
                "address_id": addr.get("id"), "delivery_method": "standard", "payment_method": "sandbox",
            }, token=ptok)
            check("sandbox payments rejected in production", s == 400, f"status={s} body={str(b)[:120]}")
        else:
            check("prod sandbox check setup", False, "no in-stock product on prod instance")

    print("\nRESULT:", "ALL PASS" if not fails else f"{len(fails)} FAILURES: {fails}")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
