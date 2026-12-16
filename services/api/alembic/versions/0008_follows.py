"""0008: store follows."""
from alembic import op
import sqlalchemy as sa

revision = "0008"
down_revision = "0007"
branch_labels = None
depends_on = None


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    if "follows" not in insp.get_table_names():
        op.create_table(
            "follows",
            sa.Column("id", sa.Integer, primary_key=True),
            sa.Column("follower_id", sa.Integer, sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
            sa.Column("seller_profile_id", sa.Integer, sa.ForeignKey("seller_profiles.id", ondelete="CASCADE"), nullable=False),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.UniqueConstraint("follower_id", "seller_profile_id", name="uq_follow_pair"),
        )
        op.create_index("ix_follows_follower_id", "follows", ["follower_id"])
        op.create_index("ix_follows_seller_profile_id", "follows", ["seller_profile_id"])


def downgrade():
    op.drop_table("follows")
