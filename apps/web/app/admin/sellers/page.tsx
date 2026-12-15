"use client";

import { useState } from "react";
import { api, qs, toPage, ApiError } from "@/lib/api";
import { idOf, localized, pickStr, type AnyRecord } from "@/lib/format";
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
  StatusBadge,
  TableSkeleton,
  btnSmall,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

function storeName(s: AnyRecord): string {
  return pickStr(s, ["store_name"]) || localized(s, "name") || localized(s, "title") || "—";
}

function sellerStatus(s: AnyRecord): string {
  return pickStr(s, ["status", "approval_status", "state"]) || "pending";
}

export default function AdminSellersPage() {
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [pending, setPending] = useState<{ seller: AnyRecord; action: "approve" | "suspend" } | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(async () => {
    try {
      return toPage<AnyRecord>(await api.get<unknown>(`/admin/sellers${qs({ page, limit })}`), page, limit);
    } catch (e) {
      // Some deployments expose sellers only through the users list.
      if (e instanceof ApiError && (e.status === 404 || e.status === 405)) {
        return toPage<AnyRecord>(
          await api.get<unknown>(`/admin/users${qs({ page, limit, role: "seller" })}`),
          page,
          limit,
        );
      }
      throw e;
    }
  }, [page]);

  async function confirmAction() {
    if (!pending) return;
    const { seller, action } = pending;
    const id = idOf(seller);
    setBusyId(id);
    setActionError(null);
    try {
      if (action === "approve") {
        await api.post(`/admin/sellers/${id}/approve`, {});
      } else {
        await api.post(`/admin/sellers/${id}/suspend`, {});
      }
      setPending(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Seller action failed"));
      setPending(null);
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div>
      <PageHeader
        title="Sellers"
        description="Approve new sellers before they can trade, and suspend sellers that breach platform rules."
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={4} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Sellers unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No sellers found" description="Seller accounts will appear here once users register as sellers." />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} min-w-[640px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Store</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Wilaya</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((s, i) => {
                  const id = idOf(s) || String(i);
                  const status = sellerStatus(s);
                  const suspended = /suspend|inactive|banned/.test(status);
                  const approved = status === "approved";
                  const name = storeName(s);
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <span className="flex items-center gap-3">
                          <MediaImg
                            src={pickStr(s, ["logo_url"]) || undefined}
                            alt={name}
                            fallbackLabel={name}
                            className="h-9 w-9 shrink-0 rounded-full border border-line object-cover text-xs"
                          />
                          <span className="min-w-0">
                            <span className="block font-medium text-ink">{name}</span>
                            <span className="block text-xs text-ink-soft">{pickStr(s, ["slug"]) || pickStr(s, ["email"]) || ""}</span>
                          </span>
                        </span>
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                      <td className="py-2.5 pr-3 text-ink-soft">{pickStr(s, ["wilaya"]) || "—"}</td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          {!approved ? (
                            <button
                              type="button"
                              className={btnSmall}
                              disabled={busyId === id}
                              onClick={() => setPending({ seller: s, action: "approve" })}
                            >
                              {busyId === id ? <Spinner label="" /> : suspended ? "Reactivate" : "Approve"}
                            </button>
                          ) : (
                            <button
                              type="button"
                              className="inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50"
                              disabled={busyId === id}
                              onClick={() => setPending({ seller: s, action: "suspend" })}
                            >
                              {busyId === id ? <Spinner label="" /> : "Suspend"}
                            </button>
                          )}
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
        title={pending?.action === "approve" ? "Approve this seller?" : "Suspend this seller?"}
        description={
          pending ? (
            <>
              {pending.action === "approve" ? "Approve" : "Suspend"}{" "}
              <span className="font-semibold text-ink">“{storeName(pending.seller)}”</span>
              {pending.action === "approve"
                ? ". They will be able to publish products and trade on VORIO."
                : ". They will no longer be able to publish products or trade until reactivated."}
            </>
          ) : null
        }
        confirmLabel={pending?.action === "approve" ? "Approve seller" : "Suspend seller"}
        danger={pending?.action === "suspend"}
        busy={busyId !== null}
        onConfirm={() => void confirmAction()}
        onCancel={() => setPending(null)}
      />
    </div>
  );
}
