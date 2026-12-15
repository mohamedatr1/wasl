"use client";

import { useState } from "react";
import { api, qs, toPage } from "@/lib/api";
import { formatDate, localized, pickNum, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Card, EmptyState, ErrorBanner, PageHeader, Pagination, TableSkeleton } from "@/components/ui";

function Stars({ rating }: { rating: number | undefined }) {
  if (rating === undefined) return <span className="text-ink-soft">—</span>;
  const full = Math.round(rating);
  return (
    <span aria-label={`${rating} out of 5 stars`} className="whitespace-nowrap text-terra">
      {"★".repeat(Math.max(0, Math.min(5, full)))}{" "}
      <span className="text-ink-soft">{"☆".repeat(Math.max(0, 5 - full))}</span>
      <span className="ml-1 text-xs font-medium text-ink-soft">{rating}/5</span>
    </span>
  );
}

export default function SellerReviewsPage() {
  const [page, setPage] = useState(1);
  const limit = 20;
  const { data, loading, error, reload } = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`/seller/reviews${qs({ page, limit })}`), page, limit),
    [page],
  );

  return (
    <div>
      <PageHeader
        title="Customer reviews"
        description="Reviews left on your store's products. Read-only for sellers — administration moderates content."
      />
      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={4} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Reviews unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No reviews yet" description="Customer reviews for your products will appear here." />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[680px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Rating</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Review</th>
                  <th scope="col" className="pb-2 font-semibold">Date</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((r, i) => {
                  const product = (r.product ?? {}) as AnyRecord;
                  return (
                    <tr key={i} className="border-b border-line/60 align-top last:border-0">
                      <td className="py-2.5 pr-3 font-medium text-ink">
                        {localized(product, "title") || localized(product, "name") ||
                          pickStr(r, ["product_title", "product_name"]) || "—"}
                      </td>
                      <td className="py-2.5 pr-3"><Stars rating={pickNum(r, ["rating", "stars", "score"])} /></td>
                      <td className="max-w-md py-2.5 pr-3 text-ink">
                        {truncate(pickStr(r, ["comment", "body", "text", "content"]), 220) || "—"}
                        <span className="block text-xs text-ink-soft">
                          {pickStr(r, ["author_name", "customer_name", "user_email"]) || ""}
                        </span>
                      </td>
                      <td className="py-2.5 whitespace-nowrap text-ink-soft">{formatDate(r.created_at)}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>
      {data && !error ? <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} /> : null}
    </div>
  );
}
