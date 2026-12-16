"""Authenticated image uploads backed by app.storage (LocalStorage now)."""
from fastapi import APIRouter, Depends, File, Form, Request, UploadFile
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.deps import client_ip, get_current_user
from app.errors import AppError
from app.helpers import abs_url, audit
from app.models import User
from app.storage import content_type_for_ext, get_storage, sniff_image

router = APIRouter(prefix="/api/v1", tags=["uploads"])

ALLOWED_KINDS = {"product", "avatar", "store", "category", "brand", "banner", "collection"}


@router.post("/uploads/image", status_code=201)
async def upload_image(
    request: Request,
    file: UploadFile = File(...),
    kind: str = Form(default="product"),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    settings = get_settings()
    if kind not in ALLOWED_KINDS:
        raise AppError(422, "validation_error", f"kind must be one of {sorted(ALLOWED_KINDS)}")
    max_bytes = int(settings.upload_max_bytes)
    data = await file.read(max_bytes + 1)
    if len(data) > max_bytes:
        raise AppError(413, "payload_too_large", f"Image exceeds {max_bytes} bytes")
    if not data:
        raise AppError(422, "validation_error", "Empty file")
    ext = sniff_image(data)
    if not ext:
        raise AppError(422, "unsupported_image", "Unsupported image format (use JPEG, PNG, WebP or GIF)")
    # Product/brand/banner/category imagery is a seller/admin concern; avatar & store are allowed for any account.
    if kind in ("product", "category", "brand", "banner", "collection") and user.role not in ("seller", "admin", "super_admin"):
        raise AppError(403, "forbidden", "Seller role required")
    url = get_storage().save_image(data, ext, kind)
    audit(db, user.id, "media.uploaded", "upload", url, {"kind": kind, "size": len(data)}, client_ip(request))
    db.commit()
    return {
        "url": abs_url(url, str(request.base_url)),
        "path": url,
        "size": len(data),
        "content_type": content_type_for_ext(ext),
    }
