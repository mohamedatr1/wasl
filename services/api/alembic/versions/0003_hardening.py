"""production hardening: coupon free_shipping/first_order_only, card payments, device_tokens
Revision ID: 0003
Revises: 0002
Create Date: 2026-12-15

Idempotent: on a from-scratch database 0001's create_all already builds the
current schema, so every step below checks existence before applying.
"""
from alembic import op
import sqlalchemy as sa

revision = "0003"
down_revision = "0002"
branch_labels = None
depends_on = None

def _replace_check(bind, table, name, sqltext):
    insp = sa.inspect(bind)
    if not insp.has_table(table):
        return
    existing = {c["name"] for c in insp.get_check_constraints(table)}
    if name in existing:
        op.drop_constraint(name, table, type_="check")
    op.create_check_constraint(name, table, sqltext)


def upgrade() -> None:
    bind = op.get_bind()
    insp = sa.inspect(bind)

    # coupons.first_order_only (backfill false)
    if insp.has_table("coupons"):
        cols = {c["name"] for c in insp.get_columns("coupons")}
        if "first_order_only" not in cols:
            op.add_column("coupons", sa.Column("first_order_only", sa.Boolean(), nullable=False, server_default="false"))

    # widened check constraints (drop + recreate with the expanded value sets)
    _replace_check(bind, "coupons", "ck_coupon_kind", "kind IN ('coupon','promotion','free_shipping')")
    _replace_check(bind, "orders", "ck_payment_method", "payment_method IN ('cod','sandbox','card')")
    _replace_check(bind, "orders", "ck_payment_status", "payment_status IN ('cod_pending','paid_sandbox','sandbox_pending','awaiting_payment','paid_card','refunded','cancelled')")
    _replace_check(bind, "payments", "ck_pay_method", "method IN ('cod','sandbox','card')")

    # device_tokens table (fresh DBs already have it via 0001 create_all)
    if not insp.has_table("device_tokens"):
        op.create_table(
            "device_tokens",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
            sa.Column("token", sa.String(512), nullable=False),
            sa.Column("platform", sa.String(32)),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
            sa.UniqueConstraint("user_id", "token", name="uq_device_user_token"),
        )
        op.create_index("ix_device_tokens_user_id", "device_tokens", ["user_id"])


def downgrade() -> None:
    bind = op.get_bind()
    insp = sa.inspect(bind)
    if insp.has_table("device_tokens"):
        op.drop_table("device_tokens")
    # NOTE: narrowing constraints fails if free_shipping/card data exists — intentional.
    _replace_check(bind, "payments", "ck_pay_method", "method IN ('cod','sandbox')")
    _replace_check(bind, "orders", "ck_payment_status", "payment_status IN ('cod_pending','paid_sandbox','sandbox_pending','refunded','cancelled')")
    _replace_check(bind, "orders", "ck_payment_method", "payment_method IN ('cod','sandbox')")
    _replace_check(bind, "coupons", "ck_coupon_kind", "kind IN ('coupon','promotion')")
    if insp.has_table("coupons"):
        cols = {c["name"] for c in insp.get_columns("coupons")}
        if "first_order_only" in cols:
            op.drop_column("coupons", "first_order_only")
