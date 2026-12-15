"use client";

import { Suspense, useRef, useState, type FormEvent } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { useAuth, dashboardForRole } from "@/lib/auth";
import { ApiError } from "@/lib/api";
import { ErrorBanner, Wordmark, btnPrimary, inputCls, labelCls } from "@/components/ui";

const DEMO_ACCOUNTS = [
  { label: "Admin", email: "admin@vorio.dz" },
  { label: "Seller", email: "seller@vorio.dz" },
  { label: "Customer", email: "customer@vorio.dz" },
] as const;

// Demo shortcuts are a development convenience only — never in production builds.
const SHOW_DEMO_ACCOUNTS = process.env.NODE_ENV !== "production";

function safeNext(raw: string | null, fallback: string): string {
  if (raw && (raw.startsWith("/seller") || raw.startsWith("/admin"))) return raw;
  return fallback;
}

function LoginForm() {
  const { login } = useAuth();
  const router = useRouter();
  const params = useSearchParams();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const passwordRef = useRef<HTMLInputElement>(null);

  const hasNext = Boolean(params.get("next"));

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const user = await login(email.trim(), password);
      const dest = dashboardForRole(user.role);
      if (!dest) {
        setNotice(
          "You're signed in, but customer accounts don't have a dashboard here. Please sign in with a seller or administrator account.",
        );
        setPassword("");
        return;
      }
      router.replace(safeNext(params.get("next"), dest));
    } catch (err) {
      setError(err instanceof ApiError ? err : new ApiError("Sign-in failed"));
      setPassword("");
      passwordRef.current?.focus();
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <main className="flex min-h-screen">
      {/* Brand panel (large screens) */}
      <aside className="relative hidden w-[42%] flex-col justify-between overflow-hidden bg-forest-deep p-10 text-white lg:flex">
        <div
          aria-hidden
          className="pointer-events-none absolute -top-32 -right-32 h-96 w-96 rounded-full bg-terra/25 blur-3xl"
        />
        <div
          aria-hidden
          className="pointer-events-none absolute -bottom-40 -left-24 h-80 w-80 rounded-full bg-forest/60 blur-3xl"
        />
        <div className="relative">
          <Wordmark size="lg" light />
        </div>
        <div className="relative">
          <h2 className="text-4xl leading-tight font-bold tracking-tight">
            Good finds.
            <br />
            Better everyday.
          </h2>
          <p className="mt-3 max-w-sm text-[15px] leading-relaxed text-white/75">
            Manage your store, orders and payouts — or run the marketplace — from one calm, professional
            dashboard.
          </p>
          <ul className="mt-8 space-y-3 text-sm text-white/85">
            {[
              "Premium shopping experience for customers",
              "Fast, reliable operations for sellers",
              "Secure sign-in with role-based access",
            ].map((line) => (
              <li key={line} className="flex items-center gap-2.5">
                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#C9724A" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
                  <path d="M20 6 9 17l-5-5" />
                </svg>
                {line}
              </li>
            ))}
          </ul>
        </div>
        <p className="relative text-xs text-white/50">VORIO — a premium multi-vendor marketplace.</p>
      </aside>

      {/* Sign-in column */}
      <section className="flex flex-1 items-center justify-center px-4 py-10">
        <div className="w-full max-w-md">
          <div className="mb-6 text-center lg:hidden">
            <Wordmark size="lg" />
            <p className="mt-3 text-sm text-ink-soft">
              Seller &amp; administration dashboards — sign in with your marketplace account.
            </p>
          </div>

          <form
            onSubmit={onSubmit}
            className="rounded-2xl border border-line bg-white p-6 shadow-[0_2px_10px_rgba(38,34,29,0.05)]"
          >
            <h1 className="text-lg font-bold text-ink">Sign in</h1>
            <p className="mb-5 text-sm text-ink-soft">
              {hasNext
                ? "Sign in to continue to your dashboard."
                : "You'll be sent to the dashboard matching your role."}
            </p>

            {error ? (
              <div className="mb-4" id="login-error">
                <ErrorBanner error={error} />
              </div>
            ) : null}
            {notice ? (
              <p role="status" className="mb-4 rounded-lg bg-forest-soft px-3 py-2 text-sm text-forest-deep">
                {notice}
              </p>
            ) : null}

            <div className="space-y-4">
              <div>
                <label htmlFor="email" className={labelCls}>
                  Email
                </label>
                <input
                  id="email"
                  data-testid="email"
                  type="email"
                  autoComplete="username"
                  required
                  aria-invalid={error ? true : undefined}
                  aria-describedby={error ? "login-error" : undefined}
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  className={inputCls}
                  placeholder="you@vorio.dz"
                />
              </div>
              <div>
                <div className="flex items-baseline justify-between">
                  <label htmlFor="password" className={labelCls}>
                    Password
                  </label>
                  <a href="mailto:support@vorio.dz" className="text-xs font-medium text-terra-dark hover:underline">
                    Forgot password?
                  </a>
                </div>
                <div className="relative">
                  <input
                    ref={passwordRef}
                    id="password"
                    data-testid="password"
                    type={showPassword ? "text" : "password"}
                    autoComplete="current-password"
                    required
                    aria-invalid={error ? true : undefined}
                    aria-describedby={error ? "login-error" : undefined}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    className={`${inputCls} pr-16`}
                    placeholder="Your password"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPassword((v) => !v)}
                    aria-label={showPassword ? "Hide password" : "Show password"}
                    className="absolute top-1/2 right-2 -translate-y-1/2 rounded-md px-2 py-1 text-xs font-semibold text-ink-soft transition hover:text-forest"
                  >
                    {showPassword ? "Hide" : "Show"}
                  </button>
                </div>
                <p className="mt-1 text-xs text-ink-soft">Forgot it? Email support@vorio.dz and we'll help you back in.</p>
              </div>
            </div>

            <button type="submit" disabled={submitting} className={`${btnPrimary} mt-5 w-full`} data-testid="login-submit">
              {submitting ? "Signing in…" : "Sign in"}
            </button>

            {SHOW_DEMO_ACCOUNTS ? (
              <div className="mt-5 border-t border-line pt-4">
                <p className="mb-2 text-xs font-semibold tracking-wide text-ink-soft uppercase">
                  Demo accounts (development only)
                </p>
                <div className="flex flex-wrap gap-1.5">
                  {DEMO_ACCOUNTS.map((acct) => (
                    <button
                      key={acct.email}
                      type="button"
                      onClick={() => setEmail(acct.email)}
                      className="rounded-full border border-line bg-cream px-3 py-1.5 text-xs font-semibold text-ink transition hover:border-terra hover:text-terra-dark"
                      aria-label={`Fill email for ${acct.label}: ${acct.email}`}
                    >
                      {acct.label}: {acct.email}
                    </button>
                  ))}
                </div>
                <p className="mt-2 text-xs text-ink-soft">
                  Clicking an account fills the email only — enter its seeded password to sign in.
                </p>
              </div>
            ) : null}
          </form>

          <p className="mt-4 text-center text-xs text-ink-soft">
            Access is role-gated: sellers see only their own store data; administration requires an admin role.
          </p>
        </div>
      </section>
    </main>
  );
}

export default function LoginPage() {
  return (
    <Suspense
      fallback={
        <main className="flex min-h-screen items-center justify-center px-4">
          <div className="skeleton h-40 w-full max-w-md" aria-busy="true" />
        </main>
      }
    >
      <LoginForm />
    </Suspense>
  );
}
