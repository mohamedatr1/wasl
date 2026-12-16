"use client";

import { useEffect } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useAuth, dashboardForRole } from "@/lib/auth";
import { btnGhost, btnPrimary } from "@/components/ui";

/** Root: send each role to its dashboard; unauthenticated users to login. */
export default function HomePage() {
  const { user, loading, authError, logout, reloadMe } = useAuth();
  const router = useRouter();

  useEffect(() => {
    if (loading || authError) return;
    const dest = user ? dashboardForRole(user.role) : null;
    if (!user) router.replace("/login");
    else if (dest) router.replace(dest);
  }, [user, loading, authError, router]);

  if (loading) {
    return (
      <main className="flex min-h-screen items-center justify-center px-4" aria-busy="true">
        <div className="w-full max-w-xs space-y-3 text-center">
          <p className="font-display text-3xl font-bold text-forest">
            WASL
          </p>
          <div className="skeleton h-4 w-full" />
          <div className="skeleton h-4 w-2/3 mx-auto" />
          <p className="text-sm text-ink-soft">Loading…</p>
        </div>
      </main>
    );
  }

  if (authError) {
    return (
      <main className="mx-auto flex min-h-screen max-w-md flex-col items-center justify-center px-4 text-center">
        <p className="font-display text-3xl font-bold text-forest">
          WASL
        </p>
        <p className="mt-3 text-sm text-danger">{authError.message}</p>
        <div className="mt-4 flex gap-2">
          <button type="button" className={btnPrimary} onClick={() => void reloadMe()}>
            Retry
          </button>
          <button
            type="button"
            className={btnGhost}
            onClick={() => {
              void logout().then(() => router.replace("/login"));
            }}
          >
            Go to sign in
          </button>
        </div>
      </main>
    );
  }

  if (user && !dashboardForRole(user.role)) {
    return (
      <main className="mx-auto flex min-h-screen max-w-md flex-col items-center justify-center px-4 text-center">
        <p className="font-display text-3xl font-bold text-forest">
          WASL
        </p>
        <h1 className="mt-3 text-lg font-bold text-ink">Welcome, {user.name || user.email}</h1>
        <p className="mt-1 text-sm text-ink-soft">
          You are signed in as a <span className="capitalize">{user.role.replace(/_/g, " ")}</span>. This build
          provides the Seller and Administration dashboards; customer storefront pages are served by the
          storefront app.
        </p>
        <div className="mt-4 flex flex-wrap justify-center gap-2">
          <Link href="/become-seller" className={btnPrimary}>
            Start selling — create your store
          </Link>
          <Link href="/login" className={btnPrimary}>
            Sign in with a seller or admin account
          </Link>
        </div>
        <button
          type="button"
          className="mt-3 text-sm font-medium text-terra-dark hover:underline"
          onClick={() => {
            void logout().then(() => router.replace("/login"));
          }}
        >
          Sign out
        </button>
      </main>
    );
  }

  return null;
}
