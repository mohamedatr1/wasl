// Dashboard smoke + visual capture for the WASL web dashboards.
// Logs in as seller / admin / customer against a running API and web server,
// navigates through the sidebar (client-side, like a real operator), and
// asserts the Part 6 screens render without page errors.
// Usage: node scripts/dashboard_smoke.mjs
//   WASL_WEB_URL=http://localhost:3000  DASHBOARD_SHOTS_DIR=optional output dir
import path from "node:path";
import fs from "node:fs";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const webDir = path.join(repoRoot, "apps", "web");
const require = createRequire(path.join(webDir, "package.json"));
const { chromium } = require("@playwright/test");

const WEB = (process.env.WASL_WEB_URL || "http://localhost:3000").replace(/\/$/, "");
const SHOTS = process.env.DASHBOARD_SHOTS_DIR || "";
if (SHOTS) fs.mkdirSync(SHOTS, { recursive: true });

const fails = [];
function check(name, cond, extra = "") {
  console.log((cond ? "PASS " : "FAIL ") + name + (extra ? ` | ${extra}` : ""));
  if (!cond) fails.push(name);
}

const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 } });
const page = await ctx.newPage();
const pageErrors = [];
page.on("pageerror", (e) => pageErrors.push(String(e).slice(0, 200)));

async function shot(name) {
  if (!SHOTS) return;
  await page.screenshot({ path: path.join(SHOTS, `${name}.png`) });
}

async function login(email, password) {
  pageErrors.length = 0;
  await ctx.clearCookies();
  await page.goto(`${WEB}/login`, { waitUntil: "load" });
  await page.getByTestId("email").waitFor({ state: "visible", timeout: 60000 });
  await page.getByTestId("email").fill(email);
  await page.getByTestId("password").fill(password);
  await page.getByTestId("login-submit").click();
  // Wait until either the guard leaves /login (seller/admin redirect after
  // the API round-trip) or the customer-role notice appears (customers have
  // no dashboard; they continue to /become-seller).
  await Promise.race([
    page
      .waitForFunction(() => !window.location.pathname.startsWith("/login"), null, { timeout: 45000 })
      .catch(() => {}),
    page.locator('[role="status"]').first().waitFor({ state: "visible", timeout: 45000 }).catch(() => {}),
  ]);
  await page.waitForTimeout(1000);
}

/** Navigate via a sidebar link (client-side) and wait for the page heading. */
async function openNav(linkName, urlPart, expectedText, name) {
  pageErrors.length = 0;
  const link = page.getByRole("link", { name: linkName, exact: false }).first();
  await link.waitFor({ state: "visible", timeout: 30000 });
  await link.click();
  await page
    .waitForFunction((part) => window.location.pathname.includes(part), urlPart, { timeout: 30000 })
    .catch(() => {});
  await page
    .getByText(expectedText, { exact: false })
    .first()
    .waitFor({ state: "visible", timeout: 30000 })
    .catch(() => {});
  await page.waitForTimeout(600);
  const body = (await page.locator("body").innerText().catch(() => "")) || "";
  // Headings use CSS `uppercase`, so compare case-insensitively.
  check(
    `${name} renders "${expectedText}"`,
    body.toUpperCase().includes(expectedText.toUpperCase()),
    page.url(),
  );
  check(`${name} has no page errors`, pageErrors.length === 0, pageErrors.join("; "));
  await shot(name);
}

try {
  // --- Seller ---
  await login("seller@wasl.dz", "Seller123!");
  check("seller login reaches dashboard", page.url().includes("/seller"), page.url());
  await openNav("New product", "/seller/products/new", "Photos", "seller-new-product");
  const uploadVisible = await page
    .getByRole("button", { name: "Upload photo" })
    .first()
    .isVisible()
    .catch(() => false);
  check("product form has Upload photo button", uploadVisible);
  await openNav("Messages", "/seller/messages", "Messages", "seller-messages");
  await openNav("Payouts", "/seller/payouts", "Payout details", "seller-payouts");
  await openNav("Store settings", "/seller/store", "Branding", "seller-store");

  // --- Admin ---
  await login("admin@wasl.dz", "Admin123!");
  check("admin login reaches dashboard", page.url().includes("/admin"), page.url());
  await openNav("Payouts", "/admin/payouts", "Payouts", "admin-payouts");
  await openNav("Platform settings", "/admin/settings", "Platform settings", "admin-settings");
  await openNav("Messages", "/admin/messages", "Messages", "admin-messages");

  // --- Customer (no dashboard by design; onboarding page is the web journey) ---
  await login("customer@wasl.dz", "Customer123!");
  const loginBody = (await page.locator("body").innerText().catch(() => "")) || "";
  check(
    "customer sign-in shows the role notice (no dashboard for customers)",
    loginBody.includes("customer accounts don't have a dashboard"),
    page.url(),
  );
  pageErrors.length = 0;
  await page.goto(`${WEB}/become-seller`, { waitUntil: "load" });
  await page
    .getByText("Start selling on WASL", { exact: false })
    .first()
    .waitFor({ state: "visible", timeout: 30000 })
    .catch(() => {});
  const body = (await page.locator("body").innerText().catch(() => "")) || "";
  check('become-seller renders "Start selling on WASL"', body.includes("Start selling on WASL"), page.url());
  check("become-seller has no page errors", pageErrors.length === 0, pageErrors.join("; "));
  await shot("become-seller");
} catch (err) {
  check("dashboard smoke ran without exceptions", false, String(err).slice(0, 300));
} finally {
  await browser.close();
}

console.log();
if (fails.length) {
  console.log(`${fails.length} FAILED: ${fails.join(", ")}`);
  process.exit(1);
}
console.log("RESULT: ALL PASS (dashboard smoke)");
