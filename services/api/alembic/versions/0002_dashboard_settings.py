"""dashboard reconciliation: platform_settings, seller contact/names, review status, zone free_over
Revision ID: 0002
Revises: 0001
Create Date: 2026-12-15

Idempotent by design: 0001 builds the schema from current app.metadata via
create_all, so on a from-scratch database everything below may already exist;
on a database stamped at 0001 the missing pieces are added.
"""
import json

from alembic import op
import sqlalchemy as sa

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None

DEFAULT_SETTINGS = {
    "platform_name": "VORIO",
    "tagline": "Good finds. Better everyday.",
    "currency": "DZD",
    "sandbox_payments_enabled": True,
    "default_delivery_message": "Delivery across Algeria — cash on delivery available.",
    "support_email": "support@vorio.dz",
    "default_delivery_fee_minor": 50000,
}

SELLER_COLUMNS = [
    ("names", sa.JSON()),
    ("contact_email", sa.String(320)),
    ("phone", sa.String(32)),
    ("address", sa.String(512)),
    ("city", sa.String(120)),
    ("country", sa.String(64)),
    ("website", sa.String(1024)),
]


def _columns(bind, table):
    insp = sa.inspect(bind)
    if not insp.has_table(table):
        return set()
    return {c["name"] for c in insp.get_columns(table)}


def upgrade() -> None:
    bind = op.get_bind()
    insp = sa.inspect(bind)

    # platform_settings table (fresh DBs get it from 0001 create_all)
    if not insp.has_table("platform_settings"):
        op.create_table(
            "platform_settings",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("key", sa.String(120), nullable=False, unique=True),
            sa.Column("value", sa.JSON()),
            sa.Column("updated_by", sa.Integer(), sa.ForeignKey("users.id")),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_platform_settings_key", "platform_settings", ["key"])

    # seller_profiles: localized names + contact fields
    cols = _columns(bind, "seller_profiles")
    for name, type_ in SELLER_COLUMNS:
        if name not in cols:
            op.add_column("seller_profiles", sa.Column(name, type_))

    # reviews.status (moderation)
    if "status" not in _columns(bind, "reviews"):
        op.add_column("reviews", sa.Column("status", sa.String(24), nullable=False, server_default="approved"))
        op.create_index("ix_reviews_status", "reviews", ["status"])
    if "updated_at" not in _columns(bind, "reviews"):
        op.add_column("reviews", sa.Column("updated_at", sa.DateTime(timezone=True), nullable=True, server_default=sa.func.now()))

    # delivery_zones.free_over_minor
    if "free_over_minor" not in _columns(bind, "delivery_zones"):
        op.add_column("delivery_zones", sa.Column("free_over_minor", sa.Integer(), nullable=False, server_default="0"))

    # seed default settings (idempotent)
    for k, v in DEFAULT_SETTINGS.items():
        op.execute(
            sa.text(
                "INSERT INTO platform_settings (key, value, created_at, updated_at) VALUES (:k, CAST(:v AS JSON), now(), now()) "
                "ON CONFLICT (key) DO NOTHING"
            ).bindparams(k=k, v=json.dumps(v))
        )


def downgrade() -> None:
    bind = op.get_bind()
    insp = sa.inspect(bind)
    if insp.has_table("delivery_zones") and "free_over_minor" in _columns(bind, "delivery_zones"):
        op.drop_column("delivery_zones", "free_over_minor")
    if insp.has_table("reviews"):
        cols = _columns(bind, "reviews")
        if "updated_at" in cols:
            op.drop_column("reviews", "updated_at")
        if "status" in cols:
            try:
                op.drop_index("ix_reviews_status", table_name="reviews")
            except Exception:
                pass
            op.drop_column("reviews", "status")
    if insp.has_table("seller_profiles"):
        cols = _columns(bind, "seller_profiles")
        for name, _ in SELLER_COLUMNS:
            if name in cols:
                op.drop_column("seller_profiles", name)
    if insp.has_table("platform_settings"):
        op.drop_table("platform_settings")
