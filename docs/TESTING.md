# VORIO — Testing & Validation Record

This file records exactly what was executed for the demo-data lane, with
commands and outcomes. Backend/mobile test suites belong to their lanes
(see `docs/SECURITY_TESTS.md`); nothing here claims their results.

## Environment

- Windows, Python 3.10.11, backend venv `services\api\.venv`,
  PostgreSQL 16 (cluster `F:\market-app\.pgdata`, port 5433).
- All caches/artifacts stayed on `F:` (pip cache `F:\market-app\.cache\pip`).

## Executed checks

| # | Command (repo root) | Result |
|---|---|---|
| 1 | `python .cache\gen_catalog.py` → `scripts/data/catalog.json` | 132 products, 11/category, 10 sellers, 127 published / 3 moderation / 2 draft |
| 2 | `python scripts\fetch_demo_images.py --workers 10` | 120/132 downloaded, 12 source IDs returned 404 → replaced after probing candidates, re-fetched |
| 3 | Visual QA: 4 contact sheets (132 thumbs, labelled) + 29 candidate photos | ~25 mismatches fixed via image swaps, replacements, and honest product renames (e.g. mixer/blender/espresso rotation, monitor photo, medicine-free titles) |
| 4 | `python scripts\validate_demo_assets.py` | **PASS** — products=132, variants=295, sellers=10, categories=12 (+48 subs), images=132/132, no duplicate hashes, thumbs ≤600w, detail ≤1200w |
| 5 | `services\api\.venv\Scripts\python.exe -m scripts.seed_demo --dry-run` | Prints catalogue plan, no DB writes |
| 6 | `cd services\api && .venv\Scripts\python.exe -m alembic upgrade head` | Migration applied/no-op at head (rev. `0001_initial`) |
| 7 | `services\api\.venv\Scripts\python.exe -m scripts.seed_demo` (shared `vorio` DB) | **SEED COMPLETE** — created: 17 users, 10 sellers, 60 categories, 34 brands, 132 products, 295 variants, 132 media, 3 coupons, 4 banners, 7 collections (139 items), 7 orders, 5 shipments, 16 events, 2 reviews…; delivery zones 58 updated-in-place (rows pre-existed from backend) |
| 8 | Re-run seed (×2) | Run 2: created `{}`; run 3 (after small idempotency fixes): created `{}` **updated `{}`** |
| 9 | SQL counts on `vorio` | `products=132, variants=295, users=17, orders=7, reviews=2, coupons=3, delivery_zones=58` |
| 10 | Password verification via backend `verify_password` | customer/seller/admin/super_admin demo passwords all **True** |
| 11 | `python -m scripts.reset_demo --confirm-dev-reset --dry-run` | Counts only, nothing deleted |
| 12 | `python -m scripts.reset_demo` (no flag) | Refused (argparse: `--confirm-dev-reset` required) |
| 13 | `$env:APP_ENV='production'; reset --confirm-dev-reset --dry-run` | Refused: production guard |
| 14 | Scratch-DB cycle: create `vorio_seedtest` → alembic head → seed → **real reset** → verify → drop DB | Reset complete; post-check `0\|0\|0\|0\|0\|0` (products/demo users/categories/zones/orders/audit). First attempt exposed an FK bug (audit_logs→users); fixed ordering inside `reset_demo.py` and re-verified |
| 15 | Shared `vorio` DB after scratch test | Still seeded (132 products) — reset was **not** run against it |

## Not executed by this lane (no claims made)

- Backend `pytest` suite (`services/api/tests/`) — backend lane's gate.
- Flutter app build/tests and any live API HTTP smoke test — mobile/
  backend lanes' gates. The seed was verified at the DB/model layer.
- Load/performance tests (see `docs/PERFORMANCE.md` targets).
- Actual deletion against the shared `vorio` database (scratch DB used
  deliberately; shared demo data left intact for the other lanes).
