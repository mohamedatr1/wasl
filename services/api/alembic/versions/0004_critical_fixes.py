"""critical fix pass: payouts.order_id, alert notified_at, payments.provider_payment_intent, reviews default pending
Revision ID: 0004
Revises: 0003
Create Date: 2026-12-15

Idempotent: on a from-scratch database 0001's create_all already builds the
current schema, so every step checks existence first.
"""
from alembic import op
import sqlalchemy as sa

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None


def _cols(bind, table):
    insp = sa.inspect(bind)
    if not insp.has_table(table):
        return set()
    return {c["name"] for c in insp.get_columns(table)}


def upgrade() -> None:
    bind = op.get_bind()

    if "order_id" not in _cols(bind, "payouts"):
        op.add_column("payouts", sa.Column("order_id", sa.Integer(), sa.ForeignKey("orders.id", ondelete="CASCADE")))
        op.create_unique_constraint("uq_payouts_order_id", "payouts", ["order_id"])
        op.create_index("ix_payouts_order_id", "payouts", ["order_id"])

    for table in ("price_alerts", "stock_alerts"):
        if "notified_at" not in _cols(bind, table):
            op.add_column(table, sa.Column("notified_at", sa.DateTime(timezone=True)))

    if "provider_payment_intent" not in _cols(bind, "payments"):
        op.add_column("payments", sa.Column("provider_payment_intent", sa.String(128)))

    # new reviews await moderation by default (existing rows keep their status)
    if sa.inspect(bind).has_table("reviews") and "status" in _cols(bind, "reviews"):
        op.alter_column("reviews", "status", server_default="pending")


def downgrade() -> None:
    bind = op.get_bind()
    if sa.inspect(bind).has_table("reviews") and "status" in _cols(bind, "reviews"):
        op.alter_column("reviews", "status", server_default="approved")
    if "provider_payment_intent" in _cols(bind, "payments"):
        op.drop_column("payments", "provider_payment_intent")
    for table in ("price_alerts", "stock_alerts"):
        if "notified_at" in _cols(bind, table):
            op.drop_column(table, "notified_at")
    if "order_id" in _cols(bind, "payouts"):
        try:
            op.drop_index("ix_payouts_order_id", table_name="payouts")
        except Exception:
            pass
        try:
            op.drop_constraint("uq_payouts_order_id", "payouts", type_="unique")
        except Exception:
            pass
        op.drop_column("payouts", "order_id")
