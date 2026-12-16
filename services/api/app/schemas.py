from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field, field_validator

from app.helpers import parse_dt as _parse_dt

EMAIL254 = Field(max_length=254)
EMAIL254_OPT = Field(default=None, max_length=254)
URL1024 = Field(max_length=1024)
URL1024_OPT = Field(default=None, max_length=1024)
SKU64 = Field(max_length=64)
PHONE32 = Field(max_length=32)
TOKEN512 = Field(max_length=512)


def _dt_validator(*fields):
    def _validate(cls, v):
        if v is None or v == "":
            return None
        return _parse_dt(v)  # raises ValueError on invalid non-empty -> 422
    return field_validator(*fields, mode="before")(_validate)


class RegisterIn(BaseModel):
    email: str = EMAIL254
    password: str = Field(min_length=8, max_length=128)
    full_name: str = Field(default="", max_length=160)
    phone: Optional[str] = Field(default=None, max_length=32)


class LoginIn(BaseModel):
    email: str = EMAIL254
    password: str = Field(max_length=128)


class RefreshIn(BaseModel):
    refresh_token: Optional[str] = Field(default=None, max_length=512)


class DeviceIn(BaseModel):
    token: str = Field(max_length=512)
    platform: Optional[str] = Field(default=None, max_length=32)


class LogoutIn(BaseModel):
    refresh_token: Optional[str] = Field(default=None, max_length=512)


class PasswordResetRequestIn(BaseModel):
    email: str = EMAIL254


class PasswordResetConfirmIn(BaseModel):
    token: str = Field(max_length=512)
    new_password: str = Field(min_length=8, max_length=128)


class ChangePasswordIn(BaseModel):
    current_password: str = Field(max_length=128)
    new_password: str = Field(min_length=8, max_length=128)


class DeleteAccountIn(BaseModel):
    password: str = Field(max_length=128)


class AddressIn(BaseModel):
    label: Optional[str] = Field(default=None, max_length=80)
    full_name: str = Field(max_length=160)
    phone: str = Field(max_length=32)
    wilaya: str = Field(max_length=64)
    wilaya_code: Optional[str] = Field(default=None, max_length=16)
    commune: str = Field(max_length=120)
    address_line: str = Field(max_length=255)
    lat: Optional[float] = Field(default=None, ge=-90, le=90)
    lng: Optional[float] = Field(default=None, ge=-180, le=180)
    is_default: bool = False


class VariantIn(BaseModel):
    id: Optional[int] = None
    sku: str = SKU64
    name: Optional[str] = Field(default=None, max_length=200)
    attributes: Dict[str, Any] = {}
    price_minor: int = Field(ge=0)
    compare_at_minor: Optional[int] = Field(default=None, ge=0)
    stock_quantity: int = Field(default=0, ge=0)
    is_default: bool = False
    is_active: bool = True


def _url_scheme_validator(cls, v):
    if v is None or v == "":
        return v
    text = str(v).strip()
    if text.startswith("/") or text.lower().startswith(("http://", "https://")):
        return v
    raise ValueError("url must be http(s) or a site-relative path")


class MediaIn(BaseModel):
    url: str = URL1024

    _url_v = field_validator("url")(_url_scheme_validator)
    alt_text: Optional[str] = Field(default=None, max_length=255)
    media_type: str = Field(default="image", max_length=32)
    sort_order: int = 0
    # Optional association with one of this product's variants + gallery cover flag.
    variant_id: Optional[int] = None
    is_primary: bool = False


_PRODUCT_STATUSES = ("draft", "published", "moderation", "suspended")
_PRODUCT_CONDITIONS = ("new", "used", "refurbished")


def _status_validator(cls, v):
    if v is not None and v not in _PRODUCT_STATUSES:
        raise ValueError(f"status must be one of {_PRODUCT_STATUSES}")
    return v


def _condition_validator(cls, v):
    if v is not None and v not in _PRODUCT_CONDITIONS:
        raise ValueError(f"condition must be one of {_PRODUCT_CONDITIONS}")
    return v


class ProductIn(BaseModel):
    title: Dict[str, Any]
    description: Dict[str, Any] = {}
    slug: Optional[str] = Field(default=None, max_length=160)
    sku: str = SKU64
    category_id: Optional[int] = None
    brand_id: Optional[int] = None
    status: str = "draft"
    condition: str = "new"
    attributes: Dict[str, Any] = {}
    # is_featured intentionally NOT a seller field (admin-only, see ProductModerateIn)
    variants: List[VariantIn] = []
    media: List[MediaIn] = []

    _status_v = field_validator("status")(_status_validator)
    _condition_v = field_validator("condition")(_condition_validator)

    @field_validator("media", mode="before")
    @classmethod
    def _media_from_strings(cls, v):
        if isinstance(v, list):
            return [{"url": x} if isinstance(x, str) else x for x in v]
        return v


class ProductPatch(BaseModel):
    title: Optional[Dict[str, Any]] = None
    description: Optional[Dict[str, Any]] = None
    slug: Optional[str] = Field(default=None, max_length=160)
    category_id: Optional[int] = None
    brand_id: Optional[int] = None
    status: Optional[str] = None
    condition: Optional[str] = None
    attributes: Optional[Dict[str, Any]] = None
    variants: Optional[List[VariantIn]] = None
    media: Optional[List[MediaIn]] = None

    _status_v = field_validator("status")(_status_validator)
    _condition_v = field_validator("condition")(_condition_validator)

    @field_validator("media", mode="before")
    @classmethod
    def _media_from_strings(cls, v):
        if isinstance(v, list):
            return [{"url": x} if isinstance(x, str) else x for x in v]
        return v


class CartAddIn(BaseModel):
    product_id: int
    variant_id: int
    quantity: int = Field(default=1, gt=0)


class CartPatchIn(BaseModel):
    quantity: int = Field(gt=0)


class CouponIn(BaseModel):
    code: str = Field(max_length=64)


class AddressSnapshotIn(BaseModel):
    full_name: str = Field(max_length=160)
    phone: str = Field(max_length=32)
    wilaya: str = Field(max_length=64)
    wilaya_code: Optional[str] = Field(default=None, max_length=16)
    commune: str = Field(max_length=120)
    address_line: str = Field(max_length=255)
    label: Optional[str] = Field(default=None, max_length=80)
    lat: Optional[float] = Field(default=None, ge=-90, le=90)
    lng: Optional[float] = Field(default=None, ge=-180, le=180)


class CheckoutPreviewIn(BaseModel):
    address_id: Optional[int] = None
    address: Optional[AddressSnapshotIn] = None
    delivery_method: str = Field(default="standard", max_length=32)
    payment_method: str = Field(default="cod", max_length=16)
    coupon_code: Optional[str] = Field(default=None, max_length=64)


class CheckoutIn(CheckoutPreviewIn):
    idempotency_key: Optional[str] = Field(default=None, max_length=128)


class OrderStatusIn(BaseModel):
    status: str = Field(max_length=32)
    tracking_code: Optional[str] = Field(default=None, max_length=80)
    carrier: Optional[str] = Field(default=None, max_length=120)


class ReturnIn(BaseModel):
    reason: str = Field(max_length=2000)


class ReviewIn(BaseModel):
    order_item_id: int
    rating: int = Field(ge=1, le=5)
    body: Optional[str] = Field(default=None, max_length=5000)


class ReportIn(BaseModel):
    reason: Optional[str] = Field(default=None, max_length=2000)


class WishlistIn(BaseModel):
    product_id: int


class PriceAlertIn(BaseModel):
    product_id: int
    variant_id: Optional[int] = None
    target_price_minor: int = Field(ge=0)


class StockAlertIn(BaseModel):
    product_id: int
    variant_id: Optional[int] = None


class CompareIn(BaseModel):
    product_ids: List[int]


class NotificationPrefsIn(BaseModel):
    email_enabled: Optional[bool] = None
    push_enabled: Optional[bool] = None
    sms_enabled: Optional[bool] = None
    price_alerts: Optional[bool] = None
    stock_alerts: Optional[bool] = None
    order_updates: Optional[bool] = None
    marketing: Optional[bool] = None


class CategoryIn(BaseModel):
    parent_id: Optional[int] = None
    slug: Optional[str] = Field(default=None, max_length=120)
    names: Optional[Dict[str, Any]] = None
    image_url: Optional[str] = URL1024_OPT
    sort_order: int = 0
    is_active: bool = True


class BrandIn(BaseModel):
    name: str = Field(max_length=160)
    slug: str = Field(max_length=120)
    logo_url: Optional[str] = URL1024_OPT
    is_active: bool = True


class BrandPatchIn(BaseModel):
    name: Optional[str] = Field(default=None, max_length=160)
    slug: Optional[str] = Field(default=None, max_length=120)
    logo_url: Optional[str] = URL1024_OPT
    is_active: Optional[bool] = None


class BannerIn(BaseModel):
    title: Dict[str, Any] = {}
    image_url: Optional[str] = Field(default=None, max_length=1024)
    link_url: Optional[str] = URL1024_OPT
    sort_order: int = 0
    is_active: bool = True
    starts_at: Optional[Any] = None
    ends_at: Optional[Any] = None

    _dt_v = _dt_validator("starts_at", "ends_at")


class CollectionIn(BaseModel):
    slug: Optional[str] = Field(default=None, max_length=120)
    title: Optional[Dict[str, Any]] = None
    description: Dict[str, Any] = {}
    image_url: Optional[str] = URL1024_OPT
    is_active: bool = True
    sort_order: int = 0
    product_ids: List[int] = []


_PROMO_KINDS = ("coupon", "promotion", "free_shipping")


def _kind_validator(cls, v):
    if v is not None and v not in _PROMO_KINDS:
        raise ValueError(f"kind must be one of {_PROMO_KINDS}")
    return v


def _discount_type_validator(cls, v):
    if v is None:
        return v  # optional for PATCH; create handlers enforce presence
    # web dashboard uses the select option "fixed_amount" for fixed discounts
    if v in ("fixed_amount", "fixed-amount"):
        return "fixed"
    if v not in ("percent", "fixed"):
        raise ValueError("discount_type must be percent or fixed")
    return v


class PromotionIn(BaseModel):
    kind: str = "promotion"
    code: Optional[str] = Field(default=None, max_length=64)
    title: Optional[str] = Field(default=None, max_length=200)
    discount_type: Optional[str] = None
    discount_amount_minor: Optional[int] = Field(default=None, ge=0)
    discount_bps: Optional[int] = Field(default=None, ge=0, le=10000)
    max_discount_minor: Optional[int] = Field(default=None, ge=0)
    min_order_minor: int = Field(default=0, ge=0)
    seller_id: Optional[int] = None
    first_order_only: bool = False
    max_uses: Optional[int] = Field(default=None, ge=0)
    starts_at: Optional[Any] = None
    ends_at: Optional[Any] = None
    is_active: bool = True

    _kind_v = field_validator("kind")(_kind_validator)
    _type_v = field_validator("discount_type")(_discount_type_validator)
    _dt_v = _dt_validator("starts_at", "ends_at")


class SellerStatusIn(BaseModel):
    status: Optional[str] = Field(default=None, max_length=24)
    store_name: Optional[str] = Field(default=None, max_length=160)
    names: Optional[Dict[str, Any]] = None
    description: Optional[Any] = None
    logo_url: Optional[str] = Field(default=None, max_length=1024)
    cover_url: Optional[str] = Field(default=None, max_length=1024)
    wilaya: Optional[str] = Field(default=None, max_length=64)
    contact_email: Optional[str] = Field(default=None, max_length=254)
    phone: Optional[str] = Field(default=None, max_length=32)


class ProductModerateIn(BaseModel):
    status: str
    is_featured: Optional[bool] = None

    _status_v = field_validator("status")(_status_validator)


class MePatchIn(BaseModel):
    full_name: Optional[str] = Field(default=None, max_length=160)
    phone: Optional[str] = Field(default=None, max_length=32)
    locale: Optional[str] = Field(default=None, max_length=8)
    avatar_url: Optional[str] = Field(default=None, max_length=1024)

    _avatar_v = field_validator("avatar_url")(_url_scheme_validator)


class SellerPayoutDetailsIn(BaseModel):
    method: str = Field(default="bank", max_length=32)
    account_name: str = Field(min_length=2, max_length=160)
    account_number: str = Field(min_length=4, max_length=64)
    bank_name: Optional[str] = Field(default=None, max_length=160)
    notes: Optional[str] = Field(default=None, max_length=255)

    @field_validator("method")
    @classmethod
    def _method_valid(cls, v):
        v = (v or "").strip().lower()
        if v not in ("bank", "ccp"):
            raise ValueError("method must be one of bank, ccp")
        return v


class PayoutMarkPaidIn(BaseModel):
    reference: str = Field(min_length=2, max_length=120)
    method: Optional[str] = Field(default=None, max_length=32)
    notes: Optional[str] = Field(default=None, max_length=255)


class PayoutRejectIn(BaseModel):
    reason: str = Field(default="", max_length=255)


class SellerAdminPatchIn(BaseModel):
    store_name: Optional[str] = Field(default=None, max_length=160)
    names: Optional[Dict[str, Any]] = None
    description: Optional[Any] = None
    logo_url: Optional[str] = Field(default=None, max_length=1024)
    cover_url: Optional[str] = Field(default=None, max_length=1024)
    wilaya: Optional[str] = Field(default=None, max_length=64)
    contact_email: Optional[str] = Field(default=None, max_length=254)
    phone: Optional[str] = Field(default=None, max_length=32)

    _logo_v = field_validator("logo_url", "cover_url")(_url_scheme_validator)


class UserPatchIn(BaseModel):
    role: Optional[str] = None
    is_active: Optional[bool] = None
    full_name: Optional[str] = Field(default=None, max_length=160)


class SellerStoreIn(BaseModel):
    """Web dashboard sends many aliases; all optional, normalized server-side."""
    store_name: Optional[str] = Field(default=None, max_length=160)
    name: Optional[Dict[str, Any]] = None
    names: Optional[Dict[str, Any]] = None
    name_en: Optional[str] = Field(default=None, max_length=160)
    name_fr: Optional[str] = Field(default=None, max_length=160)
    name_ar: Optional[str] = Field(default=None, max_length=160)
    description: Optional[Any] = None
    description_en: Optional[str] = Field(default=None, max_length=2000)
    description_fr: Optional[str] = Field(default=None, max_length=2000)
    description_ar: Optional[str] = Field(default=None, max_length=2000)
    slug: Optional[str] = Field(default=None, max_length=120)
    logo_url: Optional[str] = URL1024_OPT
    cover_url: Optional[str] = URL1024_OPT
    banner_url: Optional[str] = URL1024_OPT
    contact_email: Optional[str] = EMAIL254_OPT
    email: Optional[str] = EMAIL254_OPT
    phone: Optional[str] = Field(default=None, max_length=32)
    phone_number: Optional[str] = Field(default=None, max_length=32)
    address: Optional[str] = Field(default=None, max_length=512)
    address_line: Optional[str] = Field(default=None, max_length=512)
    city: Optional[str] = Field(default=None, max_length=120)
    country: Optional[str] = Field(default=None, max_length=64)
    website: Optional[str] = URL1024_OPT
    website_url: Optional[str] = URL1024_OPT
    wilaya: Optional[str] = Field(default=None, max_length=64)


class SellerPromotionIn(BaseModel):
    code: Optional[str] = Field(default=None, max_length=64)
    title: Optional[str] = Field(default=None, max_length=200)
    kind: Optional[str] = "coupon"
    discount_type: Optional[str] = None
    discount_bps: Optional[int] = Field(default=None, ge=0, le=10000)
    discount_amount_minor: Optional[int] = Field(default=None, ge=0)
    max_discount_minor: Optional[int] = Field(default=None, ge=0)
    min_order_minor: Optional[int] = Field(default=None, ge=0)
    min_subtotal_minor: Optional[int] = Field(default=None, ge=0)
    max_uses: Optional[int] = Field(default=None, ge=0)
    usage_limit: Optional[int] = Field(default=None, ge=0)
    starts_at: Optional[Any] = None
    ends_at: Optional[Any] = None
    expires_at: Optional[Any] = None
    is_active: Optional[bool] = None

    _dt_v = _dt_validator("starts_at", "ends_at", "expires_at")


class ReviewModerateIn(BaseModel):
    status: Optional[str] = Field(default=None, max_length=24)
    is_visible: Optional[bool] = None
