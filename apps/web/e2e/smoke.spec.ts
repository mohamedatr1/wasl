import { test, expect } from "@playwright/test";

test("login page renders with demo account shortcuts", async ({ page }) => {
  await page.goto("/login", { waitUntil: "domcontentloaded" });
  await expect(page.getByRole("heading", { name: "Sign in" })).toBeVisible();
  await expect(page.getByTestId("email")).toBeVisible();
  await expect(page.getByTestId("password")).toBeVisible();
  await expect(page.getByTestId("login-submit")).toBeVisible();

  // The shortcut button is server-rendered before hydration; retry the click
  // until React is live so the test does not race first-compile hydration.
  const demoButton = page.getByRole("button", { name: /Seller: seller@vorio\.dz/ });
  await expect(async () => {
    await demoButton.click();
    await expect(page.getByTestId("email")).toHaveValue("seller@vorio.dz", { timeout: 1_000 });
  }).toPass({ timeout: 20_000 });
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
