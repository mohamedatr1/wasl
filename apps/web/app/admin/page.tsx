"use client";

import Link from "next/link";
import { api, firstSuccess, qs, toPage } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { AnalyticsView } from "@/components/AnalyticsView";
import { Card, ErrorBanner, PageHeader, SkeletonCard, StatusBadge, btnGhost, tableCls, tableScrollCls } from "@/components/ui";

export default function AdminOverviewPage() {
  const analytics = useAsync(() => api.get<unknown>("/admin/analytics/summary"), []);
  const orders = useAsync(
    async () =>
      toPage<AnyRecord>(
        await firstSuccess([
          () => api.get<unknown>(`/admin/orders${qs({ page: 1, limit: 5 })}`),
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
        title="Platform overview"
        description="Marketplace orders, revenue and catalog activity at a glance."
        actions={
          <Link href="/admin/analytics" className={btnGhost}>
            Full analytics →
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
        <AnalyticsView data={analytics.data} variant="admin" title="Platform at a glance" />
      )}

      <Card className="mt-6 overflow-hidden">
        <div className="flex items-center justify-between border-b border-line px-4 py-3">
          <h2 className="text-sm font-bold text-ink">Latest orders</h2>
          <Link href="/admin/orders" className="text-sm font-semibold text-forest hover:text-terra-dark">
            Orders &amp; shipments →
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
            <p className="text-sm text-ink-soft">No orders have been placed yet.</p>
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
