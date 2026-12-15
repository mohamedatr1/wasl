"use client";

import { useState } from "react";
import Link from "next/link";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, localized, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { CANONICAL_ORDER_STATUSES, normalizeOrderStatus, validTransitions } from "@/lib/orderStatus";
import {
  Card,
  ConfirmDialog,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Pagination,
  Spinner,
  StatusBadge,
  TableSkeleton,
  btnSmall,
  labelCls,
  selectCls,
  selectSmCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

function customerLabel(o: AnyRecord): string {
  const c = o.user ?? o.customer ?? o.buyer;
  if (c && typeof c === "object") return pickStr(c as AnyRecord, ["full_name", "name", "email"]) || "—";
  return pickStr(o, ["customer_name", "customer_email"]) || "—";
}

function sellerLabel(o: AnyRecord): string {
  const s = o.seller ?? o.store;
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
  return pickStr(o, ["seller_name", "store_name"]) || "—";
}

export default function AdminOrdersPage() {
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState("");
  const [draftStatus, setDraftStatus] = useState<Record<string, string>>({});
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [pendingStatus, setPendingStatus] = useState<{ order: AnyRecord; next: string } | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () =>
      toPage<AnyRecord>(
        await firstSuccess([
          () => api.get<unknown>(`/admin/orders${qs({ page, limit, status: status || undefined })}`),
          () => api.get<unknown>(`/orders${qs({ page, limit, status: status || undefined })}`),
        ]),
        page,
        limit,
      ),
    [page, status],
  );

  function requestStatusUpdate(order: AnyRecord) {
    const id = idOf(order);
    const current = pickStr(order, ["fulfillment_status", "status"]);
    const targets = validTransitions(current);
    const drafted = draftStatus[id] ? normalizeOrderStatus(draftStatus[id]) : "";
    const next = targets.includes(drafted) ? drafted : targets[0];
    if (!next) return;
    setPendingStatus({ order, next });
  }

  async function confirmStatusUpdate() {
    if (!pendingStatus) return;
    const { order, next } = pendingStatus;
    const id = idOf(order);
    setBusyId(id);
    setActionError(null);
    setNotice(null);
    try {
      await firstSuccess([
        () => api.patch(`/admin/orders/${id}/status`, { status: next, fulfillment_status: next }),
        () => api.patch(`/admin/orders/${id}`, { status: next, fulfillment_status: next }),
      ]);
      setNotice("Order status updated.");
      setPendingStatus(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Status update failed"));
      setPendingStatus(null);
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div>
      <PageHeader
        title="Orders & shipments"
        description="Every marketplace order with fulfillment, shipment tracking, and refund handling."
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}
      {notice ? (
        <p role="status" className="mb-4 rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
          {notice}
        </p>
      ) : null}

      <div className="mb-4 max-w-xs">
        <label htmlFor="admin-order-status" className={labelCls}>Status</label>
        <select id="admin-order-status" value={status} onChange={(e) => { setStatus(e.target.value); setPage(1); }} className={selectCls}>
          <option value="">All statuses</option>
          {CANONICAL_ORDER_STATUSES.map((s) => (
            <option key={s} value={s}>{s.replace(/_/g, " ")}</option>
          ))}
        </select>
      </div>

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={6} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Orders unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No orders found" description="Orders matching this status will appear here." />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[920px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Customer / seller</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Fulfillment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Payment</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Shipment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold text-right">Total</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((o, i) => {
                  const id = idOf(o) || String(i);
                  const current = pickStr(o, ["fulfillment_status", "status"]);
                  const refundInfo = pickStr(o, ["refund_status", "return_status"]);
                  const targets = validTransitions(current);
                  const drafted = draftStatus[id] ? normalizeOrderStatus(draftStatus[id]) : "";
                  const selectedStatus = targets.includes(drafted) ? drafted : (targets[0] ?? "");
                  return (
                    <tr key={id} className="border-b border-line/60 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <Link
                          href={`/admin/orders/${id}`}
                          className="font-semibold whitespace-nowrap text-forest hover:text-terra-dark hover:underline"
                        >
                          {pickStr(o, ["order_number", "number", "reference"]) || `#${id.slice(0, 8)}`}
                        </Link>
                        <span className="block text-xs whitespace-nowrap text-ink-soft">{formatDate(o.created_at ?? o.placed_at)}</span>
                      </td>
                      <td className="hidden py-2.5 pr-3 md:table-cell">
                        <span className="text-ink">{customerLabel(o)}</span>
                        <span className="block text-xs text-ink-soft">{sellerLabel(o)}</span>
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={current} /></td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pickStr(o, ["payment_status", "payment_state"])} />
                        {refundInfo ? (
                          <span className="mt-1 block"><StatusBadge status={refundInfo} /></span>
                        ) : null}
                      </td>
                      <td className="hidden py-2.5 pr-3 whitespace-nowrap text-ink-soft md:table-cell">
                        {(pickStr(o, ["carrier", "shipment_carrier"]) || "").replace(/\s*\(demo\)\s*$/i, "") || "—"}
                        {pickStr(o, ["tracking_number"]) ? (
                          <span className="block text-xs text-ink">{pickStr(o, ["tracking_number"])}</span>
                        ) : null}
                        {pickStr(o, ["shipment_status"]) ? (
                          <span className="block text-xs"><StatusBadge status={pickStr(o, ["shipment_status"])} /></span>
                        ) : null}
                      </td>
                      <td className="py-2.5 pr-3 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                        {formatMoneyMinor(pickNum(o, ["total_minor", "grand_total_minor", "amount_minor"]))}
                      </td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex items-center justify-end gap-1.5">
                          <label className="sr-only" htmlFor={`a-status-${id}`}>New status for order {id}</label>
                          <select
                            id={`a-status-${id}`}
                            value={selectedStatus}
                            disabled={targets.length === 0}
                            onChange={(e) => setDraftStatus((d) => ({ ...d, [id]: e.target.value }))}
                            className={selectSmCls}
                          >
                            {targets.length === 0 ? (
                              <option value="">{current ? current.replace(/_/g, " ") : "—"}</option>
                            ) : (
                              targets.map((s) => (
                                <option key={s} value={s}>{s.replace(/_/g, " ")}</option>
                              ))
                            )}
                          </select>
                          <button type="button" className={btnSmall} disabled={busyId === id || targets.length === 0} onClick={() => requestStatusUpdate(o)}>
                            {busyId === id ? <Spinner label="" /> : "Update"}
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
        open={pendingStatus !== null}
        title="Update order status?"
        description={
          pendingStatus ? (
            <>
              Set order{" "}
              <span className="font-semibold text-ink">
                {pickStr(pendingStatus.order, ["order_number", "reference"]) || idOf(pendingStatus.order).slice(0, 8)}
              </span>{" "}
              to “{pendingStatus.next.replace(/_/g, " ")}”.
            </>
          ) : null
        }
        confirmLabel="Update status"
        busy={busyId !== null}
        onConfirm={() => void confirmStatusUpdate()}
        onCancel={() => setPendingStatus(null)}
      />
    </div>
  );
}
