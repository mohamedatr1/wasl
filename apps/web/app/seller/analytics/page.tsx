"use client";

import { api } from "@/lib/api";
import { useAsync } from "@/lib/hooks";
import { AnalyticsView, BestSellersCard } from "@/components/AnalyticsView";
import { ErrorBanner, PageHeader, SkeletonCard, btnGhost } from "@/components/ui";

export default function SellerAnalyticsPage() {
  const { data, loading, error, reload } = useAsync(() => api.get<unknown>("/seller/analytics/summary"), []);

  return (
    <div>
      <PageHeader
        title="Sales analytics"
        description="Revenue, refunds and order status for your store. Revenue is net of completed refunds."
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
          <AnalyticsView data={data} variant="seller" detailed title="Store performance" />
          <BestSellersCard endpoint="/seller/products" />
        </>
      )}
    </div>
  );
}
