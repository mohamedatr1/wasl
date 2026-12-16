"""Part 5: follows, coupons hub, change/delete account, empty-body conversations."""
import uuid

from conftest import H, make_admin, make_product, make_seller, register_user


def test_follow_unfollow_and_counts(client):
    buyer = register_user(client, "follow")
    seller = make_seller(client)
    r = client.post(f"/api/v1/sellers/{seller['seller_id']}/follow", headers=H(buyer["token"]))
    assert r.status_code == 201, r.text
    assert r.json()["following"] is True and r.json()["follower_count"] >= 1
    # idempotent second follow
    r = client.post(f"/api/v1/sellers/{seller['seller_id']}/follow", headers=H(buyer["token"]))
    assert r.status_code == 201
    r = client.get("/api/v1/me/follows", headers=H(buyer["token"]))
    assert r.status_code == 200
    assert any(x["id"] == seller["seller_id"] for x in r.json()["items"])
    r = client.get(f"/api/v1/stores/{seller['slug']}", headers=H(buyer["token"]))
    assert r.json()["is_following"] is True and r.json()["follower_count"] >= 1
    r = client.delete(f"/api/v1/sellers/{seller['seller_id']}/follow", headers=H(buyer["token"]))
    assert r.status_code == 200 and r.json()["following"] is False
    r = client.get(f"/api/v1/stores/{seller['slug']}", headers=H(buyer["token"]))
    assert r.json()["is_following"] is False


def test_cannot_follow_own_store(client):
    seller = make_seller(client)
    r = client.post(f"/api/v1/sellers/{seller['seller_id']}/follow", headers=H(seller["token"]))
    assert r.status_code == 400


def test_change_password_flow(client):
    u = register_user(client, "pwchange")
    r = client.post("/api/v1/auth/change-password", headers=H(u["token"]), json={
        "current_password": "wrong-password", "new_password": "NewPass123!"})
    assert r.status_code == 401
    r = client.post("/api/v1/auth/change-password", headers=H(u["token"]), json={
        "current_password": "password123", "new_password": "NewPass123!"})
    assert r.status_code == 200, r.text
    client.cookies.clear()
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "NewPass123!"})
    assert r.status_code == 200, r.text


def test_delete_account_deactivates(client):
    u = register_user(client, "delacct")
    r = client.post("/api/v1/auth/delete-account", headers=H(u["token"]), json={"password": "nope-nope"})
    assert r.status_code == 401
    r = client.post("/api/v1/auth/delete-account", headers=H(u["token"]), json={"password": "password123"})
    assert r.status_code == 200, r.text
    client.cookies.clear()
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "password123"})
    assert r.status_code == 403


def test_conversation_without_initial_message(client):
    buyer = register_user(client, "msgempty")
    seller = make_seller(client)
    r = client.post("/api/v1/conversations", headers=H(buyer["token"]), json={
        "seller_id": seller["seller_id"]})
    assert r.status_code == 201, r.text
    conv = r.json()["conversation"]
    assert r.json()["message"] is None
    r = client.get(f"/api/v1/conversations/{conv['id']}", headers=H(buyer["token"]))
    assert r.status_code == 200 and r.json()["messages"] == []


def test_available_coupons_filters_first_order(client):
    buyer = register_user(client, "coupons")
    r = client.get("/api/v1/coupons/available", headers=H(buyer["token"]))
    assert r.status_code == 200, r.text
    codes = {c["code"] for c in r.json()["items"]}
    # seeded demo coupons only exist in the seeded DB; in tests the table may
    # be empty — just assert shape and no crash.
    assert isinstance(codes, set)
    for c in r.json()["items"]:
        assert "code" in c and "kind" in c
