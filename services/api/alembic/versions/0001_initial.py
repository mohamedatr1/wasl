"""initial schema
Revision ID: 0001
Revises:
Create Date: 2026-12-15
"""
from alembic import op
import sqlalchemy as sa

revision = "0001"
down_revision = None
branch_labels = None
depends_on = None

WILAYAS = [
    ("01", "Adrar", 80000), ("02", "Chlef", 60000), ("03", "Laghouat", 70000),
    ("04", "Oum El Bouaghi", 60000), ("05", "Batna", 60000), ("06", "Bejaia", 55000),
    ("07", "Biskra", 60000), ("08", "Bechar", 80000), ("09", "Blida", 50000),
    ("10", "Bouira", 55000), ("11", "Tamanrasset", 100000), ("12", "Tebessa", 65000),
    ("13", "Tlemcen", 65000), ("14", "Tiaret", 60000), ("15", "Tizi Ouzou", 55000),
    ("16", "Alger", 40000), ("17", "Djelfa", 70000), ("18", "Jijel", 60000),
    ("19", "Setif", 55000), ("20", "Saida", 65000), ("21", "Skikda", 60000),
    ("22", "Sidi Bel Abbes", 60000), ("23", "Annaba", 60000), ("24", "Guelma", 60000),
    ("25", "Constantine", 55000), ("26", "Medea", 55000), ("27", "Mostaganem", 60000),
    ("28", "MSila", 60000), ("29", "Mascara", 60000), ("30", "Ouargla", 70000),
    ("31", "Oran", 55000), ("32", "El Bayadh", 75000), ("33", "Illizi", 100000),
    ("34", "Bordj Bou Arreridj", 55000), ("35", "Boumerdes", 45000), ("36", "El Tarf", 65000),
    ("37", "Tindouf", 110000), ("38", "Tissemsilt", 60000), ("39", "El Oued", 65000),
    ("40", "Khenchela", 60000), ("41", "Souk Ahras", 65000), ("42", "Tipaza", 45000),
    ("43", "Mila", 60000), ("44", "Ain Defla", 55000), ("45", "Naama", 75000),
    ("46", "Ain Temouchent", 65000), ("47", "Ghardaia", 70000), ("48", "Relizane", 60000),
    ("49", "Timimoun", 90000), ("50", "Bordj Badji Mokhtar", 110000), ("51", "Ouled Djellal", 65000),
    ("52", "Beni Abbes", 85000), ("53", "In Salah", 95000), ("54", "In Guezzam", 110000),
    ("55", "Touggourt", 65000), ("56", "Djanet", 105000), ("57", "El MGhair", 65000),
    ("58", "El Meniaa", 70000),
]


def upgrade() -> None:
    # Import here so metadata matches app.models exactly.
    from app.database import Base
    import app.models  # noqa: F401
    bind = op.get_bind()
    Base.metadata.create_all(bind=bind)
    for code, name, fee in WILAYAS:
        op.execute(
            sa.text(
                "INSERT INTO delivery_zones (wilaya_code, wilaya_name, fee_minor, express_fee_minor, estimated_days, is_active) "
                "VALUES (:c, :n, :f, :e, '2-5 days', true) ON CONFLICT (wilaya_code) DO NOTHING"
            ).bindparams(c=code, n=name, f=fee, e=fee + 40000)
        )


def downgrade() -> None:
    from app.database import Base
    import app.models  # noqa: F401
    bind = op.get_bind()
    Base.metadata.drop_all(bind=bind)
