"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, idOf, localized, pickNum, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  ConfirmDialog,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Pagination,
  Spinner,
  Stars,
  StatusBadge,
  TableSkeleton,
  btnDanger,
  btnSmall,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

type ReviewAction = "approve" | "hide" | "delete";

function reviewStatus(r: AnyRecord): string {
  const s = pickStr(r, ["status", "moderation_status"]);
  if (s) return s;
  return r.is_visible === false ? "hidden" : "visible";
}

export default function AdminReviewsPage() {
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [pending, setPending] = useState<{ review: AnyRecord; action: ReviewAction } | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`/admin/reviews${qs({ page, limit })}`), page, limit),
    [page],
  );

  async function confirmModerate() {
    if (!pending) return;
    const { review, action } = pending;
    const id = idOf(review);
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
      setPending(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Review moderation failed"));
      setPending(null);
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
          <div className={tableScrollCls}>
            <table className={`${tableCls} min-w-[760px]}`}>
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
                  const status = reviewStatus(r);
                  const busy = busyId === id;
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
                        <span className="mb-0.5 block">
                          <Stars rating={rating} />
                        </span>
                        {truncate(pickStr(r, ["comment", "body", "text", "content"]), 220) || "—"}
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          {status !== "approved" ? (
                            <button type="button" className={btnSmall} disabled={busy} onClick={() => setPending({ review: r, action: "approve" })}>
                              {busy ? <Spinner label="" /> : "Approve"}
                            </button>
                          ) : null}
                          {status !== "hidden" ? (
                            <button
                              type="button"
                              className="inline-flex items-center justify-center gap-1.5 rounded-md border border-terra/50 bg-white px-2.5 py-1.5 text-xs font-semibold text-terra-dark transition hover:bg-terra-soft disabled:cursor-not-allowed disabled:opacity-50"
                              disabled={busy}
                              onClick={() => setPending({ review: r, action: "hide" })}
                            >
                              Hide
                            </button>
                          ) : null}
                          <button type="button" className={btnDanger} disabled={busy} onClick={() => setPending({ review: r, action: "delete" })}>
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

      <ConfirmDialog
        open={pending !== null}
        title={
          pending?.action === "approve"
            ? "Approve this review?"
            : pending?.action === "hide"
              ? "Hide this review?"
              : "Delete this review?"
        }
        description={
          pending?.action === "approve"
            ? "The review will be visible on the product page."
            : pending?.action === "hide"
              ? "The review will be hidden from shoppers but kept on record."
              : "The review will be permanently deleted. This cannot be undone."
        }
        confirmLabel={
          pending?.action === "approve" ? "Approve review" : pending?.action === "hide" ? "Hide review" : "Delete review"
        }
        danger={pending?.action === "delete"}
        busy={busyId !== null}
        onConfirm={() => void confirmModerate()}
        onCancel={() => setPending(null)}
      />
    </div>
  );
}
