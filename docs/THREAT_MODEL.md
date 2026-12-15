# VORIO — Threat Model (STRIDE, demo-scope)

Assets: user credentials & sessions, seller catalogue integrity, order/
payment state (COD/sandbox), coupons, stock counts, audit trail, demo
seed tooling, catalogue photography.

| Threat | Vector | Mitigation in place | Residual risk |
|---|---|---|---|
| Spoofing | Credential stuffing against `/login`; stolen refresh token | argon2 hashing; refresh tokens hashed at rest, rotatable/revocable | No rate-limit/lockout observed → add before production |
| Tampering | Price/stock edits by non-owner sellers; coupon abuse (reuse beyond limit, below min-order) | Role + ownership checks; coupon window/limit/min/seller validation server-side; DB check constraints; idempotent checkout | Race conditions need the DB transaction discipline already used at checkout — keep reviewing new handlers |
| Tampering (seed) | Running `reset_demo.py` against production | `--confirm-dev-reset` required; production env/URL refusal; deletes demo rows only | Operator error with a misnamed dev DB — mitigated by localhost/prod-hint checks, not eliminated |
| Repudiation | Seller denies order/price change | Order/item snapshots, inventory movements, audit logs, request IDs | COD cash handling itself is offline/out of scope |
| Information disclosure | IDOR on orders/addresses; verbose errors | Per-user filtering in handlers; structured error envelope (details field exists — keep it free of internals in prod) | Enumerable IDs (integer PKs) — authorisation, not obscurity, is the control; verify every new route |
| Information disclosure | Secrets in repo | `.env` ignored; `.env.example` placeholders only; JWT secret must be rotated per environment | Dev default secret in config — rotate (see SECURITY.md) |
| Denial of service | Expensive search/filter queries; huge media uploads | Pagination on catalogue lists (backend); demo images are pre-sized | No WAF/rate-limit in dev stack; add at the edge in production |
| Elevation of privilege | Customer calling seller/admin endpoints | Role gates on `/seller/*` and `/admin/*`; role stored server-side, JWT role claim re-checked against DB state by handlers/deps | New routes must default to authenticated + authorised |
| Supply chain | Compromised dependencies / typosquatted packages | Pinned versions in `services/api/requirements.txt` | Pin + hash in production; review upgrades |
| Media integrity | Hot-linked or replaced product photos | Manifest pins source URL + provider per photo; validator hashes detail files and rejects duplicates | Manifest is a demo control, not a CDN integrity guarantee |

## Trust boundaries

1. Internet → API (JWT/CORS/validation here).
2. API → PostgreSQL (only the API and seed scripts connect; dev cluster
   uses trust auth on localhost — **never expose port 5433**).
3. Seed scripts → DB/assets (dev-only tooling, production-refusing).
4. Clients → static media (public read-only images; no user data).
