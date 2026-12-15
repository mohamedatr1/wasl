import jwt as pyjwt
from fastapi import Depends, Header, Request
from sqlalchemy.orm import Session
from app.database import get_db
from app.errors import AppError
from app.models import User
from app.security import decode_access_token


def get_current_user(request: Request, authorization: str = Header(default=None), db: Session = Depends(get_db)):
    if not authorization or not authorization.lower().startswith("bearer "):
        raise AppError(401, "unauthorized", "Missing bearer token")
    token = authorization.split(" ", 1)[1].strip()
    try:
        payload = decode_access_token(token)
    except pyjwt.PyJWTError:
        raise AppError(401, "unauthorized", "Invalid or expired token")
    if payload.get("type") != "access":
        raise AppError(401, "unauthorized", "Invalid token type")
    try:
        uid = int(payload.get("sub"))
    except Exception:
        raise AppError(401, "unauthorized", "Invalid token subject")
    user = db.get(User, uid)
    if not user or not user.is_active:
        raise AppError(401, "unauthorized", "User not found or inactive")
    request.state.user = user
    return user


def get_optional_user(authorization: str = Header(default=None), db: Session = Depends(get_db)):
    if not authorization or not authorization.lower().startswith("bearer "):
        return None
    token = authorization.split(" ", 1)[1].strip()
    try:
        payload = decode_access_token(token)
        if payload.get("type") != "access":
            return None
        user = db.get(User, int(payload.get("sub")))
        return user if user and user.is_active else None
    except Exception:
        return None


def require_roles(*roles):
    def dep(user: User = Depends(get_current_user)):
        if user.role not in roles:
            raise AppError(403, "forbidden", "Insufficient permissions")
        return user
    return dep


def require_seller(user: User = Depends(get_current_user)):
    if user.role not in ("seller", "admin", "super_admin"):
        raise AppError(403, "forbidden", "Seller role required")
    profile = user.seller_profile
    if user.role == "seller" and not profile:
        raise AppError(403, "forbidden", "Seller profile required")
    return user


def client_ip(request: Request):
    return request.client.host if request.client else None
