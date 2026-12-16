"""Live E2E probes for Part 6 features against a running WASL API.

Covers: multipart image upload + static serving, variant-level media with
primary/cover reorder, seller payout details, admin payouts listing
authorization, realtime SSE message delivery + typing/read endpoints.
All probe accounts use e2e-p6-*@wasl.dz so cleanup_test_data.py removes them.
Exit 0 only if every check passes.
"""
import http.client
import json
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

BASE = "http://127.0.0.1:8000"
API = BASE + "/api/v1"
TS = int(time.time())
fails = []

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


def req(method, path, token=None, body=None):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(API + path, data=data, method=method,
                               headers={"Content-Type": "application/json",
                                        **({"Authorization": f"Bearer {token}"} if token else {})})
    try:
        with urllib.request.urlopen(r, timeout=20) as resp:
            raw = resp.read()
            try:
                return resp.status, json.loads(raw or b"{}")
            except Exception:
                return resp.status, raw
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw or b"{}")
        except Exception:
            return e.code, raw


def check(name, cond, extra=""):
    print(("PASS " if cond else "FAIL ") + name + (f" | {extra}" if extra else ""))
    if not cond:
        fails.append(name)


def upload(token, data=PNG, kind="product", filename="p6.png"):
    boundary = "----waslp6" + uuid.uuid4().hex
    parts = []
    parts.append(f"--{boundary}\r\nContent-Disposition: form-data; name=\"kind\"\r\n\r\n{kind}\r\n".encode())
    parts.append(
        (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{filename}\"\r\n"
         "Content-Type: image/png\r\n\r\n").encode() + data + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode())
    body = b"".join(parts)
    r = urllib.request.Request(API + "/uploads/image", data=body, method="POST",
                               headers={"Content-Type": f"multipart/form-data; boundary={boundary}",
                                        **({"Authorization": f"Bearer {token}"} if token else {})})
    try:
        with urllib.request.urlopen(r, timeout=20) as resp:
            return resp.status, json.loads(resp.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def get_public(url):
    try:
        with urllib.request.urlopen(url, timeout=10) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, b""


def main():
    # 0. health
    try:
        with urllib.request.urlopen(BASE + "/health", timeout=10) as resp:
            s, h = resp.status, json.loads(resp.read())
    except Exception as exc:
        print("FAIL health", exc)
        sys.exit(1)
    check("health", s == 200 and h.get("status") == "ok")

    # 1. seller onboarding (customer -> pending seller)
    seller_email = f"e2e-p6-seller-{TS}@{ 'wasl.dz'}"
    pw = "Passw0rd!123"
    s, reg = req("POST", "/auth/register", body={"email": seller_email, "password": pw, "full_name": "E2E P6 Seller"})
    check("register seller", s == 201, str(s))
    stok = reg["access_token"]
    s, store = req("PUT", "/seller/store", token=stok, body={
        "store_name": f"E2E P6 Store {TS}", "description": {"en": "part6 probe"}})
    check("onboarding pending seller", s == 200 and store.get("status") == "pending", str(store.get("status")))
    sid = store["id"]

    # 2. uploads
    s, up = upload(stok, kind="product")
    check("upload image 201", s == 201 and str(up.get("path", "")).startswith("/uploads/product/"), f"{s} {up.get('path')}")
    if s == 201:
        code, content = get_public(BASE + up["path"])
        check("uploaded image served", code == 200 and content == PNG)
    s, bad = upload(stok, data=b"definitely not an image", kind="product")
    check("upload rejects non-image", s == 422)
    s, _ = upload(None, kind="product")
    check("upload requires auth", s == 401)

    # 3. product with variants and variant-level media
    sku_base = "P6-" + uuid.uuid4().hex[:8].upper()
    s, prod = req("POST", "/seller/products", token=stok, body={
        "title": {"en": "P6 Gallery Product"}, "sku": sku_base, "status": "draft",
        "variants": [
            {"sku": sku_base + "-RED", "attributes": {"color": "red"}, "price_minor": 100000, "stock_quantity": 4},
            {"sku": sku_base + "-BLUE", "attributes": {"color": "blue"}, "price_minor": 110000, "stock_quantity": 4},
        ],
        "media": [{"url": up["path"] if isinstance(up, dict) and up.get("path") else "https://example.test/a.jpg", "alt_text": "first", "sort_order": 0}],
    })
    check("create product with variants", s == 201, str(s))
    pid = prod["id"]
    vid_red = next(v["id"] for v in prod["variants"] if v["attributes"].get("color") == "red")
    vid_blue = next(v["id"] for v in prod["variants"] if v["attributes"].get("color") == "blue")
    s, patched = req("PATCH", f"/seller/products/{pid}", token=stok, body={"media": [
        {"url": "https://example.test/blue.jpg", "alt_text": "Blue", "variant_id": vid_blue, "is_primary": False, "sort_order": 0},
        {"url": "https://example.test/red.jpg", "alt_text": "Red", "variant_id": vid_red, "is_primary": True, "sort_order": 1},
        {"url": "https://example.test/shared.jpg", "alt_text": "Shared", "sort_order": 2},
    ]})
    check("patch variant media 200", s == 200, str(s))
    media = patched.get("media", [])
    check("primary media floats first", len(media) == 3 and media[0].get("alt_text") == "Red" and media[0].get("is_primary") is True)
    check("variant_id persisted", media[0].get("variant_id") == vid_red and any(m.get("variant_id") == vid_blue for m in media))
    check("cover_url matches primary", patched.get("cover_url") == media[0].get("url"))
    s, badm = req("PATCH", f"/seller/products/{pid}", token=stok, body={"media": [
        {"url": "https://example.test/x.jpg", "variant_id": 99999999}]})
    check("foreign variant_id rejected", s == 400 and badm.get("error", {}).get("code") == "variant_not_found")

    # 4. payout details
    s, _ = req("PUT", "/seller/payout-details", token=stok, body={
        "method": "crypto", "account_name": "X", "account_number": "12345"})
    check("payout details validation", s == 422)
    s, pd = req("PUT", "/seller/payout-details", token=stok, body={
        "method": "ccp", "account_name": "E2E P6 Seller", "account_number": "0012345678 12", "bank_name": "Alger Centre"})
    check("payout details saved", s == 200 and pd.get("configured") is True, str(pd))
    s, pd2 = req("GET", "/seller/payout-details", token=stok)
    check("payout details read back", s == 200 and pd2.get("account_number") == "0012345678 12")

    # 5. realtime SSE messaging
    buyer_email = f"e2e-p6-buyer-{TS}@wasl.dz"
    s, breg = req("POST", "/auth/register", body={"email": buyer_email, "password": pw, "full_name": "E2E P6 Buyer"})
    check("register buyer", s == 201, str(s))
    btok = breg["access_token"]
    s, conv = req("POST", "/conversations", token=btok, body={"seller_id": sid})
    check("empty conversation created", s == 201 and conv.get("message") is None)
    cid = conv["conversation"]["id"]
    # open SSE as buyer, then seller sends a message and the stream must deliver it
    conn = http.client.HTTPConnection("127.0.0.1", 8000, timeout=12)
    conn.request("GET", f"/api/v1/conversations/stream?token={btok}", headers={"Accept": "text/event-stream"})
    resp = conn.getresponse()
    check("SSE stream opens", resp.status == 200 and "text/event-stream" in (resp.getheader("content-type") or ""), str(resp.status))
    # read connected frame
    sse_events = []
    try:
        deadline = time.time() + 6
        buf = ""
        # trigger message after stream connected
        sent_body = "SSE realtime hello"
        s, sm = req("POST", f"/conversations/{cid}/messages", token=stok, body={"body": sent_body})
        check("seller sends message", s == 201 and sm.get("body") == sent_body)
        while time.time() < deadline:
            line = resp.fp.readline()
            if not line:
                break
            text = line.decode("utf-8", "replace").strip()
            if text.startswith("data:"):
                try:
                    sse_events.append(json.loads(text[5:].strip()))
                except Exception:
                    pass
            if any(e.get("type") == "message" for e in sse_events):
                break
        msg_events = [e for e in sse_events if e.get("type") == "message"]
        check("SSE delivered message event", bool(msg_events) and msg_events[0]["message"]["body"] == sent_body,
              str([e.get("type") for e in sse_events]))
    finally:
        conn.close()
    s, _ = req("POST", f"/conversations/{cid}/typing", token=btok)
    check("typing endpoint", s == 200)
    s, _ = req("POST", f"/conversations/{cid}/read", token=btok)
    check("read endpoint", s == 200)
    s, detail = req("GET", f"/conversations/{cid}", token=btok)
    check("conversation detail + read_at", s == 200 and len(detail.get("messages", [])) == 1 and detail["messages"][0].get("read_at"))
    s, bad_stream = req("GET", "/conversations/stream?token=bad", token=None)
    # req uses API + path; stream with bad token should 401
    check("SSE rejects bad token", s == 401)

    # 6. admin payouts list + authorization
    s, alog = req("POST", "/auth/login", body={"email": "admin@wasl.dz", "password": "Admin123!"})
    check("admin login", s == 200, str(s))
    if s == 200:
        atok = alog["access_token"]
        s, pl = req("GET", "/admin/payouts", token=atok)
        check("admin payouts list", s == 200 and "summary" in pl and "items" in pl)
        s, _ = req("GET", "/admin/payouts", token=btok)
        check("customer forbidden from admin payouts", s == 403)

    # cleanup accounts (uploaded file removed from local disk; cleanup script catches any rows)
    if isinstance(up, dict) and up.get("path"):
        rel = up["path"].lstrip("/")
        if rel.startswith("uploads/"):
            fp = Path(__file__).resolve().parents[1] / "services" / "api" / rel
            try:
                fp.unlink(missing_ok=True)
            except Exception:
                pass
    req("POST", "/auth/delete-account", token=stok, body={"password": pw})
    req("POST", "/auth/delete-account", token=btok, body={"password": pw})

    print()
    if fails:
        print(f"{len(fails)} FAILED: {fails}")
        sys.exit(1)
    print("RESULT: ALL PASS (part 6 live E2E)")


if __name__ == "__main__":
    main()
