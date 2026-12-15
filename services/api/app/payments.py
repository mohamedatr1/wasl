"""Payment provider abstraction.

- SandboxProvider: existing simulated behavior (clearly flagged, never real money).
- StripeProvider: ready-to-enable Stripe Checkout via plain httpx calls to
  api.stripe.com (no stripe SDK dependency). Only active when STRIPE_SECRET_KEY
  is configured; otherwise the card method raises 503 — never fake success.

Money: amount_minor is DZD centimes; Stripe unit_amount is also in the
currency's smallest unit (centimes for DZD), so the conversion is 1:1.
"""
import hashlib
import hmac
import secrets
import time

import httpx

from app.config import get_settings
from app.errors import AppError

STRIPE_API_BASE = "https://api.stripe.com/v1"
WEBHOOK_TOLERANCE_SECONDS = 300


class SandboxProvider:
    name = "sandbox"

    def create_checkout_session(self, amount_minor, currency="DZD", metadata=None, product_name="VORIO order", success_url=None, cancel_url=None):
        ref = "sandbox_" + secrets.token_hex(8)
        return {"id": ref, "provider_ref": ref, "url": None, "status": "simulated_paid"}


class StripeProvider:
    name = "stripe"

    def __init__(self, secret_key, webhook_secret="", success_url="", cancel_url="", transport=None):
        self.secret_key = secret_key or ""
        self.webhook_secret = webhook_secret or ""
        self.success_url = success_url or ""
        self.cancel_url = cancel_url or ""
        self.transport = transport

    @property
    def configured(self) -> bool:
        return bool(self.secret_key)

    def create_checkout_session(self, amount_minor, currency="DZD", metadata=None, product_name="VORIO order", success_url=None, cancel_url=None):
        if not self.configured:
            raise AppError(503, "payment_provider_not_configured", "Card payments are not configured (STRIPE_SECRET_KEY is not set)")
        data = {
            "mode": "payment",
            "success_url": success_url or self.success_url,
            "cancel_url": cancel_url or self.cancel_url,
            "line_items[0][quantity]": "1",
            "line_items[0][price_data][currency]": currency.lower(),
            "line_items[0][price_data][unit_amount]": str(int(amount_minor)),
            "line_items[0][price_data][product_data][name]": product_name,
        }
        for k, v in (metadata or {}).items():
            data[f"metadata[{k}]"] = str(v)
        try:
            with httpx.Client(transport=self.transport, timeout=30) as client:
                resp = client.post(
                    f"{STRIPE_API_BASE}/checkout/sessions",
                    data=data,
                    headers={"Authorization": f"Bearer {self.secret_key}"},
                )
                resp.raise_for_status()
                payload = resp.json()
        except httpx.HTTPError as exc:
            raise AppError(502, "payment_provider_error", f"Stripe checkout session creation failed: {exc}")
        return {"id": payload.get("id"), "provider_ref": payload.get("id"), "url": payload.get("url"), "status": payload.get("status")}

    def _request(self, method, path, data=None, idempotency_key=None):
        if not self.configured:
            raise AppError(503, "payment_provider_not_configured", "Card payments are not configured (STRIPE_SECRET_KEY is not set)")
        headers = {"Authorization": f"Bearer {self.secret_key}"}
        if idempotency_key:
            headers["Idempotency-Key"] = idempotency_key
        try:
            with httpx.Client(transport=self.transport, timeout=30) as client:
                resp = client.request(method, f"{STRIPE_API_BASE}{path}", data=data or {}, headers=headers)
                resp.raise_for_status()
                return resp.json()
        except httpx.HTTPError as exc:
            raise AppError(502, "payment_provider_error", f"Stripe API request failed: {exc}")

    def retrieve_payment_intent(self, checkout_session_id) -> str:
        payload = self._request("GET", f"/checkout/sessions/{checkout_session_id}")
        pi = payload.get("payment_intent")
        if not pi:
            raise AppError(502, "payment_provider_error", "Stripe checkout session has no payment_intent yet")
        return pi

    def create_refund(self, payment_intent, amount_minor, idempotency_key=None):
        if not payment_intent:
            raise AppError(502, "payment_provider_error", "No Stripe payment_intent available for refund")
        return self._request("POST", "/refunds", data={"payment_intent": payment_intent, "amount": str(int(amount_minor))}, idempotency_key=idempotency_key)


def _default_urls(settings):
    base = (settings.public_base_url or "http://localhost:8000").rstrip("/")
    return (
        settings.stripe_success_url or f"{base}/checkout/success",
        settings.stripe_cancel_url or f"{base}/checkout/cancel",
    )


def get_stripe_provider(settings=None) -> StripeProvider:
    s = settings or get_settings()
    success, cancel = _default_urls(s)
    return StripeProvider(s.stripe_secret_key, webhook_secret=s.stripe_webhook_secret, success_url=success, cancel_url=cancel)


def get_provider_for_method(method, settings=None):
    """Return the provider for a payment method.

    cod -> None (no provider call). sandbox -> SandboxProvider.
    card/stripe -> StripeProvider, or 503 payment_provider_not_configured.
    """
    m = (method or "").lower()
    if m == "cod":
        return None
    if m == "sandbox":
        return SandboxProvider()
    if m in ("card", "stripe"):
        provider = get_stripe_provider(settings)
        if not provider.configured:
            raise AppError(503, "payment_provider_not_configured", "Card payments are not configured (set STRIPE_SECRET_KEY to enable Stripe Checkout)")
        return provider
    raise AppError(400, "invalid_payment_method", f"Unknown payment method {method!r}")


def verify_stripe_signature(payload: bytes, signature_header: str, secret: str, tolerance_seconds: int = WEBHOOK_TOLERANCE_SECONDS, now_ts: int = None) -> bool:
    """Verify a Stripe-Signature header: HMAC-SHA256 over '{timestamp}.{payload}'."""
    if not secret or not signature_header:
        return False
    try:
        parts = {}
        v1_values = []
        for kv in signature_header.split(","):
            if "=" not in kv:
                continue
            k, v = kv.split("=", 1)
            k = k.strip(); v = v.strip()
            if k == "v1":
                v1_values.append(v)
            else:
                parts[k] = v
        ts = int(parts.get("t", ""))
        signatures = v1_values
    except Exception:
        return False
    if not signatures:
        return False
    now_ts = int(time.time()) if now_ts is None else int(now_ts)
    if abs(now_ts - ts) > tolerance_seconds:
        return False
    signed = f"{ts}.".encode() + payload
    expected = hmac.new(secret.encode(), signed, hashlib.sha256).hexdigest()
    return any(hmac.compare_digest(expected, sig) for sig in signatures)
