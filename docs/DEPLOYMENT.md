# VORIO — Deployment (no Docker)

VORIO deploys as plain host processes with a local PostgreSQL 16. This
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
- [ ] Rate-limit auth endpoints at the edge; monitor `/ready`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Backend not importable` from seed | Use the backend venv python and run from repo root (`-m scripts.seed_demo` adds `services/api` to `sys.path`) |
| `Database tables missing` | Run `alembic upgrade head` in `services/api` with `DATABASE_URL` pointing at the target DB |
| Images 404 in app | Mount `assets/demo-images/` at `/assets/demo-images/` on the host serving the client |
| `validate_demo_assets` FAIL on downloads | Re-run `scripts/fetch_demo_images.py` (records failures honestly in the manifest), then validate again |
