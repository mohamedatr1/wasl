"""0007: user avatar + buyer/seller messaging tables."""
from alembic import op
import sqlalchemy as sa

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    cols = [c["name"] for c in insp.get_columns("users")]
    if "avatar_url" not in cols:
        op.add_column("users", sa.Column("avatar_url", sa.String(1024), nullable=True))
    tables = insp.get_table_names()
    if "conversations" not in tables:
        op.create_table(
            "conversations",
            sa.Column("id", sa.Integer, primary_key=True),
            sa.Column("buyer_id", sa.Integer, sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
            sa.Column("seller_id", sa.Integer, sa.ForeignKey("seller_profiles.id", ondelete="CASCADE"), nullable=False),
            sa.Column("order_id", sa.Integer, sa.ForeignKey("orders.id", ondelete="SET NULL"), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        )
        op.create_index("ix_conversations_buyer_id", "conversations", ["buyer_id"])
        op.create_index("ix_conversations_seller_id", "conversations", ["seller_id"])
        op.create_index("ix_conversations_order_id", "conversations", ["order_id"])
    if "messages" not in tables:
        op.create_table(
            "messages",
            sa.Column("id", sa.Integer, primary_key=True),
            sa.Column("conversation_id", sa.Integer, sa.ForeignKey("conversations.id", ondelete="CASCADE"), nullable=False),
            sa.Column("sender_id", sa.Integer, sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
            sa.Column("body", sa.Text, nullable=False),
            sa.Column("read_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        )
        op.create_index("ix_messages_conversation_id", "messages", ["conversation_id"])
        op.create_index("ix_messages_sender_id", "messages", ["sender_id"])


def downgrade():
    op.drop_table("messages")
    op.drop_table("conversations")
    op.drop_column("users", "avatar_url")
