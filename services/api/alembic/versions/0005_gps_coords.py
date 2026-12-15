"""gps coords: addresses.lat/lng (order address_snapshot JSON carries them thereafter)
Revision ID: 0005
Revises: 0004
Create Date: 2026-12-15

Idempotent: on a from-scratch database 0001's create_all already builds the
current schema, so the inspector guard makes this a no-op there.
"""
from alembic import op
import sqlalchemy as sa

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None


def _cols(bind, table):
    insp = sa.inspect(bind)
    if not insp.has_table(table):
        return set()
    return {c["name"] for c in insp.get_columns(table)}


def upgrade() -> None:
    bind = op.get_bind()
    cols = _cols(bind, "addresses")
    if "lat" not in cols:
        op.add_column("addresses", sa.Column("lat", sa.Float()))
    if "lng" not in cols:
        op.add_column("addresses", sa.Column("lng", sa.Float()))


def downgrade() -> None:
    bind = op.get_bind()
    cols = _cols(bind, "addresses")
    if "lng" in cols:
        op.drop_column("addresses", "lng")
    if "lat" in cols:
        op.drop_column("addresses", "lat")
