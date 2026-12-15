"use client";

import { api } from "@/lib/api";
import { useAsync } from "@/lib/hooks";
import { AnalyticsView, BestSellersCard } from "@/components/AnalyticsView";
import { ErrorBanner, PageHeader, SkeletonCard, btnGhost } from "@/components/ui";

export default function AdminAnalyticsPage() {
  const { data, loading, error, reload } = useAsync(() => api.get<unknown>("/admin/analytics/summary"), []);

  return (
    <div>
      <PageHeader
        title="Operational analytics"
        description="Platform revenue and refunds, and how orders break down by status."
        actions={
          <button type="button" className={btnGhost} onClick={reload} disabled={loading}>
            Refresh
          </button>
        }
      />
      {loading ? (
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4" aria-busy="true">
          <SkeletonCard /><SkeletonCard /><SkeletonCard /><SkeletonCard />
          <SkeletonCard /><SkeletonCard /><SkeletonCard /><SkeletonCard />
        </div>
      ) : error ? (
        <ErrorBanner error={error} onRetry={reload} title="Analytics unavailable" />
      ) : (
        <>
          <AnalyticsView data={data} variant="admin" detailed title="Platform performance" />
          <BestSellersCard endpoint="/admin/products" showSeller />
        </>
      )}
    </div>
  );
}
