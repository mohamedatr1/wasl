"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatMoneyMinor, idOf, localized, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  ConfirmDialog,
  EmptyState,
  ErrorBanner,
  MediaImg,
  PageHeader,
  Pagination,
  Spinner,
  Stars,
  StatusBadge,
  TableSkeleton,
  btnGhost,
  btnSmall,
  labelCls,
  selectCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

type ModAction = "approve" | "reject" | "suspend";

function minPrice(p: AnyRecord): number | undefined {
  if (Array.isArray(p.variants) && p.variants.length) {
    const prices = (p.variants as AnyRecord[])
      .map((v) => pickNum(v, ["price_minor", "price"]))
      .filter((n): n is number => n !== undefined);
    if (prices.length) return Math.min(...prices);
  }
  return pickNum(p, ["price_minor", "base_price_minor", "price"]);
}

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
  const [preview, setPreview] = useState<AnyRecord | null>(null);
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
            <table className={`${tableCls} min-w-[820px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Seller</th>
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
                        <button
                          type="button"
                          className="flex items-center gap-3 text-left hover:text-forest"
                          onClick={() => setPreview(p)}
                          aria-label={`Preview ${title}`}
                        >
                          <MediaImg src={thumbOf(p)} alt={title} fallbackLabel={title} className="h-10 w-10 shrink-0 rounded-lg border border-line object-cover text-xs" />
                          <span className="min-w-0">
                            <span className="block font-medium text-ink">{title}</span>
                            <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || id.slice(0, 8)}</span>
                          </span>
                        </button>
                      </td>
                      <td className="py-2.5 pr-3 text-ink">{sellerLabel(p)}</td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pStatus} />
                      </td>
                      <td className="py-2.5 pr-3 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                        {formatMoneyMinor(minPrice(p))}
                      </td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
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

      {preview ? <ProductPreview product={preview} onClose={() => setPreview(null)} /> : null}
    </div>
  );
}

function ProductPreview({ product, onClose }: { product: AnyRecord; onClose: () => void }) {
  const title = productTitle(product);
  const desc = localized(product, "description") || localized(product, "desc");
  const category = (product.category ?? {}) as AnyRecord;
  const brand = (product.brand ?? {}) as AnyRecord;
  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-ink/45 p-4" onClick={onClose}>
      <div
        role="dialog"
        aria-modal="true"
        aria-label={`Preview ${title}`}
        className="max-h-[85vh] w-full max-w-lg overflow-y-auto rounded-2xl border border-line bg-white p-5 shadow-xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-3">
          <h2 className="text-base font-bold text-ink">{title}</h2>
          <StatusBadge status={pickStr(product, ["status", "publish_status", "moderation_status"])} />
        </div>
        <MediaImg
          src={thumbOf(product)}
          alt={title}
          fallbackLabel={title}
          className="mt-3 h-44 w-full rounded-xl border border-line bg-sand object-cover text-sm"
        />
        <dl className="mt-4 space-y-1.5 text-sm">
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">Seller</dt>
            <dd className="font-medium text-ink">{sellerLabel(product)}</dd>
          </div>
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">SKU</dt>
            <dd className="font-medium text-ink">{pickStr(product, ["sku"]) || "—"}</dd>
          </div>
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">Category</dt>
            <dd className="font-medium text-ink">
              {pickStr(category, ["slug"]) || localized(category, "names") || "—"}
            </dd>
          </div>
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">Brand</dt>
            <dd className="font-medium text-ink">
              {pickStr(brand, ["name", "slug"]) || pickStr(product, ["brand_name"]) || "—"}
            </dd>
          </div>
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">Price from</dt>
            <dd className="font-medium text-ink tabular-nums">{formatMoneyMinor(minPrice(product))}</dd>
          </div>
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">Rating</dt>
            <dd>
              <Stars rating={pickNum(product, ["rating"])} />
            </dd>
          </div>
          <div className="flex justify-between gap-3">
            <dt className="text-ink-soft">Units sold</dt>
            <dd className="font-medium text-ink tabular-nums">{pickNum(product, ["sales_count"]) ?? 0}</dd>
          </div>
        </dl>
        {desc ? <p className="mt-3 text-sm text-ink-soft">{desc}</p> : null}
        <div className="mt-5 flex justify-end">
          <button type="button" className={btnGhost} onClick={onClose}>
            Close preview
          </button>
        </div>
      </div>
    </div>
  );
}
