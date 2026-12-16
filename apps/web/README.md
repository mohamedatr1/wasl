# WASL — Seller & Administration Dashboards

Next.js (App Router) + TypeScript + Tailwind CSS dashboards for the WASL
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
at the repo root, dev-only): `admin@wasl.dz`, `seller@wasl.dz`,
`customer@wasl.dz`. The login page offers one-click email fill for these.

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

- Bearer JWT held **in memory only** (never persisted to web storage),
  `{ error: { code, message } }` envelope parsing
- All calls use `credentials: "include"`. The refresh token lives in the
  backend httpOnly `wasl_refresh` cookie (Path=/api/v1/auth, SameSite=Lax):
  on app load and on any 401 the client silently calls
  `POST /auth/refresh` (cookie only, empty body) once — single-flight — then
  retries the original request once. If refresh fails, the in-memory session
  is cleared and guards redirect to `/login`. A `refresh_token` returned in
  a response body is ignored. Logout calls `POST /auth/logout` (revokes the
  session, clears the cookie) and clears memory. Note the backend must send
  credentialed CORS (`Access-Control-Allow-Credentials: true` with an
  explicit origin, not `*`) for the browser to accept these responses.
- Pagination normalization for `{ items, total, page, limit }` (arrays and
  wrapper keys tolerated)
- `*_minor` money formatting to DA (`lib/format.ts`)

Security headers are set in `next.config.mjs` for all paths:
`X-Content-Type-Options: nosniff`, `Referrer-Policy:
strict-origin-when-cross-origin`, `X-Frame-Options: DENY`.

Where the contract leaves a verb/path ambiguous (seller approval, moderation,
refunds, delivery zones, settings), the UI tries the canonical REST spelling
first and falls back to equivalent status-patch endpoints, surfacing the final
API error if all fail. Product and store payloads mirror localized fields
(`title_en/fr/ar` plus nested `title: {en,fr,ar}`) to tolerate schema variants.
Media supports both pasted URLs and device uploads: `ImageUploadButton` / `api.uploadImage`
POST multipart images to `/api/v1/uploads/image` (stored under `/uploads`, used by the
product form and store branding).

Verified against the running backend (2026-12-16): login/`/auth/me`, seller &
admin analytics, products, payouts, users, sellers, categories (`names`
object), banners, collections, promotions (`discount_bps`, string title),
audit logs, delivery zones, settings, review moderation and admin payouts match
the shapes above. Browser sessions use the httpOnly `wasl_refresh` cookie with
an in-memory access token (silent refresh on load/401, none persisted to web
storage); credentialed CORS is enabled with explicit origins. Messages pages
consume the SSE stream (`/conversations/stream`) for live messages, typing and
read receipts. Product photos upload via `POST /uploads/image`; payouts have a
seller details form and an admin approve / mark-paid / reject lifecycle.

Functional-pass notes (code review): endpoint fallbacks via `firstSuccess`
only fall through on 404/405/not-found — 403/409/422/5xx/network errors
propagate to the UI. Product variants carry their backend `id` on patch and
blank variant SKUs are auto-generated (`<productsku>-V<n>`); product statuses
are restricted to `draft|published|moderation|suspended`. Order status
controls use the canonical statuses with a local mirror of the backend
transition table (`lib/orderStatus.ts`); refunds default to the remaining
refundable amount (`remaining_minor` / total − `refunded_total_minor` when
the backend returns them). Banner `position` was removed (not in
`BannerIn`/`banner_out`); `starts_at`/`ends_at` are prefilled in
datetime-local form so edits don't blank the schedule. The brands form
matches `BrandIn` (`name`/`slug`/`logo_url`/`is_active`); list reads
`/brands`, mutations target `/admin/brands`.

## Checks

```powershell
npm run typecheck   # tsc --noEmit
npm run build       # next build
npx playwright install chromium   # one-time, for the smoke test
npm run test:e2e    # Playwright: login renders, guards redirect
```

The authenticated Playwright test in `e2e/smoke.spec.ts` (demo seller sign-in →
`/seller`, session survives reload via the refresh cookie, nothing persisted
to web storage) runs when `WASL_DEMO_SELLER_PASSWORD` is set (see
`docs/DEMO_GUIDE.md`); otherwise it is skipped. The cross-browser dashboard
smoke for seller, admin and customer-onboarding journeys lives in
`scripts/dashboard_smoke.mjs` and runs in CI against the production build on
`http://localhost:3000` (same site as the API base URL so the `SameSite=Lax`
refresh cookie is sent on reloads).

Set `PLAYWRIGHT_BROWSERS_PATH=F:\market-app\.cache\ms-playwright` before
installing browsers if C: space is tight.
