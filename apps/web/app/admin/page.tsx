"use client";

import Link from "next/link";
import { api, firstSuccess, qs, toPage } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { actionLabel, actorLabel, entityLabel, statusDotClass } from "@/lib/activity";
import { useAsync } from "@/lib/hooks";
import { useAuth } from "@/lib/auth";
import { AnalyticsView, BestSellersCard } from "@/components/AnalyticsView";
import { SeriesChart } from "@/components/SeriesChart";
import { Card, ErrorBanner, PageHeader, SkeletonCard, StatusBadge, btnGhost, tableCls, tableScrollCls } from "@/components/ui";
import { cn } from "@/components/cn";

function activityDot(action: string): string {
  if (/login|logout|auth/.test(action)) return "bg-[#5B7183]";
  if (/order|checkout|refund|return/.test(action)) return "bg-terra";
  return statusDotClass(action);
}

export default function AdminOverviewPage() {
  const { user } = useAuth();
  const analytics = useAsync(() => api.get<unknown>("/admin/analytics/summary"), []);
  const orders = useAsync(
    async () =>
      toPage<AnyRecord>(
        await firstSuccess([
          () => api.get<unknown>(`/admin/orders${qs({ page: 1, limit: 8 })}`),
          () => api.get<unknown>(`/orders${qs({ page: 1, limit: 8 })}`),
        ]),
        1,
        8,
      ),
    [],
  );
  const activity = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>("/admin/audit-logs?page=1&limit=8"), 1, 8).items,
    [],
  );

  const recent = orders.data?.items ?? [];
  const events = activity.data ?? [];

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
        <AnalyticsView data={analytics.data} variant="admin" breakdown={false} title="Platform at a glance" />
      )}

      <div className="mt-5 grid items-start gap-5 lg:grid-cols-3">
        <div className="lg:col-span-2">
          <SeriesChart endpoint="/admin/analytics/series" title="Sales trend" />
        </div>
        <Card className="p-4">
          <h3 className="text-sm font-bold text-ink">Recent activity</h3>
          <p className="mt-0.5 text-xs text-ink-soft">Latest administrative actions.</p>
          {activity.loading ? (
            <div className="mt-4 space-y-3" aria-busy="true">
              <div className="skeleton h-10 w-full" />
              <div className="skeleton h-10 w-full" />
              <div className="skeleton h-10 w-full" />
            </div>
          ) : activity.error ? (
            <p className="mt-4 text-sm text-ink-soft">Activity couldn't be loaded right now.</p>
          ) : events.length === 0 ? (
            <p className="mt-4 text-sm text-ink-soft">No activity recorded yet.</p>
          ) : (
            <ol className="relative mt-4 ml-1.5 space-y-4 border-l-2 border-line pl-5">
              {events.map((e, i) => {
                const rawAction = pickStr(e, ["action", "event", "operation"]);
                return (
                  <li key={String(e.id ?? i)} className="relative">
                    <span aria-hidden className={cn("absolute top-1 -left-[27px] h-2.5 w-2.5 rounded-full ring-2 ring-white", activityDot(rawAction))} />
                    <p className="text-sm text-ink">
                      <span className="font-medium">{actorLabel(e, user?.id ?? null)}</span>{" "}
                      <span className="text-ink-soft">{rawAction ? actionLabel(rawAction).toLowerCase() : "—"}</span>
                    </p>
                    <p className="text-xs text-ink-soft">
                      {entityLabel(e)} · {formatDate(e.created_at ?? e.timestamp)}
                    </p>
                  </li>
                );
              })}
            </ol>
          )}
        </Card>
      </div>

      <div className="mt-5 grid items-start gap-5 lg:grid-cols-3">
        <Card className="overflow-hidden lg:col-span-2">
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
            ) : recent.length === 0 ? (
              <p className="text-sm text-ink-soft">No orders have been placed yet.</p>
            ) : (
              <div className={tableScrollCls}>
                <table className={`${tableCls} md:min-w-[560px]`}>
                  <thead>
                    <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                      <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                      <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Date</th>
                      <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                      <th scope="col" className="pb-2 font-semibold text-right">Total</th>
                    </tr>
                  </thead>
                  <tbody>
                    {recent.map((o, i) => {
                      const id = idOf(o) || String(i);
                      return (
                        <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                          <td className="py-2.5 pr-3">
                            <Link href={`/admin/orders/${id}`} className="font-medium whitespace-nowrap text-forest hover:text-terra-dark hover:underline">
                              {pickStr(o, ["order_number", "number", "reference"]) || `#${id.slice(0, 8)}`}
                            </Link>
                          </td>
                          <td className="hidden py-2.5 pr-3 whitespace-nowrap text-ink-soft md:table-cell">{formatDate(o.created_at ?? o.placed_at)}</td>
                          <td className="py-2.5 pr-3">
                            <StatusBadge status={pickStr(o, ["fulfillment_status", "status"])} />
                          </td>
                          <td className="py-2.5 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                            {formatMoneyMinor(pickNum(o, ["total_minor", "grand_total_minor", "amount_minor"]))}
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </Card>
        <BestSellersCard endpoint="/admin/products" showSeller compact />
      </div>
    </div>
  );
}
