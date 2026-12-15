import os
import subprocess
import sys
import uuid

# Force test DB before app imports
os.environ["DATABASE_URL"] = "postgresql+psycopg://vorio@127.0.0.1:5433/vorio_test"
os.environ["PIP_CACHE_DIR"] = r"F:\market-app\.cache\pip"
os.environ["RATE_LIMIT_ENABLED"] = "false"  # suite speed; limiter tested on a dedicated mini-app
os.environ["JWT_SECRET"] = "vorio-test-only-secret-not-for-production-use-0123456789"
os.environ["DEV_EXPOSE_RESET_TOKEN"] = "true"  # reset-token-in-response tests; production default is false
os.environ.pop("STRIPE_SECRET_KEY", None)
os.environ.pop("STRIPE_WEBHOOK_SECRET", None)
os.environ.pop("FCM_ACCESS_TOKEN", None)

import pytest
from fastapi.testclient import TestClient

from app.database import SessionLocal, engine
from app.main import app
from app.models import Base, User, SellerProfile, DeliveryZone


def uniq(prefix="x"):
    return f"{prefix}-{uuid.uuid4().hex[:10]}"


def H(token):
    return {"Authorization": f"Bearer {token}"}


def register_user(client, prefix="user"):
    # Fresh client jar: a prior vorio_refresh cookie would make this look like a browser
    # session (cookie-only refresh, no body token). Helpers always use the body/mobile flow.
    try:
        client.cookies.clear()
    except Exception:
        pass
    email = f"{uniq(prefix)}@vorio.test"
    r = client.post("/api/v1/auth/register", json={"email": email, "password": "password123", "full_name": "Test User"})
    assert r.status_code == 201, r.text
    data = r.json()
    return {"email": email, "user": data["user"], "token": data["access_token"], "refresh_token": data["refresh_token"], "id": data["user"]["id"]}


def make_admin(client):
    u = register_user(client, "admin")
    db = SessionLocal()
    try:
        user = db.get(User, u["id"]); user.role = "super_admin"; db.commit()
    finally:
        db.close()
    # token still valid: role is checked against DB
    return {**u, "role": "super_admin"}


def make_seller(client, approved=True, store_name=None):
    u = register_user(client, "seller")
    store = store_name or f"Store {uniq('s')}"
    slug = f"store-{uuid.uuid4().hex[:8]}"
    db = SessionLocal()
    try:
        user = db.get(User, u["id"]); user.role = "seller"
        sp = SellerProfile(user_id=user.id, store_name=store, slug=slug, status="approved" if approved else "pending")
        db.add(sp); db.commit(); db.refresh(sp)
        sid = sp.id
    finally:
        db.close()
    return {**u, "seller_id": sid, "slug": slug, "store_name": store}


def make_category(client, admin_token, slug=None):
    slug = slug or uniq("cat")
    r = client.post("/api/v1/admin/categories", headers=H(admin_token), json={"slug": slug, "names": {"en": f"Cat {slug}", "fr": f"Cat {slug}", "ar": slug}, "sort_order": 1})
    assert r.status_code == 201, r.text
    return r.json()


def make_product(client, seller, price_minor=100000, stock=10, category_id=None, brand_name=None, status="published", slug=None, sku=None, title_en=None):
    sku = sku or f"SKU-{uuid.uuid4().hex[:10].upper()}"
    title_en = title_en or f"Product {uniq('p')}"
    payload = {
        "title": {"en": title_en, "fr": title_en, "ar": title_en},
        "description": {"en": "A fine product", "fr": "Un beau produit", "ar": "منتج جيد"},
        "slug": slug or f"product-{uuid.uuid4().hex[:8]}",
        "sku": sku, "status": status, "condition": "new",
        "variants": [{"sku": sku + "-V1", "name": "Default", "attributes": {"color": "black"}, "price_minor": price_minor, "compare_at_minor": price_minor + 20000, "stock_quantity": stock, "is_default": True}],
        "media": [{"url": "https://example.test/p.jpg", "sort_order": 0}],
    }
    if category_id:
        payload["category_id"] = category_id
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json=payload)
    assert r.status_code == 201, r.text
    p = r.json()
    return {**p, "_variant_id": p["variants"][0]["id"], "_sku": sku}


def make_address(client, token, wilaya="Alger", wilaya_code="16"):
    r = client.post("/api/v1/users/me/addresses", headers=H(token), json={"full_name": "Buyer One", "phone": "+213550000000", "wilaya": wilaya, "wilaya_code": wilaya_code, "commune": "Alger Centre", "address_line": "1 Rue Test", "is_default": True})
    assert r.status_code == 201, r.text
    return r.json()


def seed_zones():
    db = SessionLocal()
    try:
        db.add(DeliveryZone(wilaya_code="16", wilaya_name="Alger", fee_minor=40000, express_fee_minor=80000, estimated_days="1-2 days", is_active=True))
        db.add(DeliveryZone(wilaya_code="31", wilaya_name="Oran", fee_minor=55000, express_fee_minor=90000, estimated_days="2-4 days", is_active=True))
        db.commit()
    finally:
        db.close()


@pytest.fixture(scope="session", autouse=True)
def migrate_once():
    # Alembic from scratch / upgradeable on vorio_test
    env = dict(os.environ)
    env["DATABASE_URL"] = os.environ["DATABASE_URL"]
    result = subprocess.run([sys.executable, "-m", "alembic", "upgrade", "head"], cwd=os.path.dirname(os.path.dirname(os.path.abspath(__file__))), env=env, capture_output=True, text=True, timeout=300)
    if result.returncode != 0:
        raise RuntimeError(f"alembic upgrade head failed on vorio_test:\n{result.stdout}\n{result.stderr}")
    yield


@pytest.fixture(autouse=True)
def clean_db():
    # truncate all tables between tests
    from sqlalchemy import text
    db = SessionLocal()
    try:
        tables = [t.name for t in Base.metadata.sorted_tables]
        if tables:
            quoted = ", ".join(f'"{t}"' for t in tables)
            db.execute(text(f"TRUNCATE {quoted} RESTART IDENTITY CASCADE"))
            db.commit()
    finally:
        db.close()
    seed_zones()
    try:
        from app.home_cache import invalidate_home_cache
        invalidate_home_cache()
    except Exception:
        pass
    yield


@pytest.fixture()
def client():
    with TestClient(app) as c:
        yield c
