"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatMoneyMinor, idOf, localized, pickNum, pickStr, type AnyRecord } from "@/lib/format";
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
  inputCls,
  labelCls,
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
    return localized(rec, "name") || localized(rec, "title") || pickStr(rec, ["name", "email"]) || "—";
  }
  return pickStr(p, ["seller_name", "store_name"]) || "—";
}

export default function AdminProductsPage() {
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState("");
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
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

  async function moderate(product: AnyRecord, action: ModAction) {
    const id = idOf(product);
    const label = localized(product, "title") || localized(product, "name") || id.slice(0, 8);
    if (!window.confirm(`${action === "approve" ? "Approve" : action === "reject" ? "Reject" : "Suspend"} “${label}”?`)) return;
    setBusyId(id);
    setActionError(null);
    try {
      const mappedStatus = action === "approve" ? "published" : action === "reject" ? "rejected" : "suspended";
      await firstSuccess([
        () => api.post(`/admin/products/${id}/${action}`, {}),
        () => api.patch(`/admin/products/${id}/status`, { status: mappedStatus }),
        () => api.patch(`/admin/products/${id}`, { status: mappedStatus, is_active: action === "approve" }),
      ]);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Moderation action failed"));
    } finally {
      setBusyId(null);
    }
  }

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
        <select id="mod-status" value={status} onChange={(e) => { setStatus(e.target.value); setPage(1); }} className={inputCls}>
          <option value="">All statuses</option>
          <option value="pending_review">Pending review</option>
          <option value="published">Published</option>
          <option value="draft">Draft</option>
          <option value="rejected">Rejected</option>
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
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[780px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Seller</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold text-right">From</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Moderation</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((p, i) => {
                  const id = idOf(p) || String(i);
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <span className="font-medium text-ink">
                          {localized(p, "title") || localized(p, "name") || "Untitled"}
                        </span>
                        <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || id.slice(0, 8)}</span>
                      </td>
                      <td className="py-2.5 pr-3 text-ink">{sellerLabel(p)}</td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pickStr(p, ["status", "publish_status", "moderation_status"])} />
                      </td>
                      <td className="py-2.5 pr-3 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                        {formatMoneyMinor(minPrice(p))}
                      </td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          <button type="button" className={btnSmall} disabled={busyId === id} onClick={() => void moderate(p, "approve")}>
                            {busyId === id ? <Spinner label="" /> : "Approve"}
                          </button>
                          <button type="button" className={`${btnSmall} hover:border-terra hover:text-terra-dark`} disabled={busyId === id} onClick={() => void moderate(p, "reject")}>
                            Reject
                          </button>
                          <button type="button" className={`${btnSmall} hover:border-danger hover:text-danger`} disabled={busyId === id} onClick={() => void moderate(p, "suspend")}>
                            Suspend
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
