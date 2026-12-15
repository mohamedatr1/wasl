"""ranking engine: product_views + search_events, products FTS columns + GIN/trgm indexes, pg_trgm
Revision ID: 0006
Revises: 0005
Create Date: 2026-12-15

Idempotent inspector pattern (as 0004/0005): fresh DBs get tables/columns via
0001 create_all from current metadata; existing DBs get them added here.
The pg_trgm extension creation is wrapped so a restricted environment degrades
(trigram index skipped) instead of failing the whole migration.
"""
import unicodedata

from alembic import op
import sqlalchemy as sa

revision = "0006"
down_revision = "0005"
branch_labels = None
depends_on = None


def _norm(s):
    s = unicodedata.normalize("NFKD", (s or "").lower())
    s = "".join(c for c in s if not unicodedata.combining(c))
    return " ".join(s.split())


def _loc(d, *keys):
    if isinstance(d, dict):
        return " ".join(str(d.get(k) or "") for k in keys)
    return str(d or "")


def upgrade() -> None:
    bind = op.get_bind()
    insp = sa.inspect(bind)

    # pg_trgm extension (guarded; DO block swallows failures into a NOTICE)
    op.execute("""
        DO $$ BEGIN
            CREATE EXTENSION IF NOT EXISTS pg_trgm;
        EXCEPTION WHEN OTHERS THEN
            RAISE NOTICE 'pg_trgm unavailable, trigram index will be skipped';
        END $$;
    """)

    # event tables (checkfirst create from metadata matches app.models)
    from app.database import Base
    import app.models  # noqa: F401
    for table_name in ("product_views", "search_events"):
        if not insp.has_table(table_name):
            Base.metadata.tables[table_name].create(bind=bind, checkfirst=True)

    # FTS columns on products
    cols = set()
    if insp.has_table("products"):
        cols = {c["name"] for c in insp.get_columns("products")}
    if "search_text" not in cols:
        op.add_column("products", sa.Column("search_text", sa.Text()))
    if "search_tsv" not in cols:
        op.add_column("products", sa.Column("search_tsv", sa.dialects.postgresql.TSVECTOR()))

    # backfill search_text/search_tsv from existing JSON titles/descriptions (python loop, idempotent)
    if insp.has_table("products"):
        rows = bind.execute(sa.text(
            "SELECT p.id, p.title, p.description, b.name AS brand_name, c.names AS cat_names "
            "FROM products p LEFT JOIN brands b ON b.id = p.brand_id LEFT JOIN categories c ON c.id = p.category_id"
        )).mappings().all()
        for r in rows:
            title = _loc(r["title"], "en", "fr", "ar")
            brand_cat = " ".join(x for x in [_norm(r["brand_name"] or ""), _norm(_loc(r["cat_names"], "en", "fr", "ar"))] if x)
            desc = _loc(r["description"], "en", "fr", "ar")
            full = _norm(" ".join([title, brand_cat, desc]))
            a = _norm(title); btxt = brand_cat; c = _norm(desc)
            bind.execute(sa.text(
                "UPDATE products SET search_text = :full, "
                "search_tsv = setweight(to_tsvector('simple', :a), 'A') || setweight(to_tsvector('simple', :b), 'B') "
                "|| setweight(to_tsvector('simple', :c), 'C') WHERE id = :id"
            ), {"full": full, "a": a or " ", "b": btxt or " ", "c": c or " ", "id": r["id"]})

    # indexes (guarded DO blocks; CREATE INDEX IF NOT EXISTS is not transactional-safe to redo blindly)
    op.execute("CREATE INDEX IF NOT EXISTS ix_products_search_tsv_gin ON products USING GIN (search_tsv)")
    op.execute("""
        DO $$ BEGIN
            CREATE INDEX IF NOT EXISTS ix_products_search_text_trgm ON products USING GIN (search_text gin_trgm_ops);
        EXCEPTION WHEN OTHERS THEN
            RAISE NOTICE 'trigram index skipped (pg_trgm unavailable)';
        END $$;
    """)


def downgrade() -> None:
    bind = op.get_bind()
    insp = sa.inspect(bind)
    op.execute("DROP INDEX IF EXISTS ix_products_search_text_trgm")
    op.execute("DROP INDEX IF EXISTS ix_products_search_tsv_gin")
    if insp.has_table("search_events"):
        op.drop_table("search_events")
    if insp.has_table("product_views"):
        op.drop_table("product_views")
    if insp.has_table("products"):
        cols = {c["name"] for c in insp.get_columns("products")}
        if "search_tsv" in cols:
            op.drop_column("products", "search_tsv")
        if "search_text" in cols:
            op.drop_column("products", "search_text")
