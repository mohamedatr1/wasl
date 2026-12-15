from conftest import H, register_user, uniq
from app.database import SessionLocal
from app.models import PasswordResetToken
from app.security import hash_token
from app.services import now_utc
from datetime import timedelta
import secrets


def test_register_login_me(client):
    u = register_user(client, "auth")
    assert u["user"]["role"] == "customer"
    r = client.get("/api/v1/auth/me", headers=H(u["token"]))
    assert r.status_code == 200 and r.json()["email"] == u["email"]
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "password123"})
    assert r.status_code == 200 and r.json()["access_token"]


def test_login_wrong_password_and_duplicate(client):
    u = register_user(client, "dup")
    r = client.post("/api/v1/auth/register", json={"email": u["email"], "password": "password123"})
    assert r.status_code == 409 and r.json()["error"]["code"] == "email_taken"
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "wrong-password"})
    assert r.status_code == 401


def test_refresh_rotation_and_reuse_revokes_family(client):
    u = register_user(client, "rot")
    r = client.post("/api/v1/auth/refresh", json={"refresh_token": u["refresh_token"]})
    assert r.status_code == 200, r.text
    new_refresh = r.json()["refresh_token"]
    assert new_refresh != u["refresh_token"]
    # reused old token -> rejected and family revoked
    r2 = client.post("/api/v1/auth/refresh", json={"refresh_token": u["refresh_token"]})
    assert r2.status_code == 401
    r3 = client.post("/api/v1/auth/refresh", json={"refresh_token": new_refresh})
    assert r3.status_code == 401


def test_logout_revokes_refresh(client):
    u = register_user(client, "out")
    r = client.post("/api/v1/auth/logout", json={"refresh_token": u["refresh_token"]})
    assert r.status_code == 200
    r = client.post("/api/v1/auth/refresh", json={"refresh_token": u["refresh_token"]})
    assert r.status_code == 401


def test_password_reset_flow(client):
    u = register_user(client, "reset")
    r = client.post("/api/v1/auth/password-reset/request", json={"email": u["email"]})
    assert r.status_code == 200  # no enumeration
    raw = secrets.token_urlsafe(32)
    db = SessionLocal()
    try:
        db.add(PasswordResetToken(user_id=u["id"], token_hash=hash_token(raw), expires_at=now_utc() + timedelta(hours=1)))
        db.commit()
    finally:
        db.close()
    r = client.post("/api/v1/auth/password-reset/confirm", json={"token": raw, "new_password": "newpassword456"})
    assert r.status_code == 200, r.text
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "newpassword456"})
    assert r.status_code == 200


def test_unauthorized_and_health(client):
    assert client.get("/health").json()["status"] == "ok"
    assert client.get("/ready").status_code == 200
    r = client.get("/api/v1/auth/me")
    assert r.status_code == 401 and "error" in r.json()
    r = client.get("/api/v1/auth/me", headers=H("garbage"))
    assert r.status_code == 401
