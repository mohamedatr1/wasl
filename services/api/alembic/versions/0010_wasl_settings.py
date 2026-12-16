"""0010: WASL rebrand defaults for platform settings (fresh installs).

Migration 0002 seeded default `platform_settings` with the legacy VORIO brand
values. This migration upgrades only rows that still carry those legacy
defaults, so operator-customised values are never overwritten.
"""
import json

from alembic import op
import sqlalchemy as sa

revision = "0010"
down_revision = "0009"
branch_labels = None
depends_on = None

LEGACY_DEFAULTS = {
    "platform_name": ("VORIO", "WASL"),
    "support_email": ("support@vorio.dz", "support@wasl.dz"),
    "tagline": ("Good finds. Better everyday.", "Connect · Discover · Shop"),
}


def _update(bind, old, new):
    if old is None:
        op.execute(
            sa.text(
                "UPDATE platform_settings SET value = CAST(:new AS JSON), updated_at = now() "
                "WHERE key = :k AND value IS NULL"
            ).bindparams(k=new[0], new=json.dumps(new[1]))
        )
        return
    op.execute(
        sa.text(
            "UPDATE platform_settings SET value = CAST(:new AS JSON), updated_at = now() "
            "WHERE key = :k AND value::text = CAST(CAST(:old AS JSON) AS text)"
        ).bindparams(k=new[0], old=json.dumps(old), new=json.dumps(new[1]))
    )


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    if "platform_settings" not in insp.get_table_names():
        return
    for key, (old, new) in LEGACY_DEFAULTS.items():
        _update(bind, old, (key, new))
        # Fresh databases: insert the WASL default if the key is missing entirely.
        op.execute(
            sa.text(
                "INSERT INTO platform_settings (key, value, created_at, updated_at) "
                "VALUES (:k, CAST(:v AS JSON), now(), now()) ON CONFLICT (key) DO NOTHING"
            ).bindparams(k=key, v=json.dumps(new))
        )


def downgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    if "platform_settings" not in insp.get_table_names():
        return
    for key, (old, new) in LEGACY_DEFAULTS.items():
        _update(bind, new, (key, old))
