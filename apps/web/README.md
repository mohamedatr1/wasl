# VORIO — Seller & Administration Dashboards

Next.js (App Router) + TypeScript + Tailwind CSS dashboards for the VORIO
multi-vendor marketplace. All data comes from the live backend API — there is
no hardcoded analytics or demo data in any screen. When the API is down,
screens show an explicit “API unreachable” state with retry.

## Run

```powershell
cd F:\market-app\apps\web
$env:npm_config_cache = 'F:\market-app\.cache\npm'   # keep caches on F:
npm install
Copy-Item .env.example .env.local   # adjust NEXT_PUBLIC_API_BASE_URL if needed
npm run dev                          # http://localhost:3000
```

Environment:

| Variable | Default |
| --- | --- |
| `NEXT_PUBLIC_API_BASE_URL` | `http://localhost:8000/api/v1` |

Demo accounts (passwords are seeded by the backend — see `docs/DEMO_GUIDE.md`
at the repo root, dev-only): `admin@vorio.dz`, `seller@vorio.dz`,
`customer@vorio.dz`. The login page offers one-click email fill for these.

## Routes

- `/` — role redirector (seller → `/seller`, admin → `/admin`, guest → `/login`)
- `/login` — sign-in (`POST /auth/login`, then `GET /auth/me` for the role)
- `/seller/*` — seller + admin roles only:
  overview, products (list / new / edit with localized title & description
  `en/fr/ar`, category, brand, SKU, variants table with attributes,
  `price_minor` and stock, media-by-URL photos, publish status), orders
  (fulfillment status updates), analytics, promotions, reviews, payouts,
  store settings (`GET/PUT /seller/store`)
- `/admin/*` — admin + super-admin roles only:
  overview/analytics, users (suspend/reactivate, role change), sellers
  (approve/suspend), product moderation (approve/reject/suspend), categories,
  brands, banners, featured collections, promotions/campaigns, orders &
  shipments (status, tracking, refunds/returns), review moderation, delivery
  zones & fees, platform settings, audit log

Unauthenticated visits redirect to `/login?next=…`; wrong-role visits show a
403 panel. Sellers only ever call `/seller/*` endpoints — their data is scoped
by the backend.

## API client (`lib/api.ts`)

Typed `api.get/post/patch/put/delete` over `fetch` with:

- Bearer JWT from storage, `{ error: { code, message } }` envelope parsing
- One-shot refresh: on 401 it calls `POST /auth/refresh` with
  `{ refresh_token }` and retries the original request once
- Pagination normalization for `{ items, total, page, limit }` (arrays and
  wrapper keys tolerated)
- `*_minor` money formatting to DA (`lib/format.ts`)

> **Auth tradeoff (dev):** access + refresh tokens are kept in `localStorage`.
> TODO(security): move the refresh token to an httpOnly, Secure, SameSite
> cookie issued by the backend and keep only the short-lived access token in
> memory.

Where the contract leaves a verb/path ambiguous (seller approval, moderation,
refunds, delivery zones, settings), the UI tries the canonical REST spelling
first and falls back to equivalent status-patch endpoints, surfacing the final
API error if all fail. Product and store payloads mirror localized fields
(`title_en/fr/ar` plus nested `title: {en,fr,ar}`) to tolerate schema variants.
Media is URL-based because the contract has no binary upload endpoint.

Verified against the running backend (2026-12-15): login/`/auth/me`, seller &
admin analytics, products, payouts, users, sellers, categories (`names`
object), banners, collections, promotions (`discount_bps`, string title) and
audit-logs match the shapes above. Orders are also exposed at `GET /orders`
(used as fallback when `/seller/orders` or `/admin/orders` is absent), the
brand list at `GET /brands`, and variants carry `stock_quantity`. Delivery
zones/settings/review-moderation endpoints returned 404 at verification time;
those screens show an explicit unavailable state until the backend exposes
them.

## Checks

```powershell
npm run typecheck   # tsc --noEmit
npm run build       # next build
npx playwright install chromium   # one-time, for the smoke test
npm run test:e2e    # Playwright: login renders, guards redirect
```

Set `PLAYWRIGHT_BROWSERS_PATH=F:\market-app\.cache\ms-playwright` before
installing browsers if C: space is tight.
