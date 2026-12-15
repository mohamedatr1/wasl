"use client";

import { useState } from "react";
import { api, qs, toPage } from "@/lib/api";
import { formatDate, localized, pickNum, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import Link from "next/link";
import { Card, EmptyState, ErrorBanner, Modal, PageHeader, Pagination, Stars, TableSkeleton, tableCls, tableScrollCls } from "@/components/ui";

export default function SellerReviewsPage() {
  const [page, setPage] = useState(1);
  const [selected, setSelected] = useState<AnyRecord | null>(null);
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
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[680px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Rating</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Review</th>
                  <th scope="col" className="hidden pb-2 font-semibold md:table-cell">Date</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((r, i) => {
                  const product = (r.product ?? {}) as AnyRecord;
                  return (
                    <tr key={i} className="border-b border-line/60 align-top last:border-0">
                      <td className="py-2.5 pr-3 font-medium text-ink">
                        <button
                          type="button"
                          onClick={() => setSelected(r)}
                          className="text-left hover:text-forest hover:underline"
                          aria-label="View review"
                        >
                          {localized(product, "title") || localized(product, "name") ||
                            pickStr(r, ["product_title", "product_name"]) || "—"}
                        </button>
                      </td>
                      <td className="py-2.5 pr-3"><Stars rating={pickNum(r, ["rating", "stars", "score"])} /></td>
                      <td className="max-w-md py-2.5 pr-3 text-ink">
                        <span title={pickStr(r, ["comment", "body", "text", "content"]) || undefined}>
                          {truncate(pickStr(r, ["comment", "body", "text", "content"]), 220) || "—"}
                        </span>
                        <span className="block text-xs text-ink-soft">
                          {pickStr(r, ["author_name", "customer_name", "user_email"]) || ""}
                        </span>
                      </td>
                      <td className="hidden py-2.5 whitespace-nowrap text-ink-soft md:table-cell">{formatDate(r.created_at)}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>
      {data && !error ? <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} /> : null}

      <Modal open={selected !== null} title="Review" onClose={() => setSelected(null)}>
        {selected ? (
          <div className="space-y-4">
            <div>
              <p className="font-semibold text-ink">
                {localized((selected.product ?? {}) as AnyRecord, "title") ||
                  localized((selected.product ?? {}) as AnyRecord, "name") ||
                  pickStr(selected, ["product_title", "product_name"]) ||
                  "Product"}
              </p>
              <p className="mt-0.5 text-xs text-ink-soft">
                {pickStr(selected, ["author_name", "customer_name", "user_email"]) || "—"} · {formatDate(selected.created_at)}
              </p>
            </div>
            <Stars rating={pickNum(selected, ["rating", "stars", "score"])} />
            <p className="text-sm leading-relaxed whitespace-pre-wrap text-ink">
              {pickStr(selected, ["comment", "body", "text", "content"]) || "—"}
            </p>
            {pickStr((selected.product ?? {}) as AnyRecord, ["id"]) || pickStr(selected, ["product_id"]) ? (
              <Link
                href={`/seller/products/${pickStr((selected.product ?? {}) as AnyRecord, ["id"]) || pickStr(selected, ["product_id"])}/edit`}
                onClick={() => setSelected(null)}
                className="inline-block text-sm font-semibold text-forest hover:text-terra-dark"
              >
                Open product →
              </Link>
            ) : null}
          </div>
        ) : null}
      </Modal>
    </div>
  );
}
