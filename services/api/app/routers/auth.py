import secrets
from datetime import timedelta
from fastapi import APIRouter, Depends, Request, Response
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from app.config import get_settings
from app.database import get_db
from app.deps import get_current_user, client_ip
from app.errors import AppError
from app.helpers import user_out, audit, as_utc, abs_url
from app.models import User, RefreshSession, PasswordResetToken
from app.schemas import RegisterIn, LoginIn, RefreshIn, LogoutIn, PasswordResetRequestIn, PasswordResetConfirmIn, MePatchIn, ChangePasswordIn, DeleteAccountIn
from app.security import hash_password, verify_password, create_access_token, new_refresh_token, hash_token, needs_rehash
from app.emailer import send_password_reset_email
from app.services import now_utc

router = APIRouter(prefix="/api/v1/auth", tags=["auth"])
settings = get_settings()

REFRESH_COOKIE = "wasl_refresh"

# Precomputed Argon2id hash of a nonsense password: verified on the
# user-not-found login path so response timing does not reveal whether
# an email is registered.
_DUMMY_HASH = hash_password("wasl-timing-equalization-dummy-not-a-real-password")


def _cookie_secure() -> bool:
    return settings.app_env == "production" or (settings.public_base_url or "").lower().startswith("https://")


def _browser_session(request: Request, body_token_present: bool = False) -> bool:
    """Browser flows (Origin header, or cookie present without a body refresh token)
    get cookie-only refresh tokens. Mobile clients (no Origin, token in body) keep both."""
    if "origin" in request.headers:
        return True
    return (REFRESH_COOKIE in request.cookies) and not body_token_present


def _token_response(request: Request, response: Response, tokens: dict, body_token_present: bool = False) -> dict:
    set_refresh_cookie(response, tokens["refresh_token"])
    response.headers["Cache-Control"] = "no-store"
    if _browser_session(request, body_token_present=body_token_present):
        # Cookie is the credential for browsers; never also put the refresh token in JSON.
        return {k: v for k, v in tokens.items() if k != "refresh_token"}
    return tokens


def set_refresh_cookie(response: Response, raw_refresh: str):
    response.set_cookie(
        REFRESH_COOKIE, raw_refresh, max_age=settings.refresh_ttl_seconds,
        path="/api/v1/auth", httponly=True, samesite="lax", secure=_cookie_secure(),
    )


def clear_refresh_cookie(response: Response):
    response.delete_cookie(REFRESH_COOKIE, path="/api/v1/auth", httponly=True, samesite="lax", secure=_cookie_secure())


def issue_tokens(db, user, request=None, old=None):
    raw = new_refresh_token()
    sess = RefreshSession(
        user_id=user.id, token_hash=hash_token(raw),
        expires_at=now_utc() + timedelta(seconds=settings.refresh_ttl_seconds),
        user_agent=(request.headers.get("user-agent")[:512] if request else None),
        ip_address=client_ip(request) if request else None,
    )
    db.add(sess)
    db.flush()
    if old is not None:
        old.replaced_by_id = sess.id
    return {"access_token": create_access_token(user), "refresh_token": raw, "token_type": "bearer", "expires_in": settings.access_ttl_seconds, "user": user_out(user)}


@router.post("/register", status_code=201)
def register(body: RegisterIn, request: Request, response: Response, db: Session = Depends(get_db)):
    email = body.email.strip().lower()
    if "@" not in email:
        raise AppError(422, "validation_error", "Invalid email")
    existing = db.scalar(select(User).where(User.email == email))
    if existing:
        raise AppError(409, "email_taken", "Email already registered")
    if body.phone and db.scalar(select(User).where(User.phone == body.phone)):
        raise AppError(409, "phone_taken", "Phone number already registered")
    user = User(email=email, phone=body.phone, password_hash=hash_password(body.password), full_name=body.full_name or "", role="customer")
    db.add(user)
    try:
        db.flush()
    except IntegrityError:
        db.rollback()
        raise AppError(409, "email_taken", "Email or phone already registered")
    audit(db, user.id, "auth.register", "user", user.id, {}, client_ip(request))
    tokens = issue_tokens(db, user, request)
    db.commit()
    return _token_response(request, response, tokens)


@router.post("/login")
def login(body: LoginIn, request: Request, response: Response, db: Session = Depends(get_db)):
    email = body.email.strip().lower()
    user = db.scalar(select(User).where(User.email == email))
    if not user:
        verify_password(body.password, _DUMMY_HASH)
        raise AppError(401, "invalid_credentials", "Invalid email or password")
    if not verify_password(body.password, user.password_hash):
        raise AppError(401, "invalid_credentials", "Invalid email or password")
    if not user.is_active:
        raise AppError(403, "account_inactive", "Account is inactive")
    if needs_rehash(user.password_hash):
        user.password_hash = hash_password(body.password)
    tokens = issue_tokens(db, user, request)
    audit(db, user.id, "auth.login", "user", user.id, {}, client_ip(request))
    db.commit()
    return _token_response(request, response, tokens)


@router.post("/refresh")
def refresh(body: RefreshIn, request: Request, response: Response, db: Session = Depends(get_db)):
    # Body token wins (mobile); cookie-only refresh also accepted (web).
    raw_token = (body.refresh_token if body else None) or request.cookies.get(REFRESH_COOKIE)
    if not raw_token:
        raise AppError(401, "invalid_refresh_token", "Refresh token is invalid")
    sess = db.scalar(select(RefreshSession).where(RefreshSession.token_hash == hash_token(raw_token)))
    if not sess:
        raise AppError(401, "invalid_refresh_token", "Refresh token is invalid")
    if sess.revoked_at is not None:
        # Reuse of rotated token: revoke whole family
        family = db.scalars(select(RefreshSession).where(RefreshSession.user_id == sess.user_id, RefreshSession.revoked_at.is_(None))).all()
        for s in family:
            s.revoked_at = now_utc()
        audit(db, sess.user_id, "auth.refresh_reuse_detected", "user", sess.user_id, {}, client_ip(request))
        db.commit()
        raise AppError(401, "refresh_token_reused", "Refresh token has been revoked")
    if as_utc(sess.expires_at) < now_utc():
        raise AppError(401, "refresh_token_expired", "Refresh token expired")
    user = db.get(User, sess.user_id)
    if not user or not user.is_active:
        raise AppError(401, "unauthorized", "User not found or inactive")
    sess.revoked_at = now_utc()
    tokens = issue_tokens(db, user, request, old=sess)
    db.commit()
    return _token_response(request, response, tokens, body_token_present=bool(body.refresh_token if body else None))


@router.post("/logout")
def logout(body: LogoutIn, request: Request, response: Response, db: Session = Depends(get_db)):
    token = (body.refresh_token if body else None) or request.cookies.get(REFRESH_COOKIE)
    if token:
        sess = db.scalar(select(RefreshSession).where(RefreshSession.token_hash == hash_token(token)))
        if sess:
            sess.revoked_at = now_utc()
            audit(db, sess.user_id, "auth.logout", "user", sess.user_id, {}, client_ip(request))
    db.commit()
    response.headers["Cache-Control"] = "no-store"
    clear_refresh_cookie(response)
    return {"ok": True}


@router.get("/me")
def me(request: Request, user: User = Depends(get_current_user)):
    out = user_out(user)
    if getattr(user, "avatar_url", None):
        out["avatar_url"] = abs_url(user.avatar_url, str(request.base_url))
    return out


@router.patch("/me")
def patch_me(body: MePatchIn, request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    data = body.model_dump(exclude_unset=True)
    if "locale" in data and data["locale"] not in ("en", "fr", "ar"):
        raise AppError(422, "validation_error", "locale must be one of en, fr, ar")
    if data.get("phone"):
        clash = db.scalar(select(User).where(User.phone == data["phone"], User.id != user.id))
        if clash:
            raise AppError(409, "phone_taken", "Phone number already registered")
    for k, v in data.items():
        setattr(user, k, v if v else None)
    audit(db, user.id, "auth.profile_updated", "user", user.id, {"fields": sorted(data.keys())}, client_ip(request))
    db.commit()
    db.refresh(user)
    out = user_out(user)
    if getattr(user, "avatar_url", None):
        out["avatar_url"] = abs_url(user.avatar_url, str(request.base_url))
    return out


@router.post("/password-reset/request")
def password_reset_request(body: PasswordResetRequestIn, request: Request, db: Session = Depends(get_db)):
    email = body.email.strip().lower()
    user = db.scalar(select(User).where(User.email == email))
    result = {"message": "If the account exists, a reset link has been sent"}
    if user:
        for old in db.scalars(select(PasswordResetToken).where(PasswordResetToken.user_id == user.id, PasswordResetToken.used_at.is_(None))).all():
            old.used_at = now_utc()
        raw = secrets.token_urlsafe(32)
        db.add(PasswordResetToken(user_id=user.id, token_hash=hash_token(raw), expires_at=now_utc() + timedelta(seconds=settings.password_reset_ttl_seconds)))
        audit(db, user.id, "auth.password_reset_requested", "user", user.id, {}, client_ip(request))
        # Reset-token delivery via email/SMS is out-of-band (future); the raw token is
        # NEVER returned by default — only when DEV_EXPOSE_RESET_TOKEN explicitly enables it.
        if settings.dev_expose_reset_token:
            import logging as _logging
            _logging.getLogger("wasl").warning("DEV_EXPOSE_RESET_TOKEN enabled: reset token returned in response (local dev only)", extra={"context": {"user_id": user.id}})
            result["reset_token"] = raw
            result["sandbox"] = True
    db.commit()
    if user:
        # Deliver out-of-band (email). Failures are logged inside the provider
        # and never change the non-enumerating response.
        send_password_reset_email(user.email, raw)
    return result


@router.post("/password-reset/confirm")
def password_reset_confirm(body: PasswordResetConfirmIn, request: Request, db: Session = Depends(get_db)):
    rec = db.scalar(select(PasswordResetToken).where(PasswordResetToken.token_hash == hash_token(body.token)))
    if not rec or rec.used_at is not None:
        raise AppError(400, "invalid_reset_token", "Reset token is invalid or already used")
    if as_utc(rec.expires_at) < now_utc():
        raise AppError(400, "expired_reset_token", "Reset token expired")
    user = db.get(User, rec.user_id)
    if not user:
        raise AppError(400, "invalid_reset_token", "Reset token is invalid")
    user.password_hash = hash_password(body.new_password)
    rec.used_at = now_utc()
    for sess in db.scalars(select(RefreshSession).where(RefreshSession.user_id == user.id, RefreshSession.revoked_at.is_(None))).all():
        sess.revoked_at = now_utc()
    audit(db, user.id, "auth.password_reset", "user", user.id, {}, client_ip(request))
    db.commit()
    return {"ok": True}


@router.post("/change-password")
def change_password(body: ChangePasswordIn, request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    if not verify_password(body.current_password, user.password_hash):
        raise AppError(401, "invalid_credentials", "Current password is incorrect")
    user.password_hash = hash_password(body.new_password)
    for sess in db.scalars(select(RefreshSession).where(RefreshSession.user_id == user.id, RefreshSession.revoked_at.is_(None))).all():
        sess.revoked_at = now_utc()
    audit(db, user.id, "auth.password_changed", "user", user.id, {}, client_ip(request))
    db.commit()
    return {"ok": True}


@router.post("/delete-account")
def delete_account(body: DeleteAccountIn, request: Request, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    if not verify_password(body.password, user.password_hash):
        raise AppError(401, "invalid_credentials", "Password is incorrect")
    user.is_active = False
    for sess in db.scalars(select(RefreshSession).where(RefreshSession.user_id == user.id, RefreshSession.revoked_at.is_(None))).all():
        sess.revoked_at = now_utc()
    audit(db, user.id, "auth.account_deleted", "user", user.id, {}, client_ip(request))
    db.commit()
    return {"ok": True}
