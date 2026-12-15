import httpx

from app.database import SessionLocal
from app.helpers import notify
from app.push import PushService, send_to_user
from app.models import Notification
from sqlalchemy import select
from conftest import H, register_user


def test_device_register_list_delete_isolation(client):
    u1 = register_user(client, "dev1"); u2 = register_user(client, "dev2")
    r = client.post("/api/v1/users/me/devices", headers=H(u1["token"]), json={"token": "fcm-token-aaa", "platform": "ios"})
    assert r.status_code == 201, r.text
    dev_id = r.json()["id"]
    # same token again -> upsert, same row, platform updated
    r = client.post("/api/v1/users/me/devices", headers=H(u1["token"]), json={"token": "fcm-token-aaa", "platform": "android"})
    assert r.status_code == 201 and r.json()["id"] == dev_id and r.json()["platform"] == "android"
    r = client.get("/api/v1/users/me/devices", headers=H(u1["token"]))
    assert r.json()["total"] == 1 and r.json()["items"][0]["token"] == "fcm-token-aaa"
    # other user sees none and cannot delete u1's device
    assert client.get("/api/v1/users/me/devices", headers=H(u2["token"])).json()["total"] == 0
    assert client.request("DELETE", "/api/v1/users/me/devices", headers=H(u2["token"]), json={"token": "fcm-token-aaa"}).status_code == 200
    assert client.get("/api/v1/users/me/devices", headers=H(u1["token"])).json()["total"] == 1
    # owner deletes via body, then by-path form is also safe/idempotent
    assert client.request("DELETE", "/api/v1/users/me/devices", headers=H(u1["token"]), json={"token": "fcm-token-aaa"}).status_code == 200
    assert client.get("/api/v1/users/me/devices", headers=H(u1["token"])).json()["total"] == 0
    assert client.delete("/api/v1/users/me/devices/fcm-token-aaa", headers=H(u1["token"])).status_code == 200
    # auth required
    assert client.post("/api/v1/users/me/devices", json={"token": "x"}).status_code == 401


def test_push_noop_when_unconfigured_never_raises(client):
    u = register_user(client, "push")
    r = client.post("/api/v1/users/me/devices", headers=H(u["token"]), json={"token": "tok-1", "platform": "ios"})
    assert r.status_code == 201
    db = SessionLocal()
    try:
        result = send_to_user(db, u["id"], "Hello", body="World")
        assert result["configured"] is False and result["sent"] == 0 and result["devices"] == 1
        # notification dispatch hook also no-ops safely and persists the notification
        notify(db, u["id"], "Order update", "Your order shipped", ntype="order", payload={"order_id": 1})
        db.commit()
        rows = db.scalars(select(Notification).where(Notification.user_id == u["id"])).all()
        assert len(rows) == 1 and rows[0].title == "Order update"
    finally:
        db.close()


def test_push_send_with_mock_transport(client):
    u = register_user(client, "push2")
    client.post("/api/v1/users/me/devices", headers=H(u["token"]), json={"token": "fcm-real-ish-token", "platform": "android"})
    captured = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured["url"] = str(request.url)
        captured["auth"] = request.headers.get("authorization")
        captured["json"] = request.read()
        return httpx.Response(200, json={"name": "projects/proj/messages/abc"})

    import json as _json
    svc = PushService(access_token="ya29.test-token", project_id="proj", transport=httpx.MockTransport(handler))
    db = SessionLocal()
    try:
        out = svc.send_to_user(db, u["id"], "Hi", body="There", data={"k": "v"})
    finally:
        db.close()
    assert out["configured"] is True and out["sent"] == 1 and out["failed"] == 0
    assert captured["url"] == "https://fcm.googleapis.com/v1/projects/proj/messages:send"
    assert captured["auth"] == "Bearer ya29.test-token"
    payload = _json.loads(captured["json"].decode())
    assert payload["message"]["token"] == "fcm-real-ish-token"
    assert payload["message"]["notification"] == {"title": "Hi", "body": "There"}
