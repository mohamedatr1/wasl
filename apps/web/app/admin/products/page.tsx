"use client";

import { useState } from "react";
import Link from "next/link";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { idOf, localized, pickStr, productPricePair, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  ConfirmDialog,
  EmptyState,
  ErrorBanner,
  MediaImg,
  PageHeader,
  Pagination,
  PriceCell,
  Spinner,
  StatusBadge,
  TableSkeleton,
  btnSmall,
  labelCls,
  selectCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

type ModAction = "approve" | "reject" | "suspend";

function sellerLabel(p: AnyRecord): string {
  const s = p.seller ?? p.store;
  if (s && typeof s === "object") {
    const rec = s as AnyRecord;
    return (
      pickStr(rec, ["store_name"]) ||
      localized(rec, "name") ||
      localized(rec, "title") ||
      pickStr(rec, ["name", "email"]) ||
      "—"
    );
  }
  return pickStr(p, ["seller_name", "store_name"]) || "—";
}

function productTitle(p: AnyRecord): string {
  return localized(p, "title") || localized(p, "name") || "Untitled product";
}

function thumbOf(p: AnyRecord): string | undefined {
  const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
  if (media.length) return pickStr(media[0], ["url", "image_url", "src"]) || undefined;
  return pickStr(p, ["image_url", "thumbnail_url"]) || undefined;
}

export default function AdminProductsPage() {
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState("");
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [pending, setPending] = useState<{ product: AnyRecord; action: ModAction } | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () =>
      toPage<AnyRecord>(
        await api.get<unknown>(`/admin/products${qs({ page, limit, status: status || undefined })}`),
        page,
        limit,
      ),
    [page, status],
  );

  async function confirmModerate() {
    if (!pending) return;
    const { product, action } = pending;
    const id = idOf(product);
    setBusyId(id);
    setActionError(null);
    try {
      // Backend product statuses: draft / moderation / published / suspended.
      // "Reject" returns the product to draft so the seller can revise it.
      const mappedStatus = action === "approve" ? "published" : action === "reject" ? "draft" : "suspended";
      await firstSuccess([
        () => api.patch(`/admin/products/${id}`, { status: mappedStatus, is_active: action === "approve" }),
        () => api.post(`/admin/products/${id}/${action}`, {}),
      ]);
      setPending(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Moderation action failed"));
      setPending(null);
    } finally {
      setBusyId(null);
    }
  }

  const pendingTitle = pending ? productTitle(pending.product) : "";

  return (
    <div>
      <PageHeader
        title="Product moderation"
        description="Review seller products across the marketplace. Approve to publish, reject or suspend to remove from sale."
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <div className="mb-4 max-w-xs">
        <label htmlFor="mod-status" className={labelCls}>Status</label>
        <select id="mod-status" value={status} onChange={(e) => { setStatus(e.target.value); setPage(1); }} className={selectCls}>
          <option value="">All statuses</option>
          <option value="moderation">Moderation</option>
          <option value="published">Published</option>
          <option value="draft">Draft</option>
          <option value="suspended">Suspended</option>
        </select>
      </div>

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={5} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Products unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No products found" description="Products awaiting review or matching this status will appear here." />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[820px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Seller</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold text-right">Price from</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Moderation</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((p, i) => {
                  const id = idOf(p) || String(i);
                  const title = productTitle(p);
                  const pStatus = pickStr(p, ["status", "publish_status", "moderation_status"]);
                  const busy = busyId === id;
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <Link
                          href={`/admin/products/${id}`}
                          className="flex items-center gap-3 hover:text-forest"
                          aria-label={`Open ${title}`}
                        >
                          <MediaImg src={thumbOf(p)} alt={title} fallbackLabel={title} className="h-10 w-10 shrink-0 rounded-lg border border-line object-cover text-xs" />
                          <span className="min-w-0">
                            <span className="block font-medium text-ink">{title}</span>
                            <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || id.slice(0, 8)}</span>
                          </span>
                        </Link>
                      </td>
                      <td className="hidden py-2.5 pr-3 text-ink md:table-cell">{sellerLabel(p)}</td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pStatus} />
                      </td>
                      <td className="py-2.5 pr-3 text-right whitespace-nowrap">
                        <PriceCell {...productPricePair(p)} />
                      </td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex flex-col items-end justify-end gap-1.5 sm:flex-row sm:items-center">
                          {pStatus !== "published" ? (
                            <button type="button" className={btnSmall} disabled={busy} onClick={() => setPending({ product: p, action: "approve" })}>
                              {busy ? <Spinner label="" /> : "Approve"}
                            </button>
                          ) : null}
                          {pStatus !== "draft" ? (
                            <button
                              type="button"
                              className="inline-flex items-center justify-center gap-1.5 rounded-md border border-terra/50 bg-white px-2.5 py-1.5 text-xs font-semibold text-terra-dark transition hover:bg-terra-soft disabled:cursor-not-allowed disabled:opacity-50"
                              disabled={busy}
                              onClick={() => setPending({ product: p, action: "reject" })}
                            >
                              Reject
                            </button>
                          ) : null}
                          {pStatus !== "suspended" ? (
                            <button
                              type="button"
                              className="inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50"
                              disabled={busy}
                              onClick={() => setPending({ product: p, action: "suspend" })}
                            >
                              Suspend
                            </button>
                          ) : null}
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
            ? "Approve this product?"
            : pending?.action === "reject"
              ? "Reject this product?"
              : "Suspend this product?"
        }
        description={
          pending ? (
            <>
              {pending.action === "approve"
                ? `“${pendingTitle}” will be published and visible to shoppers.`
                : pending.action === "reject"
                  ? `“${pendingTitle}” will move back to draft so the seller can revise and resubmit it.`
                  : `“${pendingTitle}” will be removed from sale until a moderator reactivates it.`}
            </>
          ) : null
        }
        confirmLabel={pending?.action === "approve" ? "Approve" : pending?.action === "reject" ? "Reject to draft" : "Suspend product"}
        danger={pending?.action !== "approve"}
        busy={busyId !== null}
        onConfirm={() => void confirmModerate()}
        onCancel={() => setPending(null)}
      />

    </div>
  );
}

