"use client";

import { Suspense, useState, type FormEvent } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { useAuth, dashboardForRole } from "@/lib/auth";
import { ApiError } from "@/lib/api";
import { ErrorBanner, btnPrimary, inputCls, labelCls } from "@/components/ui";

const DEMO_ACCOUNTS = [
  { label: "Admin", email: "admin@vorio.dz" },
  { label: "Seller", email: "seller@vorio.dz" },
  { label: "Customer", email: "customer@vorio.dz" },
] as const;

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
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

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
          `Signed in as ${user.email} (role: ${user.role}). Customer accounts have no dashboard in this app — sign in with a seller or admin account.`,
        );
        return;
      }
      router.replace(safeNext(params.get("next"), dest));
    } catch (err) {
      setError(err instanceof ApiError ? err : new ApiError("Sign-in failed"));
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <main className="flex min-h-screen items-center justify-center px-4 py-10">
      <div className="w-full max-w-md">
        <div className="mb-6 text-center">
          <p className="font-display text-4xl font-bold tracking-tight text-forest">
            VORIO<span className="text-terra">.</span>
          </p>
          <p className="mt-2 text-sm text-ink-soft">
            Seller &amp; Administration dashboards — sign in with your marketplace account.
          </p>
        </div>

        <form
          onSubmit={onSubmit}
          className="rounded-2xl border border-line bg-white p-6 shadow-[0_2px_10px_rgba(38,34,29,0.05)]"
        >
          <h1 className="text-lg font-bold text-ink">Sign in</h1>
          <p className="mb-5 text-sm text-ink-soft">You’ll be sent to the dashboard matching your role.</p>

          {error ? (
            <div className="mb-4">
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
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className={inputCls}
                placeholder="you@vorio.dz"
              />
            </div>
            <div>
              <label htmlFor="password" className={labelCls}>
                Password
              </label>
              <input
                id="password"
                data-testid="password"
                type="password"
                autoComplete="current-password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className={inputCls}
                placeholder="••••••••"
              />
            </div>
          </div>

          <button type="submit" disabled={submitting} className={`${btnPrimary} mt-5 w-full`} data-testid="login-submit">
            {submitting ? "Signing in…" : "Sign in"}
          </button>

          <div className="mt-5 border-t border-line pt-4">
            <p className="mb-2 text-xs font-semibold tracking-wide text-ink-soft uppercase">
              Demo accounts (dev only — passwords in docs/DEMO_GUIDE.md)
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
              Clicking an account fills the email only — enter the seeded password from the demo guide.
            </p>
          </div>
        </form>

        <p className="mt-4 text-center text-xs text-ink-soft">
          Access is role-gated: sellers see only their own store data; administration requires an admin role.
        </p>
      </div>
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
