# WASL — Threat Model (STRIDE, demo-scope)

Assets: user credentials & sessions, seller catalogue integrity, order/
payment state (COD/sandbox), coupons, stock counts, audit trail, demo
seed tooling, catalogue photography, uploaded media.

Status refreshed against the implementation on **2026-12-16**.

| Threat | Vector | Mitigation in place | Residual risk |
|---|---|---|---|
| Spoofing | Credential stuffing / brute force against `/login`; stolen refresh token | argon2id hashing; dummy-hash timing equalisation for unknown emails; token-bucket rate limiting in `RateLimitMiddleware` — global per-IP, stricter per-IP on `/auth/*`, and per-account buckets on login/register/password-reset (429 + `Retry-After`); Redis-shared counters when `REDIS_URL` is set; refresh tokens hashed at rest, single-use rotation with reuse detection (revokes session family); web access token in memory only + refresh token in httpOnly `SameSite=Lax` (Secure in production) cookie, ignored if echoed in bodies; mobile tokens in OS secure storage | No persistent account lockout or CAPTCHA; per-account buckets are per-process unless `REDIS_URL` is set. Set `REDIS_URL`, tighten limits and add edge WAF / MFA for admins before production |
| Tampering | Price/stock edits by non-owner sellers; coupon abuse (reuse beyond limit, below min-order) | Role + ownership checks; coupon window/limit/min/seller/first-order validation server-side; DB check constraints; idempotent checkout | Race conditions need the DB transaction discipline already used at checkout — keep reviewing new handlers |
| Tampering (seed) | Running `reset_demo.py` against production | `--confirm-dev-reset` required; production env/URL refusal; deletes demo rows only | Operator error with a misnamed dev DB — mitigated by localhost/prod-hint checks, not eliminated |
| Repudiation | Seller denies order/price change | Order/item snapshots, inventory movements, audit logs (incl. `auth.login`, `auth.refresh_reuse_detected`, password/account events), request IDs | COD cash handling itself is offline/out of scope |
| Information disclosure | IDOR on orders/addresses/conversations/payouts; verbose errors | Per-user/ownership filtering in handlers; admin conversation modulation does not alter participants' read receipts; structured error envelope | Enumerable IDs (integer PKs) — authorisation, not obscurity, is the control; verify every new route |
| Information disclosure | Web token theft via XSS | Access JWT never persisted (memory only); refresh token httpOnly + `SameSite=Lax` (+ Secure over HTTPS), Path-scoped to `/api/v1/auth`; only a UI preference in localStorage; server-side token revocation on logout/password change | No Content-Security-Policy on the dashboards yet — add one before launch; any XSS can still act with the in-memory token while the tab is open |
| Information disclosure | Secrets in repo | `.env` ignored; `.env.example` placeholders only; `JWT_SECRET` auto-generated locally / required strong in production (fail-closed); Stripe webhook HMAC verified | Rotate secrets per environment; never commit `.env` |
| Information disclosure | Malicious uploaded file / stored XSS via uploads | Upload API requires auth; role-gated kinds; magic-byte sniffing (JPEG/PNG/WebP/GIF only); 5 MB cap; UUID filenames written atomically; served with `nosniff` | Images are not re-encoded or AV-scanned; serve from a separate/CDN origin or CSP sandbox before opening uploads widely |
| Denial of service | Expensive search/filter queries; huge request bodies; login floods | Rate limiting (global per-IP + auth per-IP/account buckets; Redis optional for multi-worker); 1 MB JSON body cap (5 MB upload exception); pagination and result caps on catalogue/search; short-TTL caches with explicit invalidation | No WAF/edge DDoS protection in the dev stack; add at the edge in production |
| Elevation of privilege | Customer calling seller/admin endpoints | Role gates on `/seller/*` and `/admin/*`; role stored server-side, user record re-checked against DB on each request; admin-only payouts/settings/audit; seller onboarding creates a `pending` store until admin approval | New routes must default to authenticated + authorised |
| Supply chain | Compromised dependencies / typosquatted packages | Pinned versions in `services/api/requirements.txt`, `apps/mobile/pubspec.lock`, `apps/web/package-lock.json`; CI runs tests/builds on every push | Pin + hash in production; review upgrades |
| Media integrity | Hot-linked or replaced product photos | Manifest pins source URL + provider per photo; validator hashes detail files and rejects duplicates | Manifest is a demo control, not a CDN integrity guarantee |

## Trust boundaries

1. Internet → API (JWT/CORS/validation/rate limits here).
2. Internet → Web dashboards (httpOnly refresh cookie + in-memory access token; Next.js security headers).
3. API → PostgreSQL (only the API and seed scripts connect; dev cluster
   uses trust auth on localhost — **never expose port 5433**).
4. Seed scripts → DB/assets (dev-only tooling, production-refusing).
5. Clients → static media (public read-only images from `/assets` and user
   uploads from `/uploads`; no user data).
