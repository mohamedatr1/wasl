"""0009: variant-level media + primary flag, payout lifecycle + seller payout details."""
from alembic import op
import sqlalchemy as sa

revision = "0009"
down_revision = "0008"
branch_labels = None
depends_on = None


def _cols(bind, table):
    insp = sa.inspect(bind)
    if table not in insp.get_table_names():
        return set()
    return {c["name"] for c in insp.get_columns(table)}


def upgrade():
    bind = op.get_bind()

    # --- product_media: variant association + primary/cover flag ---
    pm = _cols(bind, "product_media")
    if "variant_id" not in pm:
        op.add_column("product_media", sa.Column("variant_id", sa.Integer, nullable=True))
        op.create_foreign_key(
            "fk_product_media_variant_id", "product_media", "product_variants",
            ["variant_id"], ["id"], ondelete="SET NULL",
        )
        op.create_index("ix_product_media_variant_id", "product_media", ["variant_id"])
    if "is_primary" not in pm:
        op.add_column(
            "product_media",
            sa.Column("is_primary", sa.Boolean, nullable=False, server_default=sa.false()),
        )

    # --- seller_profiles: payout details ---
    sp = _cols(bind, "seller_profiles")
    for name, col in (
        ("payout_method", sa.Column("payout_method", sa.String(32), nullable=True)),
        ("payout_account_name", sa.Column("payout_account_name", sa.String(160), nullable=True)),
        ("payout_account_number", sa.Column("payout_account_number", sa.String(64), nullable=True)),
        ("payout_bank_name", sa.Column("payout_bank_name", sa.String(160), nullable=True)),
        ("payout_notes", sa.Column("payout_notes", sa.String(255), nullable=True)),
    ):
        if name not in sp:
            op.add_column("seller_profiles", col)

    # --- payouts: approval / settlement lifecycle ---
    po = _cols(bind, "payouts")
    for name, col in (
        ("approved_at", sa.Column("approved_at", sa.DateTime(timezone=True), nullable=True)),
        ("paid_at", sa.Column("paid_at", sa.DateTime(timezone=True), nullable=True)),
        ("reference", sa.Column("reference", sa.String(120), nullable=True)),
        ("method", sa.Column("method", sa.String(32), nullable=True)),
        ("notes", sa.Column("notes", sa.String(255), nullable=True)),
    ):
        if name not in po:
            op.add_column("payouts", col)


def downgrade():
    bind = op.get_bind()
    po = _cols(bind, "payouts")
    for name in ("notes", "method", "reference", "paid_at", "approved_at"):
        if name in po:
            op.drop_column("payouts", name)
    sp = _cols(bind, "seller_profiles")
    for name in ("payout_notes", "payout_bank_name", "payout_account_number", "payout_account_name", "payout_method"):
        if name in sp:
            op.drop_column("seller_profiles", name)
    pm = _cols(bind, "product_media")
    if "is_primary" in pm:
        op.drop_column("product_media", "is_primary")
    if "variant_id" in pm:
        try:
            op.drop_index("ix_product_media_variant_id", table_name="product_media")
        except Exception:
            pass
        try:
            op.drop_constraint("fk_product_media_variant_id", "product_media", type_="foreignkey")
        except Exception:
            pass
        op.drop_column("product_media", "variant_id")
