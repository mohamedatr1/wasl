"use client";

import { api } from "@/lib/api";
import { useAsync } from "@/lib/hooks";
import { AnalyticsView, BestSellersCard } from "@/components/AnalyticsView";
import { SeriesChart } from "@/components/SeriesChart";
import { InsightsWidgets } from "@/components/InsightsWidgets";
import { asRecord, pickNum } from "@/lib/format";
import { ErrorBanner, PageHeader, SkeletonCard } from "@/components/ui";

export default function AdminAnalyticsPage() {
  const { data, loading, error, reload } = useAsync(() => api.get<unknown>("/admin/analytics/summary"), []);

  return (
    <div>
      <PageHeader
        title="Operational analytics"
        description="Platform revenue and refunds, and how orders break down by status."
      />
      <div className="mb-5">
        <SeriesChart endpoint="/admin/analytics/series" title="Sales trend" />
      </div>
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
          <div className="mt-5">
            <InsightsWidgets
              variant="admin"
              revenueMinor={pickNum(asRecord(data), ["revenue_minor"])}
              ordersCount={pickNum(asRecord(data), ["orders_count"])}
            />
          </div>
          <BestSellersCard endpoint="/admin/products" showSeller />
        </>
      )}
    </div>
  );
}
