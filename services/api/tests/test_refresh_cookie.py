from conftest import register_user


def _set_cookie_header(resp):
    # httpx may combine multiple set-cookie headers; look at raw headers list
    values = [v for k, v in resp.headers.items() if k.lower() == "set-cookie"]
    joined = "\n".join(values)
    for name in ("vorio_refresh",):
        for line in joined.split("\n"):
            if line.startswith(f"{name}="):
                return line
    # fallback: single combined header
    if "vorio_refresh=" in joined:
        return joined
    return ""


def test_login_sets_httponly_refresh_cookie_and_body_still_returned(client):
    u = register_user(client, "cookie")
    client.cookies.clear()  # simulate mobile client (no Origin, no cookie) -> body token kept
    r = client.post("/api/v1/auth/login", json={"email": u["email"], "password": "password123"})
    assert r.status_code == 200 and r.json()["refresh_token"]  # body flow intact for mobile
    cookie = _set_cookie_header(r)
    assert cookie.startswith("vorio_refresh="), cookie
    assert "HttpOnly" in cookie
    assert "Path=/api/v1/auth" in cookie
    assert "SameSite=lax" in cookie.lower() or "samesite=lax" in cookie.lower()
    assert "Secure" not in cookie  # dev/non-https: Secure only in production/https origins


def test_cookie_only_refresh_and_logout_clears(client):
    u = register_user(client, "cookie2")
    # register set the cookie in this client's jar; refresh with empty body uses it
    r = client.post("/api/v1/auth/refresh", json={})
    assert r.status_code == 200, r.text
    assert r.json()["access_token"] and "refresh_token" not in r.json()  # cookie-only: body omitted, new cookie set
    cookie = _set_cookie_header(r)
    assert cookie.startswith("vorio_refresh=")
    # logout clears cookie and revokes the session
    r = client.post("/api/v1/auth/logout", json={})
    assert r.status_code == 200
    cookie = _set_cookie_header(r)
    assert "vorio_refresh=" in cookie and ("Max-Age=0" in cookie or "Expires=" in cookie), cookie
    # cookie-only refresh now fails (jar cleared / session revoked)
    r = client.post("/api/v1/auth/refresh", json={})
    assert r.status_code == 401


def test_refresh_without_token_anywhere_401(client):
    r = client.post("/api/v1/auth/refresh", json={})
    assert r.status_code == 401 and r.json()["error"]["code"] == "invalid_refresh_token"
