import uuid
from datetime import datetime, timezone
from sqlalchemy import Boolean, CheckConstraint, Column, DateTime, Float, ForeignKey, Integer, JSON, String, Text, UniqueConstraint, Index
from sqlalchemy.dialects.postgresql import TSVECTOR
from sqlalchemy.orm import relationship
from app.database import Base


def now():
    return datetime.now(timezone.utc)


class User(Base):
    __tablename__ = "users"
    __table_args__ = (CheckConstraint("role IN ('customer','seller','admin','super_admin')", name="ck_users_role"),)
    id = Column(Integer, primary_key=True)
    email = Column(String(320), unique=True, nullable=False, index=True)
    phone = Column(String(32), unique=True, nullable=True)
    password_hash = Column(String(512), nullable=False)
    full_name = Column(String(160), nullable=False, default="")
    role = Column(String(24), nullable=False, default="customer")
    is_active = Column(Boolean, nullable=False, default=True)
    locale = Column(String(8), nullable=False, default="en")
    avatar_url = Column(String(1024), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    seller_profile = relationship("SellerProfile", back_populates="user", uselist=False, cascade="all, delete-orphan")


class RefreshSession(Base):
    __tablename__ = "refresh_sessions"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    token_hash = Column(String(128), unique=True, nullable=False, index=True)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    revoked_at = Column(DateTime(timezone=True), nullable=True)
    replaced_by_id = Column(Integer, ForeignKey("refresh_sessions.id"), nullable=True)
    user_agent = Column(String(512), nullable=True)
    ip_address = Column(String(64), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class PasswordResetToken(Base):
    __tablename__ = "password_reset_tokens"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    token_hash = Column(String(128), unique=True, nullable=False)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    used_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Address(Base):
    __tablename__ = "addresses"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    label = Column(String(80), nullable=True)
    full_name = Column(String(160), nullable=False)
    phone = Column(String(32), nullable=False)
    wilaya = Column(String(64), nullable=False)
    wilaya_code = Column(String(16), nullable=True)
    commune = Column(String(120), nullable=False)
    address_line = Column(String(255), nullable=False)
    lat = Column(Float, nullable=True)
    lng = Column(Float, nullable=True)
    is_default = Column(Boolean, nullable=False, default=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)


class SellerProfile(Base):
    __tablename__ = "seller_profiles"
    __table_args__ = (CheckConstraint("status IN ('pending','approved','suspended')", name="ck_seller_status"),)
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False)
    store_name = Column(String(160), nullable=False)
    names = Column(JSON, nullable=True, default=dict)
    slug = Column(String(120), unique=True, nullable=False, index=True)
    description = Column(JSON, nullable=True)
    logo_url = Column(String(1024), nullable=True)
    cover_url = Column(String(1024), nullable=True)
    contact_email = Column(String(320), nullable=True)
    phone = Column(String(32), nullable=True)
    address = Column(String(512), nullable=True)
    city = Column(String(120), nullable=True)
    country = Column(String(64), nullable=True)
    website = Column(String(1024), nullable=True)
    status = Column(String(24), nullable=False, default="pending")
    commission_bps = Column(Integer, nullable=False, default=0)
    wilaya = Column(String(64), nullable=True)
    # Payout destination details (self-service, set by the seller)
    payout_method = Column(String(32), nullable=True)
    payout_account_name = Column(String(160), nullable=True)
    payout_account_number = Column(String(64), nullable=True)
    payout_bank_name = Column(String(160), nullable=True)
    payout_notes = Column(String(255), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    user = relationship("User", back_populates="seller_profile")


class Category(Base):
    __tablename__ = "categories"
    id = Column(Integer, primary_key=True)
    parent_id = Column(Integer, ForeignKey("categories.id", ondelete="CASCADE"), nullable=True, index=True)
    slug = Column(String(120), unique=True, nullable=False, index=True)
    names = Column(JSON, nullable=False, default=dict)
    image_url = Column(String(1024), nullable=True)
    sort_order = Column(Integer, nullable=False, default=0)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Brand(Base):
    __tablename__ = "brands"
    id = Column(Integer, primary_key=True)
    name = Column(String(160), nullable=False)
    slug = Column(String(120), unique=True, nullable=False, index=True)
    logo_url = Column(String(1024), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Product(Base):
    __tablename__ = "products"
    __table_args__ = (
        CheckConstraint("status IN ('draft','published','moderation','suspended')", name="ck_product_status"),
        CheckConstraint("condition IN ('new','used','refurbished')", name="ck_product_condition"),
    )
    id = Column(Integer, primary_key=True)
    seller_id = Column(Integer, ForeignKey("seller_profiles.id", ondelete="CASCADE"), nullable=False, index=True)
    category_id = Column(Integer, ForeignKey("categories.id"), nullable=True, index=True)
    brand_id = Column(Integer, ForeignKey("brands.id"), nullable=True, index=True)
    title = Column(JSON, nullable=False, default=dict)
    description = Column(JSON, nullable=True, default=dict)
    slug = Column(String(160), unique=True, nullable=False, index=True)
    sku = Column(String(120), unique=True, nullable=False, index=True)
    status = Column(String(24), nullable=False, default="draft", index=True)
    condition = Column(String(24), nullable=False, default="new")
    attributes = Column(JSON, nullable=True, default=dict)
    is_featured = Column(Boolean, nullable=False, default=False)
    rating_sum = Column(Integer, nullable=False, default=0)
    rating_count = Column(Integer, nullable=False, default=0)
    sales_count = Column(Integer, nullable=False, default=0)
    # Hybrid search maintenance (see app/ranking.py refresh_search_tsv; GIN indexes in migration 0006)
    search_tsv = Column(TSVECTOR, nullable=True)
    search_text = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    seller = relationship("SellerProfile")
    category = relationship("Category")
    brand = relationship("Brand")
    variants = relationship("ProductVariant", back_populates="product", cascade="all, delete-orphan")
    media = relationship("ProductMedia", back_populates="product", cascade="all, delete-orphan", order_by="ProductMedia.sort_order")


class ProductVariant(Base):
    __tablename__ = "product_variants"
    __table_args__ = (CheckConstraint("price_minor >= 0", name="ck_variant_price"), CheckConstraint("stock_quantity >= 0", name="ck_variant_stock"),)
    id = Column(Integer, primary_key=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False, index=True)
    sku = Column(String(120), unique=True, nullable=False, index=True)
    name = Column(String(200), nullable=True)
    attributes = Column(JSON, nullable=True, default=dict)
    price_minor = Column(Integer, nullable=False)
    compare_at_minor = Column(Integer, nullable=True)
    stock_quantity = Column(Integer, nullable=False, default=0)
    is_default = Column(Boolean, nullable=False, default=False)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    product = relationship("Product", back_populates="variants")


class ProductMedia(Base):
    __tablename__ = "product_media"
    id = Column(Integer, primary_key=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False, index=True)
    variant_id = Column(Integer, ForeignKey("product_variants.id", ondelete="SET NULL"), nullable=True, index=True)
    url = Column(String(1024), nullable=False)
    alt_text = Column(String(255), nullable=True)
    media_type = Column(String(32), nullable=False, default="image")
    is_primary = Column(Boolean, nullable=False, default=False)
    sort_order = Column(Integer, nullable=False, default=0)
    product = relationship("Product", back_populates="media")


class InventoryMovement(Base):
    __tablename__ = "inventory_movements"
    id = Column(Integer, primary_key=True)
    variant_id = Column(Integer, ForeignKey("product_variants.id", ondelete="CASCADE"), nullable=False, index=True)
    delta = Column(Integer, nullable=False)
    reason = Column(String(64), nullable=False)
    reference_type = Column(String(64), nullable=True)
    reference_id = Column(String(64), nullable=True)
    balance_after = Column(Integer, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Cart(Base):
    __tablename__ = "carts"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True)
    guest_token = Column(String(128), nullable=True, index=True)
    coupon_code = Column(String(64), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    items = relationship("CartItem", back_populates="cart", cascade="all, delete-orphan")


class CartItem(Base):
    __tablename__ = "cart_items"
    __table_args__ = (UniqueConstraint("cart_id", "variant_id", name="uq_cart_variant"), CheckConstraint("quantity > 0", name="ck_cart_qty"),)
    id = Column(Integer, primary_key=True)
    cart_id = Column(Integer, ForeignKey("carts.id", ondelete="CASCADE"), nullable=False, index=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False)
    variant_id = Column(Integer, ForeignKey("product_variants.id", ondelete="CASCADE"), nullable=False)
    quantity = Column(Integer, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    cart = relationship("Cart", back_populates="items")
    product = relationship("Product")
    variant = relationship("ProductVariant")


class Coupon(Base):
    __tablename__ = "coupons"
    __table_args__ = (
        CheckConstraint("discount_type IN ('percent','fixed')", name="ck_coupon_type"),
        CheckConstraint("kind IN ('coupon','promotion','free_shipping')", name="ck_coupon_kind"),
    )
    id = Column(Integer, primary_key=True)
    kind = Column(String(24), nullable=False, default="coupon")
    code = Column(String(64), unique=True, nullable=True, index=True)
    title = Column(String(200), nullable=True)
    discount_type = Column(String(16), nullable=False)
    discount_amount_minor = Column(Integer, nullable=True)
    discount_bps = Column(Integer, nullable=True)
    max_discount_minor = Column(Integer, nullable=True)
    min_order_minor = Column(Integer, nullable=False, default=0)
    first_order_only = Column(Boolean, nullable=False, default=False, server_default="false")
    seller_id = Column(Integer, ForeignKey("seller_profiles.id"), nullable=True)
    max_uses = Column(Integer, nullable=True)
    used_count = Column(Integer, nullable=False, default=0)
    starts_at = Column(DateTime(timezone=True), nullable=True)
    ends_at = Column(DateTime(timezone=True), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class DeliveryZone(Base):
    __tablename__ = "delivery_zones"
    id = Column(Integer, primary_key=True)
    wilaya_code = Column(String(16), unique=True, nullable=False, index=True)
    wilaya_name = Column(String(120), nullable=False)
    fee_minor = Column(Integer, nullable=False, default=50000)
    free_over_minor = Column(Integer, nullable=False, default=0, server_default="0")
    express_fee_minor = Column(Integer, nullable=True)
    estimated_days = Column(String(64), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)


class Order(Base):
    __tablename__ = "orders"
    __table_args__ = (
        CheckConstraint("status IN ('pending_payment','confirmed','processing','shipped','delivered','cancelled','returned')", name="ck_order_status"),
        CheckConstraint("payment_status IN ('cod_pending','paid_sandbox','sandbox_pending','awaiting_payment','paid_card','refunded','cancelled')", name="ck_payment_status"),
        CheckConstraint("payment_method IN ('cod','sandbox','card')", name="ck_payment_method"),
    )
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    seller_id = Column(Integer, ForeignKey("seller_profiles.id"), nullable=False, index=True)
    order_number = Column(String(48), unique=True, nullable=False, index=True)
    checkout_group_id = Column(String(64), nullable=False, index=True)
    status = Column(String(32), nullable=False, default="pending_payment", index=True)
    payment_status = Column(String(32), nullable=False, default="cod_pending")
    payment_method = Column(String(16), nullable=False, default="cod")
    delivery_method = Column(String(32), nullable=False, default="standard")
    subtotal_minor = Column(Integer, nullable=False, default=0)
    discount_minor = Column(Integer, nullable=False, default=0)
    delivery_fee_minor = Column(Integer, nullable=False, default=0)
    total_minor = Column(Integer, nullable=False, default=0)
    coupon_code = Column(String(64), nullable=True)
    address_snapshot = Column(JSON, nullable=False, default=dict)
    idempotency_key = Column(String(128), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    items = relationship("OrderItem", back_populates="order", cascade="all, delete-orphan")
    shipment = relationship("Shipment", back_populates="order", uselist=False, cascade="all, delete-orphan")
    seller = relationship("SellerProfile")


class OrderItem(Base):
    __tablename__ = "order_items"
    id = Column(Integer, primary_key=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="CASCADE"), nullable=False, index=True)
    product_id = Column(Integer, ForeignKey("products.id"), nullable=False)
    variant_id = Column(Integer, ForeignKey("product_variants.id"), nullable=False)
    seller_id = Column(Integer, ForeignKey("seller_profiles.id"), nullable=False)
    title_snapshot = Column(JSON, nullable=False, default=dict)
    variant_snapshot = Column(JSON, nullable=False, default=dict)
    sku_snapshot = Column(String(120), nullable=True)
    unit_price_minor = Column(Integer, nullable=False)
    quantity = Column(Integer, nullable=False)
    total_minor = Column(Integer, nullable=False)
    order = relationship("Order", back_populates="items")


class Shipment(Base):
    __tablename__ = "shipments"
    id = Column(Integer, primary_key=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="CASCADE"), unique=True, nullable=False)
    carrier = Column(String(120), nullable=True)
    tracking_code = Column(String(80), unique=True, nullable=True, index=True)
    status = Column(String(32), nullable=False, default="pending")
    wilaya = Column(String(64), nullable=True)
    delivery_fee_minor = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)
    order = relationship("Order", back_populates="shipment")
    events = relationship("ShipmentEvent", back_populates="shipment", cascade="all, delete-orphan", order_by="ShipmentEvent.created_at")


class ShipmentEvent(Base):
    __tablename__ = "shipment_events"
    id = Column(Integer, primary_key=True)
    shipment_id = Column(Integer, ForeignKey("shipments.id", ondelete="CASCADE"), nullable=False, index=True)
    status = Column(String(64), nullable=False)
    location = Column(String(160), nullable=True)
    note = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    shipment = relationship("Shipment", back_populates="events")


class Payment(Base):
    __tablename__ = "payments"
    __table_args__ = (CheckConstraint("method IN ('cod','sandbox','card')", name="ck_pay_method"), CheckConstraint("status IN ('pending','paid','refunded','failed','cancelled')", name="ck_pay_status"),)
    id = Column(Integer, primary_key=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="CASCADE"), nullable=False, index=True)
    method = Column(String(16), nullable=False)
    status = Column(String(24), nullable=False, default="pending")
    amount_minor = Column(Integer, nullable=False)
    currency = Column(String(8), nullable=False, default="DZD")
    provider_ref = Column(String(128), nullable=True)
    provider_payment_intent = Column(String(128), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Refund(Base):
    __tablename__ = "refunds"
    id = Column(Integer, primary_key=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="CASCADE"), nullable=False, index=True)
    payment_id = Column(Integer, ForeignKey("payments.id"), nullable=True)
    amount_minor = Column(Integer, nullable=False)
    reason = Column(Text, nullable=True)
    status = Column(String(24), nullable=False, default="pending")
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class ReturnRequest(Base):
    __tablename__ = "return_requests"
    id = Column(Integer, primary_key=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="CASCADE"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    reason = Column(Text, nullable=False)
    status = Column(String(24), nullable=False, default="requested")
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class WishlistItem(Base):
    __tablename__ = "wishlist_items"
    __table_args__ = (UniqueConstraint("user_id", "product_id", name="uq_wishlist"),)
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Review(Base):
    __tablename__ = "reviews"
    __table_args__ = (
        CheckConstraint("rating >= 1 AND rating <= 5", name="ck_review_rating"),
        CheckConstraint("status IN ('approved','hidden','pending')", name="ck_review_status"),
        UniqueConstraint("order_item_id", name="uq_review_order_item"),
    )
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    order_item_id = Column(Integer, ForeignKey("order_items.id", ondelete="CASCADE"), unique=True, nullable=False)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False, index=True)
    seller_id = Column(Integer, ForeignKey("seller_profiles.id"), nullable=True)
    rating = Column(Integer, nullable=False)
    body = Column(Text, nullable=True)
    helpful_count = Column(Integer, nullable=False, default=0)
    report_count = Column(Integer, nullable=False, default=0)
    status = Column(String(24), nullable=False, default="pending", server_default="pending", index=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)


class ReviewHelpful(Base):
    __tablename__ = "review_helpful"
    __table_args__ = (UniqueConstraint("review_id", "user_id", name="uq_helpful"),)
    id = Column(Integer, primary_key=True)
    review_id = Column(Integer, ForeignKey("reviews.id", ondelete="CASCADE"), nullable=False)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)


class ReviewReport(Base):
    __tablename__ = "review_reports"
    id = Column(Integer, primary_key=True)
    review_id = Column(Integer, ForeignKey("reviews.id", ondelete="CASCADE"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    reason = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Notification(Base):
    __tablename__ = "notifications"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    title = Column(String(200), nullable=False)
    body = Column(Text, nullable=True)
    type = Column(String(64), nullable=False, default="info")
    payload = Column(JSON, nullable=True, default=dict)
    is_read = Column(Boolean, nullable=False, default=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class NotificationPreference(Base):
    __tablename__ = "notification_preferences"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False)
    email_enabled = Column(Boolean, nullable=False, default=True)
    push_enabled = Column(Boolean, nullable=False, default=True)
    sms_enabled = Column(Boolean, nullable=False, default=False)
    price_alerts = Column(Boolean, nullable=False, default=True)
    stock_alerts = Column(Boolean, nullable=False, default=True)
    order_updates = Column(Boolean, nullable=False, default=True)
    marketing = Column(Boolean, nullable=False, default=False)


class PriceAlert(Base):
    __tablename__ = "price_alerts"
    __table_args__ = (UniqueConstraint("user_id", "product_id", "variant_id", name="uq_price_alert"),)
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False)
    variant_id = Column(Integer, ForeignKey("product_variants.id", ondelete="CASCADE"), nullable=True)
    target_price_minor = Column(Integer, nullable=False)
    is_active = Column(Boolean, nullable=False, default=True)
    notified_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class StockAlert(Base):
    __tablename__ = "stock_alerts"
    __table_args__ = (UniqueConstraint("user_id", "product_id", "variant_id", name="uq_stock_alert"),)
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False)
    variant_id = Column(Integer, ForeignKey("product_variants.id", ondelete="CASCADE"), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    notified_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Banner(Base):
    __tablename__ = "banners"
    id = Column(Integer, primary_key=True)
    title = Column(JSON, nullable=True, default=dict)
    image_url = Column(String(1024), nullable=False)
    link_url = Column(String(1024), nullable=True)
    sort_order = Column(Integer, nullable=False, default=0)
    is_active = Column(Boolean, nullable=False, default=True)
    starts_at = Column(DateTime(timezone=True), nullable=True)
    ends_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class Collection(Base):
    __tablename__ = "collections"
    id = Column(Integer, primary_key=True)
    slug = Column(String(120), unique=True, nullable=False, index=True)
    title = Column(JSON, nullable=False, default=dict)
    description = Column(JSON, nullable=True, default=dict)
    image_url = Column(String(1024), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    sort_order = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    items = relationship("CollectionItem", back_populates="collection", cascade="all, delete-orphan")


class CollectionItem(Base):
    __tablename__ = "collection_items"
    __table_args__ = (UniqueConstraint("collection_id", "product_id", name="uq_collection_item"),)
    id = Column(Integer, primary_key=True)
    collection_id = Column(Integer, ForeignKey("collections.id", ondelete="CASCADE"), nullable=False)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False)
    sort_order = Column(Integer, nullable=False, default=0)
    collection = relationship("Collection", back_populates="items")
    product = relationship("Product")


class Payout(Base):
    __tablename__ = "payouts"
    id = Column(Integer, primary_key=True)
    seller_id = Column(Integer, ForeignKey("seller_profiles.id", ondelete="CASCADE"), nullable=False, index=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="CASCADE"), nullable=True, unique=True, index=True)
    amount_minor = Column(Integer, nullable=False)
    currency = Column(String(8), nullable=False, default="DZD")
    status = Column(String(24), nullable=False, default="pending")
    period_start = Column(DateTime(timezone=True), nullable=True)
    period_end = Column(DateTime(timezone=True), nullable=True)
    approved_at = Column(DateTime(timezone=True), nullable=True)
    paid_at = Column(DateTime(timezone=True), nullable=True)
    reference = Column(String(120), nullable=True)
    method = Column(String(32), nullable=True)
    notes = Column(String(255), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class AuditLog(Base):
    __tablename__ = "audit_logs"
    id = Column(Integer, primary_key=True)
    actor_id = Column(Integer, ForeignKey("users.id"), nullable=True, index=True)
    action = Column(String(120), nullable=False, index=True)
    entity_type = Column(String(80), nullable=True)
    entity_id = Column(String(80), nullable=True)
    details = Column(JSON, nullable=True, default=dict)
    ip_address = Column(String(64), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class DeviceToken(Base):
    __tablename__ = "device_tokens"
    __table_args__ = (UniqueConstraint("user_id", "token", name="uq_device_user_token"),)
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    token = Column(String(512), nullable=False)
    platform = Column(String(32), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)


class PlatformSetting(Base):
    __tablename__ = "platform_settings"
    id = Column(Integer, primary_key=True)
    key = Column(String(120), unique=True, nullable=False, index=True)
    value = Column(JSON, nullable=True)
    updated_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)


class ProductView(Base):
    __tablename__ = "product_views"
    __table_args__ = (
        Index("ix_product_views_product_created", "product_id", "created_at"),
        Index("ix_product_views_user_product_created", "user_id", "product_id", "created_at"),
        Index("ix_product_views_guest_product_created", "guest_token", "product_id", "created_at"),
    )
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True)
    guest_token = Column(String(128), nullable=True, index=True)
    product_id = Column(Integer, ForeignKey("products.id", ondelete="CASCADE"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class SearchEvent(Base):
    __tablename__ = "search_events"
    __table_args__ = (
        Index("ix_search_events_query_created", "query_normalized", "created_at"),
        Index("ix_search_events_user_created", "user_id", "created_at"),
        Index("ix_search_events_guest_created", "guest_token", "created_at"),
    )
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True)
    guest_token = Column(String(128), nullable=True, index=True)
    query_normalized = Column(String(255), nullable=False, default="")
    results_count = Column(Integer, nullable=False, default=0)
    clicked_product_id = Column(Integer, ForeignKey("products.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)


class IdempotencyKey(Base):
    __tablename__ = "idempotency_keys"
    __table_args__ = (UniqueConstraint("scope", "key", name="uq_idem_scope_key"),)
    id = Column(Integer, primary_key=True)
    scope = Column(String(160), nullable=False, index=True)
    key = Column(String(160), nullable=False)
    request_hash = Column(String(128), nullable=False)
    response = Column(JSON, nullable=False)
    status_code = Column(Integer, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)

class Conversation(Base):
    __tablename__ = "conversations"
    id = Column(Integer, primary_key=True)
    buyer_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    seller_id = Column(Integer, ForeignKey("seller_profiles.id", ondelete="CASCADE"), nullable=False, index=True)
    order_id = Column(Integer, ForeignKey("orders.id", ondelete="SET NULL"), nullable=True, index=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=now, onupdate=now)


class Message(Base):
    __tablename__ = "messages"
    id = Column(Integer, primary_key=True)
    conversation_id = Column(Integer, ForeignKey("conversations.id", ondelete="CASCADE"), nullable=False, index=True)
    sender_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    body = Column(Text, nullable=False)
    read_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)

class Follow(Base):
    __tablename__ = "follows"
    __table_args__ = (UniqueConstraint("follower_id", "seller_profile_id", name="uq_follow_pair"),)
    id = Column(Integer, primary_key=True)
    follower_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    seller_profile_id = Column(Integer, ForeignKey("seller_profiles.id", ondelete="CASCADE"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=now)
