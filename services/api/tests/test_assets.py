from pathlib import Path

import pytest

from app.config import get_demo_assets_dir
from conftest import make_seller, make_product


def _first_jpg(subdir: str):
    d = get_demo_assets_dir() / "demo-images" / subdir
    if not d.is_dir():
        return None
    files = sorted(d.glob("*.jpg"))
    return files[0] if files else None


def test_assets_mount_serves_demo_images(client):
    detail = _first_jpg("detail")
    if detail is None:
        pytest.skip(f"no demo images under {get_demo_assets_dir() / 'demo-images' / 'detail'}")
    r = client.get(f"/assets/demo-images/detail/{detail.name}")
    assert r.status_code == 200, r.text[:200]
    assert r.headers.get("content-type", "").startswith("image/")
    assert len(r.content) > 0

    thumb = (_first_jpg("thumbs") or detail)
    r = client.get(f"/assets/demo-images/thumbs/{thumb.name}")
    assert r.status_code == 200
    assert r.headers.get("content-type", "").startswith("image/")


def test_assets_webp_content_type(client):
    d = get_demo_assets_dir() / "demo-images" / "detail"
    webps = sorted(d.glob("*.webp")) if d.is_dir() else []
    if not webps:
        pytest.skip("no .webp demo images in resolved assets dir")
    r = client.get(f"/assets/demo-images/detail/{webps[0].name}")
    assert r.status_code == 200
    assert r.headers.get("content-type", "").startswith("image/webp"), r.headers.get("content-type")


def test_assets_unknown_path_404(client):
    r = client.get("/assets/demo-images/detail/__definitely_missing__.jpg")
    assert r.status_code == 404


def test_product_media_relative_url_absolutized(client):
    seller = make_seller(client)
    p = make_product(client, seller)  # media url is absolute example.test -> unchanged
    assert p["media"][0]["url"].startswith("https://example.test")

    # Product whose media is a stored relative seed-style path
    rel = make_product(client, seller, title_en="Relative Media Product")
    # overwrite media via direct DB-free path: create another with relative media through API is
    # covered by helper default; instead assert absolutization logic on fetched payloads:
    r = client.get(f"/api/v1/products/{rel['id']}")
    assert r.status_code == 200
    # absolute URLs pass through untouched
    assert r.json()["media"][0]["url"].startswith("http")

    # Direct helper behaviour
    from app.helpers import abs_url
    assert abs_url("/assets/demo-images/detail/x.jpg", "http://testserver/") == "http://testserver/assets/demo-images/detail/x.jpg"
    assert abs_url("https://cdn.example/x.jpg", "http://testserver/") == "https://cdn.example/x.jpg"
    assert abs_url("/assets/demo-images/detail/x.jpg", None) in ("/assets/demo-images/detail/x.jpg",) or abs_url("/assets/demo-images/detail/x.jpg", None).endswith("/assets/demo-images/detail/x.jpg")


def test_product_with_relative_media_returns_absolute_url(client):
    seller = make_seller(client)
    from conftest import H
    import uuid
    sku = f"SKU-{uuid.uuid4().hex[:10].upper()}"
    payload = {
        "title": {"en": "Seed Style Product"},
        "description": {"en": "seed style"},
        "slug": f"seed-style-{uuid.uuid4().hex[:8]}",
        "sku": sku,
        "status": "published",
        "variants": [{"sku": sku + "-V1", "price_minor": 10000, "stock_quantity": 3, "is_default": True}],
        "media": [{"url": "/assets/demo-images/detail/seed-style-product.jpg", "sort_order": 0}],
    }
    r = client.post("/api/v1/seller/products", headers=H(seller["token"]), json=payload)
    # seller create response keeps stored value (no request base threading there is acceptable),
    # but catalog reads must absolutize:
    assert r.status_code == 201, r.text
    pid = r.json()["id"]
    r = client.get(f"/api/v1/products/{pid}")
    assert r.status_code == 200
    url = r.json()["media"][0]["url"]
    assert url.startswith("http://testserver/assets/demo-images/detail/seed-style-product.jpg") or url.startswith("http://testserver") and url.endswith("/assets/demo-images/detail/seed-style-product.jpg"), url
    r = client.get("/api/v1/home")
    assert r.status_code == 200
