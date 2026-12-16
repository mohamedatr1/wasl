# WASL — Deployment (no Docker)

WASL deploys as plain host processes with a local PostgreSQL 16. This
document describes the verified development topology; production differs
only in secrets, TLS termination and backups (checklist below).

## Topology

| Component | How it runs | Where |
|---|---|---|
| PostgreSQL 16 | `F:\PostgreSQL\16\bin\postgres.exe`, data dir `F:\market-app\.pgdata`, port 5433, user `vorio` (trust, localhost) | This machine |
| API | `uvicorn app.main:app` from `services/api` with its venv | `services/api/.venv` |
| Mobile app | Flutter (`apps/mobile`) built/run by the mobile lane | `apps/mobile` |
| Demo media | Static mount of `assets/demo-images/` at `/assets/demo-images/` | Host/CDN |
| Demo seed | `python -m scripts.seed_demo` from repo root | `scripts/` |

## Verified setup sequence (Windows / PowerShell)

```powershell
# 0. PostgreSQL cluster already initialised at F:\market-app\.pgdata
#    (initdb + pg_ctl start -D F:\market-app\.pgdata -o "-p 5433" if needed),
#    then create the database once:
& "F:\PostgreSQL\16\bin\psql.exe" -h 127.0.0.1 -p 5433 -U vorio -d postgres `
  -c "CREATE DATABASE vorio OWNER vorio;"

# 1. Backend venv + deps (backend lane owns this; if absent:)
#    python -m venv services\api\.venv
#    services\api\.venv\Scripts\python.exe -m pip install -r services\api\requirements.txt

# 2. Config: copy .env.example values into services\api\.env
#    (DATABASE_URL=postgresql+psycopg://vorio@127.0.0.1:5433/vorio)

# 3. Migrate
cd services\api
.venv\Scripts\python.exe -m alembic upgrade head
cd ..\..

# 4. Validate + fetch demo assets (images only when manifest/files missing)
services\api\.venv\Scripts\python.exe scripts\validate_demo_assets.py
services\api\.venv\Scripts\python.exe scripts\fetch_demo_images.py   # skip if files exist

# 5. Seed demo data (idempotent; refuses production APP_ENV)
services\api\.venv\Scripts\python.exe -m scripts.seed_demo

# 6. Run the API
cd services\api
.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
#    Health: GET http://127.0.0.1:8000/health  ·  Docs: /docs
```

Reset demo data (dev only; requires the flag):

```powershell
services\api\.venv\Scripts\python.exe -m scripts.reset_demo --confirm-dev-reset --dry-run  # preview
services\api\.venv\Scripts\python.exe -m scripts.reset_demo --confirm-dev-reset            # delete demo rows
```

## Production checklist (differences from dev)

- [ ] Real `JWT_SECRET` (≥32 random bytes), `APP_ENV=production`,
      explicit `CORS_ORIGINS`, TLS in front of the API.
- [ ] PostgreSQL: password/scram auth (not trust), port not exposed,
      automated `pg_dump`/WAL backups tested by restore.
- [ ] **Never** run `seed_demo.py`/`reset_demo.py` against production
      (both refuse production env/URL hints; keep it that way).
- [ ] Serve `assets/demo-images/` (or an object store) with immutable
      caching; replace relative URLs with the CDN base when introduced.
- [ ] Process manager / service wrapper for uvicorn (e.g. NSSM/Windows
      service or systemd on Linux) with log rotation; request logs are
      JSON lines from `app/main.py`.
- [ ] Keep API rate limiting enabled (`RATE_LIMIT_ENABLED=true`, tighten
      `RATE_LIMIT_PER_MINUTE` / `AUTH_RATE_LIMIT_PER_MINUTE`), set `REDIS_URL`
      for multi-worker shared counters, and add edge rate limiting/WAF; monitor
      `/ready` and `/metrics`.

## Production runbook checklist

Verified baseline for this workspace: PostgreSQL `fsync = on`
(`SHOW fsync;` → `on`, checked 2026-12-15). Keep it on — never deploy
with `fsync=off` outside a throwaway benchmark.

- [ ] **Secrets**: generate a real `JWT_SECRET` (≥32 random bytes, e.g.
      `python -c "import secrets; print(secrets.token_urlsafe(48))"`),
      set `APP_ENV=production`, explicit `CORS_ORIGINS` (no `*` with
      credentials), DB password auth (not trust), bind Postgres to
      localhost/VPN only — never expose 5433.
- [ ] **TLS reverse proxy (nginx, no Docker)** in front of uvicorn:

  ```nginx
  server {
      listen 443 ssl http2;
      server_name api.wasl.dz;
      ssl_certificate     /etc/letsencrypt/live/api.wasl.dz/fullchain.pem;
      ssl_certificate_key /etc/letsencrypt/live/api.wasl.dz/privkey.pem;

      location / {
          proxy_pass http://127.0.0.1:8000;
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
          client_max_body_size 10m;
      }
      # Demo catalogue media (or your CDN), long-cache immutable files:
      location /assets/demo-images/ {
          alias /srv/vorio/assets/demo-images/;
          expires 30d;
          add_header Cache-Control "public, immutable";
      }
  }
  server { listen 80; server_name api.wasl.dz; return 301 https://$host$request_uri; }
  ```

- [ ] **Backup before every migration/deploy** and on a schedule:

  ```powershell
  # Windows (paths are examples on F:; adjust host/user/password handling)
  & "F:\PostgreSQL\16\bin\pg_dump.exe" -h 127.0.0.1 -p 5433 -U vorio -F c -f F:\backups\vorio-20261215-pre0003.dump vorio
  # Restore drill into a scratch DB (prove it works before you need it):
  & "F:\PostgreSQL\16\bin\psql.exe" -h 127.0.0.1 -p 5433 -U vorio -d postgres -c "CREATE DATABASE vorio_restore_drill OWNER vorio;"
  & "F:\PostgreSQL\16\bin\pg_restore.exe" -h 127.0.0.1 -p 5433 -U vorio -d vorio_restore_drill F:\backups\vorio-20261215-pre0003.dump
  & "F:\PostgreSQL\16\bin\psql.exe" -h 127.0.0.1 -p 5433 -U vorio -d vorio_restore_drill -tAc "SELECT count(*) FROM products;"
  & "F:\PostgreSQL\16\bin\psql.exe" -h 127.0.0.1 -p 5433 -U vorio -d postgres -c "DROP DATABASE vorio_restore_drill;"
  ```

- [ ] **Migration procedure**: backup → `alembic current` →
      `alembic upgrade head` (from `services/api`, backend venv) →
      `alembic current` shows the new revision → smoke `/health` +
      `/ready` → run seed only in dev (`python -m scripts.seed_demo` is
      idempotent and now maps coupons natively on ≥0003).
- [ ] **Rollback**: `git revert <release-commit>` (or redeploy the
      previous checkout), then `alembic downgrade <previous-revision>`
      against the pre-migration backup window. **Test downgrades on a
      scratch DB first** — early migrations lean on `create_all`
      idempotency, so validate the exact downgrade path before relying
      on it in an incident; restore the pg_dump if downgrade is unsafe.
- [ ] **Health/readiness**: `curl https://api.wasl.dz/health` →
      `{status:"ok",service:"vorio-api",currency:"DZD"}`;
      `curl https://api.wasl.dz/ready` → 200 only when the DB answers.

### Environment variables

From `services/api/app/config.py` + `services/api/.env.example`
(checked 2026-12-16). Secrets are never committed; `.env.example` files
contain placeholders only.

| Variable | Purpose | Production note |
|---|---|---|
| `DATABASE_URL` | Postgres DSN (`postgresql+psycopg://…`) | Password auth, least-privilege user |
| `JWT_SECRET` / `JWT_ALGORITHM` | Token signing | Rotate per environment; ≥32 random bytes |
| `APP_ENV` | `development` default; seed/reset refuse `production` | Set `production` |
| `ACCESS_TTL_SECONDS` (900) / `REFRESH_TTL_SECONDS` (2592000) / `PASSWORD_RESET_TTL_SECONDS` (3600) | Token lifetimes | Review refresh lifetime |
| `DEFAULT_DELIVERY_FEE_MINOR` (50000) / `CURRENCY` (DZD) | Fallback delivery fee | Per-environment |
| `CORS_ORIGINS` | Allowed web origins | Explicit list, never `*` with credentials |
| `DEMO_ASSETS_DIR` | Dir served at `/assets` (defaults to `<repo>/assets`) | Point at the deployed assets |
| `PUBLIC_BASE_URL` | Absolutize relative media URLs | Set to the public API origin |
| `RATE_LIMIT_ENABLED` / `RATE_LIMIT_PER_MINUTE` (120) / `AUTH_RATE_LIMIT_PER_MINUTE` (20) | Token-bucket rate limiting (global per-IP, stricter `/auth/*` per-IP and per-account on login/register/reset) | Keep enabled; tighten for public traffic; `TRUSTED_PROXY_COUNT` = proxy hops |
| `REDIS_URL` | Shared rate-limit counters across workers (`RedisRateLimiter`, in-process fallback) | Recommended with `--workers 2`+ |
| `STRIPE_SECRET_KEY` / `STRIPE_WEBHOOK_SECRET` / `STRIPE_SUCCESS_URL` / `STRIPE_CANCEL_URL` / `STRIPE_LIVE_MODE` | Card payments via Stripe Checkout + webhook HMAC verification | Leave empty for COD-only; `STRIPE_LIVE_MODE=false` until live keys reviewed |
| `SANDBOX_PAYMENTS_ENABLED_ENV` / `DEV_EXPOSE_RESET_TOKEN` | Sandbox payments kill-switch; reset-token dev exposure | Keep sandbox off + reset exposure `false` in production |
| `FCM_ACCESS_TOKEN` / `FCM_PROJECT_ID` / `FCM_SERVICE_ACCOUNT_PATH` | Push notification delivery (FCM HTTP v1) | Optional; empty = in-app notifications only |
| `STORAGE_BACKEND` (local) / `UPLOAD_DIR` / `UPLOAD_MAX_BYTES` (5 MB) | User uploads (`POST /api/v1/uploads/image`, served at `/uploads`) | Point `UPLOAD_DIR` at persistent storage; object storage plugs into `app/storage.py` |
| `METRICS_TOKEN` / `SENTRY_DSN` / `SENTRY_TRACES_SAMPLE_RATE` | Protect `/metrics`; error + performance tracing | Set a metrics token; sample rate e.g. `0.1` |

Repo-root `.env.example` mirrors this table for seed tooling
(`PIP_CACHE_DIR` must stay on F: in this workspace).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Backend not importable` from seed | Use the backend venv python and run from repo root (`-m scripts.seed_demo` adds `services/api` to `sys.path`) |
| `Database tables missing` | Run `alembic upgrade head` in `services/api` with `DATABASE_URL` pointing at the target DB |
| Images 404 in app | Mount `assets/demo-images/` at `/assets/demo-images/` on the host serving the client |
| `validate_demo_assets` FAIL on downloads | Re-run `scripts/fetch_demo_images.py` (records failures honestly in the manifest), then validate again |


## Production operations addendum (WASL)

### Environment
Copy `.env.production.example` (repo root) to `services/api/.env` on the
server and fill every secret. `APP_ENV=production` fails closed on a
missing/default/short `JWT_SECRET` and warns on localhost CORS origins,
missing SMTP, missing Stripe keys, and an unprotected `/metrics`.

### Email (password reset)
Set `SMTP_HOST/PORT/USER/PASSWORD/FROM/TLS`. Without SMTP the console
provider logs undelivered mail (dev only) and reset emails are NOT
delivered — reset tokens are never returned in API responses unless
`DEV_EXPOSE_RESET_TOKEN=true` (dev/tests only).

### Backups & restore (drill executed)
- Backup: `powershell -File scripts\backup_db.ps1` (pg_dump custom format
  to `backups/`, keeps last 14). Schedule with Task Scheduler/cron +
  copy off-box.
- Restore drill: `powershell -File scripts\restore_db.ps1 -File <dump>`
  restores into `vorio_restore_test` by default and prints row counts.
  Verified 2026-12-15: backup → restore → 18 users / 132 products /
  18 orders, scratch DB dropped. Run quarterly and after major migrations.

### Demo accounts — disable before shared deployment
`python scripts\disable_demo_accounts.py` (dry-run) then `--execute` to
deactivate all `@wasl.dz` demo accounts and revoke their sessions.
The seed script itself refuses non-loopback/production targets.

### Metrics & error tracking
- `GET /metrics` exposes Prometheus counters (`wasl_http_requests_total`,
  `wasl_uptime_seconds`) plus latency histograms
  (`wasl_http_request_duration_seconds_bucket|sum|count`). Set
  `METRICS_TOKEN` and scrape with header `X-Metrics-Token` in production;
  scrape + alert rules (target down, 5xx rate, p95 latency, no traffic)
  live in `infra/prometheus/`.
- Set `SENTRY_DSN` to enable Sentry (initialised lazily; failures to init
  are logged, never fatal); `SENTRY_TRACES_SAMPLE_RATE` sets performance
  tracing (default 0.0 = errors only, e.g. `0.1` in production). Database
  query errors remain in structured JSON logs.

### Scaling
- API: run `--workers 2`+ (see `infra/systemd/wasl-api.service`) and set
  `REDIS_URL` so rate limiting is shared across workers (fixed-window
  Redis counters with in-process fallback). Short-TTL response caches
  (`/home`, `/categories`, `/brands`, product detail; `X-Cache` header)
  and the SSE messaging broker (`app/realtime.py`) are per-process: they
  stay correct with multiple workers (explicit invalidation / snapshot
  reload) but realtime events fan out within one process — move the broker
  to Redis pub/sub behind the same interface when scaling out.
- Reverse proxy: `infra/nginx/wasl.conf` (TLS, `/assets` served from disk
  with 30-day immutable caching, dashboards on apex, API on `api.`);
  mount `/uploads` with the same caching policy once uploads are enabled.

### Security verification (repeatable)
`python scripts/security_check.py --base-url http://127.0.0.1:8000`
runs live checks: unauthenticated/customer admin rejection, evil-CORS
non-echo, security headers, reset-token non-exposure, SQLi-shaped input
handling, cross-user order IDOR (full checkout flow); add
`--prod-base-url` to also verify sandbox-payment rejection in production.
All checks passed in the 2026-12-16 verification run and in CI. The
backend suite (`pytest --cov=app --cov-fail-under=80`) and the web
Playwright/dashboard smokes run automatically in GitHub Actions.

### Mobile release
Android signing keystore is generated locally (gitignored
`android/keystore.properties` + `RELEASE_SIGNING.local.md` at repo root —
back up both offline). Signed release APK verified with `apksigner`.
Store builds must use a real HTTPS `API_BASE_URL` and must NOT set
`ALLOW_INSECURE_API`. iOS: see `docs/IOS_RELEASE.md`.
