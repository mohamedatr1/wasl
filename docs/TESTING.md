# WASL — Testing & Validation Record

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

## Part 5/6 verification record (2026-12-16)

Environment: Windows, Python 3.10.11 venv `services\api\.venv`,
PostgreSQL 16 on `127.0.0.1:5433` (`vorio` demo + `vorio_test`), Flutter
3.24.5 at `.toolchain/flutter`, Node 24, Playwright Chromium cached.

| Area | Command | Result |
|---|---|---|
| Migrations | `alembic upgrade head` on `vorio` and `vorio_test` | `0009 (head)` — media variant/primary columns, payout lifecycle + seller payout details |
| Backend tests + coverage | `DATABASE_URL=…/vorio_test python -m pytest tests -q --cov=app --cov-report=term --cov-fail-under=80` | **125 passed**, 9 warnings; **87.15% line coverage** (gate >= 80% passes) |
| Flutter analyze | `flutter analyze` | **No issues found** |
| Flutter tests + coverage (local Windows) | `flutter test --coverage` + `python scripts/check_flutter_coverage.py --min 50` | **86 passed** (includes 6 accessibility/RTL tests for profile, following, coupons, start-selling, help, edit-profile across en/fr/ar, and 13 golden captures); **54.72% line coverage** (3712/6784) |
| Flutter tests + coverage (Linux CI equivalent) | `flutter test --coverage` on non-Windows (13 golden tests self-skip: golden PNGs use the Windows font rasterizer) + `check_flutter_coverage.py --min 25` | **73 passed, 13 skipped**, **28.64% line coverage** (1943/6784) — CI gate is 25% |
| Web typecheck/build | `npx tsc --noEmit`, `npm run build` | clean build |
| Live API E2E (Part 6) | `python scripts/e2e_part6.py` against :8000 | **ALL PASS** (29 checks: multipart upload + static serve, variant media/cover/foreign-variant rejection, payout details + validation, SSE delivery of message/typing/read, admin payouts authz) |
| Live API E2E (existing) | `scripts/security_check.py`, `smoke_e2e.py`, `e2e_verify.py`, `e2e_deep.py` | **ALL PASS** |
| Dashboard Playwright smoke | `node scripts/dashboard_smoke.mjs` against built web on :3000 | **ALL PASS** (seller new-product/photos upload controls/messages/payouts/store branding; admin payouts/settings/messages; customer sign-in notice + `/become-seller`) |
| Cleanup | `python scripts/cleanup_test_data.py` + `cleanup_smoke_orders.py` | DB restored: 18 users, 132 products (127 published), 9 orders, 0 conversations, 1 demo payout, 0 upload files |
| Load baseline | `python scripts/load_test.py --requests 400 --concurrency 8` (cache on, limiter off for run) | 400/400 HTTP 200, 21.5 rps, p50 368 ms, p95 654 ms, p99 797 ms (see `docs/PERFORMANCE.md`) |

New automated test files added in this pass:
`services/api/tests/test_part6_features.py` (uploads/storage, variant media,
payout lifecycle, realtime broker/SSE auth, cache headers + metrics
histograms) and `apps/mobile/test/accessibility_part6_test.dart`.

CI: `.github/workflows/ci.yml` now has four jobs — backend (pytest with
>= 80% coverage gate), flutter (pinned Flutter 3.24.5, analyze + coverage
gate >= 25% on Linux where goldens self-skip), web (typecheck/build/
Playwright smoke) and e2e (fresh Postgres 16 service → migrate + seed →
start API → run all probe scripts → cleanup → build web, start on :3000 →
Playwright dashboard smoke using `http://localhost:3000` so the SameSite=Lax
refresh cookie is same-site with the API). A concurrency group cancels
superseded runs per branch.

