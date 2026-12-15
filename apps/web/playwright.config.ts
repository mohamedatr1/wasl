import { defineConfig } from "@playwright/test";

const PORT = 3100;
// Set PLAYWRIGHT_BASE_URL to reuse an already-running dev server (Next only
// allows one dev server per directory); otherwise Playwright starts its own.
const BASE_URL = process.env.PLAYWRIGHT_BASE_URL ?? `http://localhost:${PORT}`;

export default defineConfig({
  testDir: "./e2e",
  // Generous budgets: this shared dev box is heavily memory/CPU contended,
  // and first-load hydration can take minutes (see diag notes in README).
  timeout: 300_000,
  expect: { timeout: 120_000 },
  reporter: "list",
  use: {
    baseURL: BASE_URL,
  },
  webServer: {
    command: `npm run dev -- --port ${PORT} --hostname localhost`,
    url: `${BASE_URL}/login`,
    reuseExistingServer: !process.env.CI,
    timeout: 300_000,
  },
});
