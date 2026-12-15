"use client";

import { useEffect, type ReactNode } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useAuth } from "@/lib/auth";
import { ErrorBanner, btnPrimary, btnGhost } from "./ui";

/**
 * Client-side role gate. Unauthenticated -> /login?next=<path>.
 * Wrong role -> forbidden panel (never silently shows another role's data).
 */
export function RoleGate({
  allow,
  children,
}: {
  allow: string[];
  children: ReactNode;
}) {
  const { user, loading, authError, reloadMe, logout } = useAuth();
  const pathname = usePathname() ?? "/";
  const router = useRouter();

  useEffect(() => {
    if (!loading && !user && !authError) {
      const next = encodeURIComponent(pathname);
      router.replace(`/login?next=${next}`);
    }
  }, [loading, user, authError, pathname, router]);

  if (loading) {
    return (
      <div className="flex min-h-[50vh] items-center justify-center px-4" aria-busy="true">
        <div className="w-full max-w-sm space-y-3">
          <div className="skeleton h-6 w-40" />
          <div className="skeleton h-24 w-full" />
          <div className="skeleton h-24 w-full" />
          <p className="text-center text-sm text-ink-soft">Checking your session…</p>
        </div>
      </div>
    );
  }

  if (!user && authError) {
    return (
      <div className="mx-auto max-w-lg px-4 py-16">
        <ErrorBanner
          error={authError}
          onRetry={() => void reloadMe()}
          title="Could not verify your session"
        />
        <div className="mt-4 flex gap-2">
          <button
            type="button"
            className={btnGhost}
            onClick={() => {
              void logout();
            }}
          >
            Sign out and use another account
          </button>
        </div>
      </div>
    );
  }

  if (!user) return null;

  if (!allow.includes(user.role)) {
    return (
      <div className="mx-auto max-w-lg px-4 py-16">
        <div className="rounded-xl border border-line bg-white p-6 text-center shadow-sm">
          <p className="font-display text-4xl text-terra" aria-hidden>
            403
          </p>
          <h1 className="mt-2 text-lg font-bold text-ink">Access forbidden</h1>
          <p className="mt-1 text-sm text-ink-soft">
            Your account (<span className="font-medium text-ink">{user.email || user.role}</span>, role{" "}
            <span className="font-medium text-ink capitalize">{user.role.replace(/_/g, " ")}</span>) cannot open
            this dashboard. Dashboards are restricted by role.
          </p>
          <div className="mt-5 flex flex-wrap justify-center gap-2">
            {user.role === "seller" ? (
              <Link href="/seller" className={btnPrimary}>
                Go to Seller Dashboard
              </Link>
            ) : null}
            {user.role === "admin" || user.role === "super_admin" ? (
              <Link href="/admin" className={btnPrimary}>
                Go to Administration
              </Link>
            ) : null}
            <button
              type="button"
              className={btnGhost}
              onClick={() => {
                void logout().then(() => router.replace("/login"));
              }}
            >
              Sign out &amp; switch account
            </button>
          </div>
        </div>
      </div>
    );
  }

  return <>{children}</>;
}
