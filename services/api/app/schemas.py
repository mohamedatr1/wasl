from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field, field_validator


class RegisterIn(BaseModel):
    email: str
    password: str = Field(min_length=8, max_length=128)
    full_name: str = ""
    phone: Optional[str] = None


class LoginIn(BaseModel):
    email: str
    password: str


class RefreshIn(BaseModel):
    refresh_token: str


class LogoutIn(BaseModel):
    refresh_token: Optional[str] = None


class PasswordResetRequestIn(BaseModel):
    email: str


class PasswordResetConfirmIn(BaseModel):
    token: str
    new_password: str = Field(min_length=8, max_length=128)


class AddressIn(BaseModel):
    label: Optional[str] = None
    full_name: str
    phone: str
    wilaya: str
    wilaya_code: Optional[str] = None
    commune: str
    address_line: str
    is_default: bool = False


class VariantIn(BaseModel):
    id: Optional[int] = None
    sku: str
    name: Optional[str] = None
    attributes: Dict[str, Any] = {}
    price_minor: int = Field(ge=0)
    compare_at_minor: Optional[int] = Field(default=None, ge=0)
    stock_quantity: int = Field(default=0, ge=0)
    is_default: bool = False
    is_active: bool = True


class MediaIn(BaseModel):
    url: str
    alt_text: Optional[str] = None
    media_type: str = "image"
    sort_order: int = 0


class ProductIn(BaseModel):
    title: Dict[str, Any]
    description: Dict[str, Any] = {}
    slug: Optional[str] = None
    sku: str
    category_id: Optional[int] = None
    brand_id: Optional[int] = None
    status: str = "draft"
    condition: str = "new"
    attributes: Dict[str, Any] = {}
    is_featured: bool = False
    variants: List[VariantIn] = []
    media: List[MediaIn] = []


class ProductPatch(BaseModel):
    title: Optional[Dict[str, Any]] = None
    description: Optional[Dict[str, Any]] = None
    slug: Optional[str] = None
    category_id: Optional[int] = None
    brand_id: Optional[int] = None
    status: Optional[str] = None
    condition: Optional[str] = None
    attributes: Optional[Dict[str, Any]] = None
    is_featured: Optional[bool] = None
    variants: Optional[List[VariantIn]] = None
    media: Optional[List[MediaIn]] = None


class CartAddIn(BaseModel):
    product_id: int
    variant_id: int
    quantity: int = Field(default=1, gt=0)


class CartPatchIn(BaseModel):
    quantity: int = Field(gt=0)


class CouponIn(BaseModel):
    code: str


class AddressSnapshotIn(BaseModel):
    full_name: str
    phone: str
    wilaya: str
    wilaya_code: Optional[str] = None
    commune: str
    address_line: str
    label: Optional[str] = None


class CheckoutPreviewIn(BaseModel):
    address_id: Optional[int] = None
    address: Optional[AddressSnapshotIn] = None
    delivery_method: str = "standard"
    payment_method: str = "cod"
    coupon_code: Optional[str] = None


class CheckoutIn(CheckoutPreviewIn):
    idempotency_key: Optional[str] = None


class OrderStatusIn(BaseModel):
    status: str
    tracking_code: Optional[str] = None
    carrier: Optional[str] = None


class ReturnIn(BaseModel):
    reason: str


class ReviewIn(BaseModel):
    order_item_id: int
    rating: int = Field(ge=1, le=5)
    body: Optional[str] = None


class ReportIn(BaseModel):
    reason: Optional[str] = None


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
    slug: str
    names: Dict[str, Any]
    image_url: Optional[str] = None
    sort_order: int = 0
    is_active: bool = True


class BrandIn(BaseModel):
    name: str
    slug: str
    logo_url: Optional[str] = None
    is_active: bool = True


class BannerIn(BaseModel):
    title: Dict[str, Any] = {}
    image_url: str
    link_url: Optional[str] = None
    sort_order: int = 0
    is_active: bool = True
    starts_at: Optional[Any] = None
    ends_at: Optional[Any] = None


class CollectionIn(BaseModel):
    slug: str
    title: Dict[str, Any]
    description: Dict[str, Any] = {}
    image_url: Optional[str] = None
    is_active: bool = True
    sort_order: int = 0
    product_ids: List[int] = []


class PromotionIn(BaseModel):
    kind: str = "promotion"
    code: Optional[str] = None
    title: Optional[str] = None
    discount_type: str
    discount_amount_minor: Optional[int] = Field(default=None, ge=0)
    discount_bps: Optional[int] = Field(default=None, ge=0, le=10000)
    max_discount_minor: Optional[int] = Field(default=None, ge=0)
    min_order_minor: int = Field(default=0, ge=0)
    seller_id: Optional[int] = None
    max_uses: Optional[int] = Field(default=None, ge=0)
    starts_at: Optional[Any] = None
    ends_at: Optional[Any] = None
    is_active: bool = True

    @field_validator("discount_type")
    @classmethod
    def check_type(cls, v):
        # web dashboard uses the select option "fixed_amount" for fixed discounts
        if v in ("fixed_amount", "fixed-amount"):
            return "fixed"
        if v not in ("percent", "fixed"):
            raise ValueError("discount_type must be percent or fixed")
        return v


class SellerStatusIn(BaseModel):
    status: str


class ProductModerateIn(BaseModel):
    status: str


class UserPatchIn(BaseModel):
    role: Optional[str] = None
    is_active: Optional[bool] = None
    full_name: Optional[str] = None


class SellerStoreIn(BaseModel):
    """Web dashboard sends many aliases; all optional, normalized server-side."""
    store_name: Optional[str] = None
    name: Optional[Dict[str, Any]] = None
    names: Optional[Dict[str, Any]] = None
    name_en: Optional[str] = None
    name_fr: Optional[str] = None
    name_ar: Optional[str] = None
    description: Optional[Any] = None
    description_en: Optional[str] = None
    description_fr: Optional[str] = None
    description_ar: Optional[str] = None
    slug: Optional[str] = None
    logo_url: Optional[str] = None
    cover_url: Optional[str] = None
    banner_url: Optional[str] = None
    contact_email: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    phone_number: Optional[str] = None
    address: Optional[str] = None
    address_line: Optional[str] = None
    city: Optional[str] = None
    country: Optional[str] = None
    website: Optional[str] = None
    website_url: Optional[str] = None
    wilaya: Optional[str] = None


class SellerPromotionIn(BaseModel):
    code: Optional[str] = None
    title: Optional[str] = None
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


class ReviewModerateIn(BaseModel):
    status: Optional[str] = None
    is_visible: Optional[bool] = None
