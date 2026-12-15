from conftest import H, make_admin, make_seller, make_product, make_category


def setup_catalog(client):
    admin = make_admin(client)
    cat = make_category(client, admin["token"])
    seller = make_seller(client)
    cheap = make_product(client, seller, price_minor=50000, stock=5, category_id=cat["id"], title_en="Red Shoes Alpha")
    pricey = make_product(client, seller, price_minor=250000, stock=5, category_id=cat["id"], title_en="Blue Jacket Beta")
    out = make_product(client, seller, price_minor=75000, stock=0, category_id=cat["id"], title_en="Green Hat Gamma")
    return admin, cat, seller, cheap, pricey, out


def test_product_filters_search_price_instock_sort(client):
    _, cat, _, cheap, pricey, out = setup_catalog(client)
    r = client.get("/api/v1/products", params={"limit": 100}); assert r.status_code == 200
    assert r.json()["total"] == 3
    r = client.get("/api/v1/products", params={"search": "Shoes"}); assert r.json()["total"] == 1 and r.json()["items"][0]["id"] == cheap["id"]
    r = client.get("/api/v1/products", params={"category_id": cat["id"]}); assert r.json()["total"] == 3
    r = client.get("/api/v1/products", params={"min_price_minor": 100000, "max_price_minor": 300000}); assert r.json()["total"] == 1 and r.json()["items"][0]["id"] == pricey["id"]
    r = client.get("/api/v1/products", params={"in_stock": True}); assert r.json()["total"] == 2
    r = client.get("/api/v1/products", params={"sort": "price_asc"}); assert [i["id"] for i in r.json()["items"]] == [cheap["id"], out["id"], pricey["id"]]
    r = client.get("/api/v1/products", params={"sort": "price_desc"}); assert r.json()["items"][0]["id"] == pricey["id"]
    r = client.get("/api/v1/products", params={"page": 1, "limit": 2}); assert len(r.json()["items"]) == 2 and r.json()["total"] == 3


def test_product_detail_by_slug_and_id_and_404(client):
    _, _, _, cheap, _, _ = setup_catalog(client)
    r = client.get(f"/api/v1/products/{cheap['slug']}"); assert r.status_code == 200 and r.json()["id"] == cheap["id"]
    r = client.get(f"/api/v1/products/{cheap['id']}"); assert r.status_code == 200
    r = client.get("/api/v1/products/no-such-slug"); assert r.status_code == 404 and r.json()["error"]["code"] == "product_not_found"


def test_categories_tree_brands_stores_home_search(client):
    admin, cat, seller, cheap, _, _ = setup_catalog(client)
    r = client.get("/api/v1/categories"); assert r.status_code == 200 and r.json()[0]["slug"] == cat["slug"]
    r = client.get("/api/v1/brands"); assert r.status_code == 200
    r = client.get("/api/v1/stores"); assert r.json()["total"] >= 1
    r = client.get(f"/api/v1/stores/{seller['slug']}"); assert r.status_code == 200 and r.json()["products"]["total"] == 3
    r = client.get("/api/v1/home"); assert r.status_code == 200 and "featured" in r.json() and "trending" in r.json() and "limited_offers" in r.json()
    r = client.get("/api/v1/search/suggestions", params={"q": "Shoes"}); assert any(i.get("id") == cheap["id"] for i in r.json()["items"])
    r = client.get("/api/v1/search/popular"); assert r.status_code == 200
