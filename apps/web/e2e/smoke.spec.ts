import { test, expect } from "@playwright/test";

test("login page renders; demo shortcuts appear in development only", async ({ page }) => {
  await page.goto("/login", { waitUntil: "domcontentloaded" });
  await expect(page.getByRole("heading", { name: "Sign in" })).toBeVisible();
  await expect(page.getByTestId("email")).toBeVisible();
  await expect(page.getByTestId("password")).toBeVisible();
  await expect(page.getByTestId("login-submit")).toBeVisible();

  // Demo account shortcuts are a development convenience and are hidden in
  // production builds. In dev, the shortcut button is server-rendered before
  // hydration; retry the click until React is live so the test does not race
  // first-compile hydration.
  const demoButton = page.getByRole("button", { name: /Seller: seller@wasl\.dz/ });
  const demoVisible = await demoButton
    .waitFor({ state: "visible", timeout: 5_000 })
    .then(() => true)
    .catch(() => false);
  if (!demoVisible) {
    // Production build: shortcuts must be absent entirely.
    await expect(page.getByText(/Demo accounts/)).toHaveCount(0);
    return;
  }
  await expect(async () => {
    await demoButton.click();
    await expect(page.getByTestId("email")).toHaveValue("seller@wasl.dz", { timeout: 1_000 });
  }).toPass({ timeout: 120_000 });
});

test("seller dashboard guard redirects unauthenticated users to login", async ({ page }) => {
  await page.goto("/seller", { waitUntil: "domcontentloaded" });
  await expect(page).toHaveURL(/\/login\?next=%2Fseller/);
  await expect(page.getByRole("heading", { name: "Sign in" })).toBeVisible();
});

test("admin dashboard guard redirects unauthenticated users to login", async ({ page }) => {
  await page.goto("/admin", { waitUntil: "domcontentloaded" });
  await expect(page).toHaveURL(/\/login\?next=%2Fadmin/);
  await expect(page.getByRole("heading", { name: "Sign in" })).toBeVisible();
});

// Authenticated smoke: runs only when WASL_DEMO_SELLER_PASSWORD is set (see
// docs/DEMO_GUIDE.md) against a backend exposing the httpOnly refresh cookie.
// Verifies real sign-in routing, that no tokens are persisted to web storage,
// and that a reload restores the session via silent cookie refresh.
test("demo seller signs in, reaches /seller, and session survives reload", async ({ page }) => {
  const password = process.env.WASL_DEMO_SELLER_PASSWORD;
  test.skip(!password, "WASL_DEMO_SELLER_PASSWORD not set — skipping authenticated smoke");

  const email = process.env.WASL_DEMO_SELLER_EMAIL ?? "seller@wasl.dz";
  await page.goto("/login", { waitUntil: "domcontentloaded" });
  await page.getByTestId("email").fill(email);
  await page.getByTestId("password").fill(password as string);
  await page.getByTestId("login-submit").click();

  await expect(page).toHaveURL(/\/seller$/, { timeout: 20_000 });
  await expect(page.getByRole("heading", { name: "Store overview" })).toBeVisible();

  const stored = await page.evaluate(() => ({
    local: Object.keys(window.localStorage),
    session: Object.keys(window.sessionStorage),
  }));
  expect(stored.local).toEqual([]);
  expect(stored.session).toEqual([]);

  await page.reload({ waitUntil: "domcontentloaded" });
  await expect(page).toHaveURL(/\/seller$/);
  await expect(page.getByRole("heading", { name: "Store overview" })).toBeVisible();
});
