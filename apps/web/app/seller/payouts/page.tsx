"use client";

import { useState } from "react";
import { api, qs, toPage } from "@/lib/api";
import { asRecord, formatDate, formatMoneyMinor, idOf, pickNum, pickStr, prettifyKey, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Card, EmptyState, ErrorBanner, PageHeader, Pagination, StatCard, StatusBadge, TableSkeleton, tableCls, tableScrollCls } from "@/components/ui";

const SUMMARY_MONEY_KEYS = [
  "total_paid_minor",
  "paid_minor",
  "pending_minor",
  "available_minor",
  "balance_minor",
  "total_earnings_minor",
];

export default function SellerPayoutsPage() {
  const [page, setPage] = useState(1);
  const limit = 20;
  const [rawSummary, setRawSummary] = useState<AnyRecord | null>(null);

  const { data, loading, error, reload } = useAsync(async () => {
    const payload = await api.get<unknown>(`/seller/payouts${qs({ page, limit })}`);
    const rec = asRecord(payload);
    // If the endpoint returns summary figures alongside the list, surface them.
    const summarySrc = rec.summary && typeof rec.summary === "object" ? (rec.summary as AnyRecord) : rec;
    if (page === 1) setRawSummary(summarySrc);
    return toPage<AnyRecord>(payload, page, limit);
  }, [page]);

  const summaryCards = SUMMARY_MONEY_KEYS.map((k) => {
    const v = rawSummary ? pickNum(rawSummary, [k]) : undefined;
    return v !== undefined ? { key: k, value: v } : null;
  }).filter((x): x is { key: string; value: number } => x !== null);

  return (
    <div>
      <PageHeader
        title="Payouts"
        description="Settlements for your store's sales, paid out as delivered orders settle."
      />

      {summaryCards.length > 0 ? (
        <div className="mb-5 grid grid-cols-2 gap-3 lg:grid-cols-4">
          {summaryCards.map((c) => (
            <StatCard key={c.key} label={prettifyKey(c.key)} value={formatMoneyMinor(c.value)} />
          ))}
        </div>
      ) : null}

      {loading ? (
        <Card className="p-4">
          <TableSkeleton rows={6} cols={5} />
        </Card>
      ) : error ? (
        <Card className="p-4">
          <ErrorBanner error={error} onRetry={reload} title="Payouts unavailable" />
        </Card>
      ) : (data?.items ?? []).length === 0 ? (
        <EmptyState
          title="No payouts yet"
          description="Payouts are issued after delivered orders settle. Completed settlements will be listed here."
        />
      ) : (
        <Card className="p-4">
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[720px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Payout</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Period</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Method</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Amount</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((p, i) => (
                  <tr key={idOf(p) || i} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                    <td className="py-2.5 pr-3 font-medium whitespace-nowrap text-ink">
                      {pickStr(p, ["reference", "code", "payout_number"]) || `#${idOf(p).slice(0, 8)}`}
                      <span className="block text-xs font-normal text-ink-soft">{formatDate(p.created_at ?? p.paid_at)}</span>
                    </td>
                    <td className="hidden py-2.5 pr-3 whitespace-nowrap text-ink-soft md:table-cell">
                      {formatDate(p.period_start ?? p.starts_at)}
                      {p.period_end || p.ends_at ? ` → ${formatDate(p.period_end ?? p.ends_at)}` : ""}
                    </td>
                    <td className="hidden py-2.5 pr-3 text-ink md:table-cell">{pickStr(p, ["method", "provider", "destination"]) || "—"}</td>
                    <td className="py-2.5 pr-3"><StatusBadge status={pickStr(p, ["status", "state"])} /></td>
                    <td className="py-2.5 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                      {formatMoneyMinor(pickNum(p, ["amount_minor", "total_minor", "net_minor", "gross_minor"]))}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </Card>
      )}
      {data && !error ? <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} /> : null}
    </div>
  );
}
