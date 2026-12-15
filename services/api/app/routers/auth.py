import secrets
from datetime import timedelta
from fastapi import APIRouter, Depends, Request
from sqlalchemy import select
from sqlalchemy.orm import Session
from app.config import get_settings
from app.database import get_db
from app.deps import get_current_user, client_ip
from app.errors import AppError
from app.helpers import user_out, audit, as_utc
from app.models import User, RefreshSession, PasswordResetToken
from app.schemas import RegisterIn, LoginIn, RefreshIn, LogoutIn, PasswordResetRequestIn, PasswordResetConfirmIn
from app.security import hash_password, verify_password, create_access_token, new_refresh_token, hash_token, needs_rehash
from app.services import now_utc

router = APIRouter(prefix="/api/v1/auth", tags=["auth"])
settings = get_settings()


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
def register(body: RegisterIn, request: Request, db: Session = Depends(get_db)):
    email = body.email.strip().lower()
    if "@" not in email:
        raise AppError(422, "validation_error", "Invalid email")
    existing = db.scalar(select(User).where(User.email == email))
    if existing:
        raise AppError(409, "email_taken", "Email already registered")
    user = User(email=email, phone=body.phone, password_hash=hash_password(body.password), full_name=body.full_name or "", role="customer")
    db.add(user)
    db.flush()
    audit(db, user.id, "auth.register", "user", user.id, {}, client_ip(request))
    tokens = issue_tokens(db, user, request)
    db.commit()
    return tokens


@router.post("/login")
def login(body: LoginIn, request: Request, db: Session = Depends(get_db)):
    email = body.email.strip().lower()
    user = db.scalar(select(User).where(User.email == email))
    if not user or not verify_password(body.password, user.password_hash):
        raise AppError(401, "invalid_credentials", "Invalid email or password")
    if not user.is_active:
        raise AppError(403, "account_inactive", "Account is inactive")
    if needs_rehash(user.password_hash):
        user.password_hash = hash_password(body.password)
    tokens = issue_tokens(db, user, request)
    audit(db, user.id, "auth.login", "user", user.id, {}, client_ip(request))
    db.commit()
    return tokens


@router.post("/refresh")
def refresh(body: RefreshIn, request: Request, db: Session = Depends(get_db)):
    sess = db.scalar(select(RefreshSession).where(RefreshSession.token_hash == hash_token(body.refresh_token)))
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
    return tokens


@router.post("/logout")
def logout(body: LogoutIn, request: Request, db: Session = Depends(get_db)):
    token = body.refresh_token if body else None
    if token:
        sess = db.scalar(select(RefreshSession).where(RefreshSession.token_hash == hash_token(token)))
        if sess:
            sess.revoked_at = now_utc()
            audit(db, sess.user_id, "auth.logout", "user", sess.user_id, {}, client_ip(request))
    db.commit()
    return {"ok": True}


@router.get("/me")
def me(user: User = Depends(get_current_user)):
    return user_out(user)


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
        if settings.app_env != "production":
            result["reset_token"] = raw
            result["sandbox"] = True
    db.commit()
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
