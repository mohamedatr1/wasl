"use client";

import Link from "next/link";
import { api, firstSuccess, qs, toPage } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { AnalyticsView } from "@/components/AnalyticsView";
import { Card, EmptyState, ErrorBanner, PageHeader, SkeletonCard, StatusBadge, btnPrimary, tableCls, tableScrollCls } from "@/components/ui";

export default function SellerOverviewPage() {
  const analytics = useAsync(() => api.get<unknown>("/seller/analytics/summary"), []);
  const orders = useAsync(
    async () =>
      toPage<AnyRecord>(
        await firstSuccess([
          () => api.get<unknown>(`/seller/orders${qs({ page: 1, limit: 5 })}`),
          () => api.get<unknown>(`/orders${qs({ page: 1, limit: 5 })}`),
        ]),
        1,
        5,
      ),
    [],
  );

  return (
    <div>
      <PageHeader
        title="Store overview"
        description="Your store's orders, revenue and catalog at a glance."
        actions={
          <Link href="/seller/products/new" className={btnPrimary}>
            + New product
          </Link>
        }
      />

      {analytics.loading ? (
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4" aria-busy="true">
          <SkeletonCard /><SkeletonCard /><SkeletonCard /><SkeletonCard />
        </div>
      ) : analytics.error ? (
        <ErrorBanner error={analytics.error} onRetry={analytics.reload} title="Analytics unavailable" />
      ) : (
        <AnalyticsView data={analytics.data} variant="seller" title="Your store at a glance" />
      )}

      <Card className="mt-6 overflow-hidden">
        <div className="flex items-center justify-between border-b border-line px-4 py-3">
          <h2 className="text-sm font-bold text-ink">Latest orders</h2>
          <Link href="/seller/orders" className="text-sm font-semibold text-forest hover:text-terra-dark">
            View all orders →
          </Link>
        </div>
        <div className="p-4">
          {orders.loading ? (
            <div className="space-y-2" aria-busy="true">
              <div className="skeleton h-9 w-full" />
              <div className="skeleton h-9 w-full" />
              <div className="skeleton h-9 w-full" />
            </div>
          ) : orders.error ? (
            <ErrorBanner error={orders.error} onRetry={orders.reload} title="Orders unavailable" />
          ) : (orders.data?.items ?? []).length === 0 ? (
            <EmptyState title="No orders yet" description="New orders for your store will appear here and under Orders." />
          ) : (
            <div className={tableScrollCls}>
              <table className={`${tableCls} min-w-[560px]`}>
                <thead>
                  <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                    <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Date</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                    <th scope="col" className="pb-2 font-semibold text-right">Total</th>
                  </tr>
                </thead>
                <tbody>
                  {(orders.data?.items ?? []).map((o, i) => (
                    <tr key={idOf(o) || i} className="border-b border-line/60 last:border-0">
                      <td className="py-2.5 pr-3 font-medium text-ink">
                        {pickStr(o, ["order_number", "number", "reference"]) || `#${idOf(o).slice(0, 8)}`}
                      </td>
                      <td className="py-2.5 pr-3 text-ink-soft">{formatDate(o.created_at ?? o.placed_at)}</td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pickStr(o, ["fulfillment_status", "status"])} />
                      </td>
                      <td className="py-2.5 text-right font-semibold text-ink tabular-nums">
                        {formatMoneyMinor(pickNum(o, ["total_minor", "grand_total_minor", "amount_minor"]))}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </Card>
    </div>
  );
}
