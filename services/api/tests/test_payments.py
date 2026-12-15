import hashlib
import hmac
import json
import time
import urllib.parse
import uuid

import httpx
import pytest

from app.config import get_settings
from app.errors import AppError
from app.payments import SandboxProvider, StripeProvider, get_provider_for_method, verify_stripe_signature
from conftest import H, register_user, make_seller, make_product, make_address
from test_cart_checkout import add_to_cart

WHSEC = "whsec_test_123"


def _sign(payload: bytes, secret: str, ts: int = None):
    ts = int(time.time()) if ts is None else ts
    sig = hmac.new(secret.encode(), f"{ts}.".encode() + payload, hashlib.sha256).hexdigest()
    return f"t={ts},v1={sig}"


def test_card_unconfigured_raises_503_and_sandbox_ok():
    with pytest.raises(AppError) as ei:
        get_provider_for_method("card")
    assert ei.value.status == 503 and ei.value.code == "payment_provider_not_configured"
    p = get_provider_for_method("sandbox")
    assert isinstance(p, SandboxProvider)
    session = p.create_checkout_session(amount_minor=12345)
    assert session["id"].startswith("sandbox_") and session["url"] is None
    assert get_provider_for_method("cod") is None


def test_stripe_provider_mock_transport_no_live_calls():
    captured = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured["url"] = str(request.url)
        captured["auth"] = request.headers.get("authorization")
        captured["form"] = urllib.parse.parse_qs(request.content.decode())
        return httpx.Response(200, json={"id": "cs_test_123", "url": "https://checkout.stripe.com/c/pay/cs_test_123", "status": "open"})

    provider = StripeProvider("sk_test_abc", transport=httpx.MockTransport(handler), success_url="http://localhost:8000/ok", cancel_url="http://localhost:8000/no")
    out = provider.create_checkout_session(amount_minor=140000, currency="DZD", metadata={"checkout_group_id": "g1"}, product_name="VORIO order x")
    assert out["id"] == "cs_test_123" and out["url"].endswith("cs_test_123")
    assert captured["url"] == "https://api.stripe.com/v1/checkout/sessions"
    assert captured["auth"] == "Bearer sk_test_abc"
    form = captured["form"]
    assert form["line_items[0][price_data][unit_amount]"] == ["140000"]  # centimes 1:1
    assert form["line_items[0][price_data][currency]"] == ["dzd"]
    assert form["metadata[checkout_group_id]"] == ["g1"]
    assert form["mode"] == ["payment"]


def test_checkout_card_unconfigured_503_no_order_no_stock_loss(client):
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=10000, stock=4)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=2)
    r = client.post("/api/v1/checkout/preview", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "card"})
    assert r.status_code == 503 and r.json()["error"]["code"] == "payment_provider_not_configured"
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "card", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 503 and r.json()["error"]["code"] == "payment_provider_not_configured"
    assert client.get("/api/v1/orders", headers=H(buyer["token"])).json()["total"] == 0
    assert client.get(f"/api/v1/products/{p['id']}").json()["variants"][0]["stock_quantity"] == 4


class _StubStripe:
    name = "stripe"

    def create_checkout_session(self, amount_minor, currency="DZD", metadata=None, product_name="", success_url=None, cancel_url=None):
        return {"id": "cs_stub_1", "provider_ref": "cs_stub_1", "url": "https://checkout.stripe.com/c/pay/cs_stub_1", "status": "open"}


def test_card_checkout_and_webhook_valid_invalid_replay(client, monkeypatch):
    monkeypatch.setattr(get_settings(), "stripe_webhook_secret", WHSEC)
    monkeypatch.setattr("app.routers.cart_checkout.get_provider_for_method", lambda method, settings=None: _StubStripe())
    buyer = register_user(client, "buyer"); seller = make_seller(client)
    p = make_product(client, seller, price_minor=100000, stock=5)
    addr = make_address(client, buyer["token"])
    add_to_cart(client, buyer["token"], p, qty=1)
    r = client.post("/api/v1/checkout", headers=H(buyer["token"]), json={"address_id": addr["id"], "delivery_method": "standard", "payment_method": "card", "idempotency_key": f"k-{uuid.uuid4().hex}"})
    assert r.status_code == 201, r.text
    body = r.json()
    order = body["orders"][0]
    assert body["payment_method"] == "card" and body["payment_provider"] == "stripe" and body["is_sandbox_payment"] is False
    assert body["checkout_url"] == "https://checkout.stripe.com/c/pay/cs_stub_1" and body["provider_ref"] == "cs_stub_1"
    assert order["payment_status"] == "awaiting_payment" and order["status"] == "pending_payment"

    def webhook(event_id, sig_secret=WHSEC, ts=None, mutate=None):
        obj = {"id": "cs_stub_1", "payment_status": "paid", "currency": "dzd", "livemode": False,
               "amount_total": body["total_minor"], "payment_intent": "pi_stub_1",
               "metadata": {"checkout_group_id": body["checkout_group_id"]}}
        if mutate:
            mutate(obj)
        payload = json.dumps({"id": event_id, "type": "checkout.session.completed", "data": {"object": obj}}).encode()
        return client.post("/api/v1/payments/webhooks/stripe", content=payload, headers={"Stripe-Signature": _sign(payload, sig_secret, ts)})

    # invalid signature -> 400, nothing applied
    r = webhook("evt_bad_1", sig_secret="whsec_wrong")
    assert r.status_code == 400 and r.json()["error"]["code"] == "invalid_signature"
    got = client.get(f"/api/v1/orders/{order['id']}", headers=H(buyer["token"])).json()
    assert got["payment_status"] == "awaiting_payment"
    # expired timestamp -> 400
    r = webhook("evt_old_1", ts=int(time.time()) - 10000)
    assert r.status_code == 400
    # amount mismatch -> 400, nothing applied
    r = webhook("evt_amt_1", mutate=lambda o: o.update({"amount_total": 1}))
    assert r.status_code == 400 and r.json()["error"]["code"] == "amount_mismatch"
    # valid -> applied, payment paid, order paid_card + confirmed
    r = webhook("evt_ok_1")
    assert r.status_code == 200 and r.json()["applied"] is True, r.text
    got = client.get(f"/api/v1/orders/{order['id']}", headers=H(buyer["token"])).json()
    assert got["payment_status"] == "paid_card" and got["status"] == "confirmed"
    assert got["payments"][0]["method"] == "card" and got["payments"][0]["status"] == "paid" and got["payments"][0]["provider_ref"] == "cs_stub_1"
    # replay same event -> duplicate, still 200, no double-apply error
    r = webhook("evt_ok_1")
    assert r.status_code == 200 and r.json()["duplicate"] is True


def test_verify_signature_unit():
    payload = b'{"id":"evt_1"}'
    header = _sign(payload, "whsec_x")
    assert verify_stripe_signature(payload, header, "whsec_x") is True
    assert verify_stripe_signature(payload + b" ", header, "whsec_x") is False
    assert verify_stripe_signature(payload, header, "whsec_other") is False
    assert verify_stripe_signature(payload, "garbage", "whsec_x") is False
