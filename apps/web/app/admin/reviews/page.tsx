"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, idOf, localized, pickNum, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Pagination,
  Spinner,
  StatusBadge,
  TableSkeleton,
  btnSmall,
} from "@/components/ui";

export default function AdminReviewsPage() {
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`/admin/reviews${qs({ page, limit })}`), page, limit),
    [page],
  );

  async function moderate(review: AnyRecord, action: "approve" | "hide" | "delete") {
    const id = idOf(review);
    if (action === "delete" && !window.confirm("Delete this review permanently?")) return;
    if (action !== "delete" && !window.confirm(`${action === "approve" ? "Approve" : "Hide"} this review?`)) return;
    setBusyId(id);
    setActionError(null);
    try {
      if (action === "delete") {
        await api.delete(`/admin/reviews/${id}`);
      } else {
        const status = action === "approve" ? "approved" : "hidden";
        await firstSuccess([
          () => api.post(`/admin/reviews/${id}/${action}`, {}),
          () => api.patch(`/admin/reviews/${id}/status`, { status }),
          () => api.patch(`/admin/reviews/${id}`, { status, is_visible: action === "approve" }),
        ]);
      }
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Review moderation failed"));
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div>
      <PageHeader
        title="Review moderation"
        description="Customer reviews across all sellers. Approve, hide, or delete content that breaks policy."
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={4} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Reviews unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No reviews to moderate" description="Reviews submitted by customers will appear here." />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[760px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product / author</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Review</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((r, i) => {
                  const id = idOf(r) || String(i);
                  const product = (r.product ?? {}) as AnyRecord;
                  const rating = pickNum(r, ["rating", "stars", "score"]);
                  return (
                    <tr key={id} className="border-b border-line/60 align-top last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <span className="font-medium text-ink">
                          {localized(product, "title") || localized(product, "name") || pickStr(r, ["product_title", "product_name"]) || "—"}
                        </span>
                        <span className="block text-xs text-ink-soft">
                          {pickStr(r, ["author_name", "customer_name", "user_email"]) || "—"} · {formatDate(r.created_at)}
                        </span>
                      </td>
                      <td className="max-w-md py-2.5 pr-3 text-ink">
                        {rating !== undefined ? <span className="mb-0.5 block text-xs font-semibold text-terra">{rating}/5 ★</span> : null}
                        {truncate(pickStr(r, ["comment", "body", "text", "content"]), 220) || "—"}
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={pickStr(r, ["status", "moderation_status"]) || (r.is_visible === false ? "hidden" : "visible")} /></td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          <button type="button" className={btnSmall} disabled={busyId === id} onClick={() => void moderate(r, "approve")}>
                            {busyId === id ? <Spinner label="" /> : "Approve"}
                          </button>
                          <button type="button" className={`${btnSmall} hover:border-terra hover:text-terra-dark`} disabled={busyId === id} onClick={() => void moderate(r, "hide")}>
                            Hide
                          </button>
                          <button type="button" className={`${btnSmall} hover:border-danger hover:text-danger`} disabled={busyId === id} onClick={() => void moderate(r, "delete")}>
                            Delete
                          </button>
                        </span>
                      </td>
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
