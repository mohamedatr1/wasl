"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, idOf, localized, pickNum, pickStr, type AnyRecord } from "@/lib/format";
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

function storeName(s: AnyRecord): string {
  const store = s.store;
  if (store && typeof store === "object") {
    const rec = store as AnyRecord;
    const n = localized(rec, "name") || localized(rec, "title");
    if (n) return n;
  }
  return (
    pickStr(s, ["store_name", "name_en"]) ||
    localized(s, "name") ||
    pickStr(s, ["owner_email", "email"]) ||
    "—"
  );
}

function ownerEmail(s: AnyRecord): string {
  const owner = s.owner ?? s.user;
  if (owner && typeof owner === "object") return pickStr(owner as AnyRecord, ["email"]);
  return pickStr(s, ["owner_email", "email"]);
}

function sellerStatus(s: AnyRecord): string {
  if (typeof s.is_active === "boolean" && s.is_approved !== false) return s.is_active ? "approved" : "suspended";
  return pickStr(s, ["status", "approval_status", "state"]) || "pending";
}

export default function AdminSellersPage() {
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(async () => {
    try {
      return toPage<AnyRecord>(
        await api.get<unknown>(`/admin/sellers${qs({ page, limit })}`),
        page,
        limit,
      );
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

  async function actSeller(seller: AnyRecord, action: "approve" | "suspend") {
    const id = idOf(seller);
    const label = storeName(seller);
    if (!window.confirm(`${action === "approve" ? "Approve" : "Suspend"} seller “${label}”?`)) return;
    setBusyId(id);
    setActionError(null);
    try {
      const status = action === "approve" ? "approved" : "suspended";
      await firstSuccess([
        () => api.post(`/admin/sellers/${id}/${action}`, {}),
        () => api.patch(`/admin/sellers/${id}/status`, { status, is_active: action === "approve" }),
        () => api.patch(`/admin/sellers/${id}`, { status, is_active: action === "approve" }),
      ]);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Seller action failed"));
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
          <TableSkeleton rows={6} cols={5} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Sellers unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No sellers found" description="Seller accounts will appear here once users register as sellers." />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[760px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Store / seller</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Contact</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Products</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Registered</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((s, i) => {
                  const id = idOf(s) || String(i);
                  const status = sellerStatus(s);
                  const suspended = /suspend|inactive|banned/.test(status);
                  const approved = /approv|active/.test(status);
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3 font-medium text-ink">{storeName(s)}</td>
                      <td className="py-2.5 pr-3 text-ink-soft">{ownerEmail(s) || "—"}</td>
                      <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                      <td className="py-2.5 pr-3 text-ink tabular-nums">
                        {pickNum(s, ["products_count", "product_count"]) ?? "—"}
                      </td>
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">{formatDate(s.created_at)}</td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          {!approved || suspended ? (
                            <button type="button" className={btnSmall} disabled={busyId === id} onClick={() => void actSeller(s, "approve")}>
                              {busyId === id ? <Spinner label="" /> : "Approve"}
                            </button>
                          ) : null}
                          {!suspended ? (
                            <button
                              type="button"
                              className={`${btnSmall} hover:border-danger hover:text-danger`}
                              disabled={busyId === id}
                              onClick={() => void actSeller(s, "suspend")}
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
    </div>
  );
}
