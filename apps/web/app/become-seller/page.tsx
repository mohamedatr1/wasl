"use client";

import { useEffect, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { api, ApiError } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import {
  Card,
  ErrorBanner,
  PageHeader,
  Spinner,
  btnPrimary,
  inputCls,
  labelCls,
} from "@/components/ui";

/**
 * Self-service seller onboarding: a signed-in customer creates their store.
 * The API upgrades the account to role=seller with a PENDING profile;
 * an admin approves it in Admin → Sellers before anything can be published.
 */
export default function BecomeSellerPage() {
  const { user, loading, reloadMe } = useAuth();
  const router = useRouter();
  const [storeName, setStoreName] = useState("");
  const [wilaya, setWilaya] = useState("");
  const [description, setDescription] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);

  useEffect(() => {
    if (loading) return;
    if (!user) router.replace("/login");
    else if (user.role === "seller") router.replace("/seller");
    else if (user.role === "admin" || user.role === "super_admin") router.replace("/admin");
  }, [loading, user, router]);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setSubmitting(true);
    setError(null);
    try {
      await api.put("/seller/store", {
        store_name: storeName.trim(),
        wilaya: wilaya.trim() || undefined,
        description: { en: description.trim() },
      });
      await reloadMe();
      router.push("/seller");
    } catch (err) {
      setError(err instanceof ApiError ? err : new ApiError("Could not create your store"));
    } finally {
      setSubmitting(false);
    }
  }

  if (loading || !user) {
    return (
      <div className="flex min-h-screen items-center justify-center">
        <Spinner label="Loading…" />
      </div>
    );
  }

  return (
    <main className="mx-auto max-w-xl px-4 py-10">
      <PageHeader
        title="Start selling on WASL"
        description="Create your store in under a minute. Your store starts in review — an admin approves it shortly, and you can already prepare products as drafts."
      />
      {error ? <ErrorBanner error={error} title="Could not create your store" /> : null}
      <Card className="p-5">
        <form onSubmit={onSubmit} className="space-y-4">
          <div>
            <label htmlFor="store-name" className={labelCls}>Store name</label>
            <input
              id="store-name"
              value={storeName}
              onChange={(e) => setStoreName(e.target.value)}
              className={inputCls}
              placeholder="e.g. DZ Tech Store"
              required
            />
          </div>
          <div>
            <label htmlFor="store-wilaya" className={labelCls}>Wilaya</label>
            <input
              id="store-wilaya"
              value={wilaya}
              onChange={(e) => setWilaya(e.target.value)}
              className={inputCls}
              placeholder="e.g. Alger"
            />
          </div>
          <div>
            <label htmlFor="store-desc" className={labelCls}>Description</label>
            <textarea
              id="store-desc"
              rows={3}
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              className={`${inputCls} autogrow`}
              placeholder="Tell customers what your store sells…"
            />
          </div>
          <button type="submit" className={btnPrimary} disabled={submitting || !storeName.trim()}>
            {submitting ? "Creating…" : "Create my store"}
          </button>
          <p className="text-xs text-ink-soft">
            By creating a store you accept the WASL terms of service. Payouts and product
            publishing unlock after admin approval.
          </p>
        </form>
      </Card>
    </main>
  );
}
