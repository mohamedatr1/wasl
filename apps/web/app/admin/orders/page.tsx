"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import {
  daToMinor,
  formatDate,
  formatMoneyMinor,
  idOf,
  localized,
  minorToDaString,
  pickNum,
  pickStr,
  truncate,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { CANONICAL_ORDER_STATUSES, normalizeOrderStatus, remainingRefundMinor, validTransitions } from "@/lib/orderStatus";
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
  btnPrimary,
  btnSmall,
  inputCls,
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
  const [expanded, setExpanded] = useState<string | null>(null);
  const [draftStatus, setDraftStatus] = useState<Record<string, string>>({});
  const [refundDraft, setRefundDraft] = useState<Record<string, { amount: string; reason: string }>>({});
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [pendingStatus, setPendingStatus] = useState<{ order: AnyRecord; next: string } | null>(null);
  const [pendingRefund, setPendingRefund] = useState<{ order: AnyRecord; amountMinor: number | undefined; label: string } | null>(null);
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

  function requestRefund(order: AnyRecord) {
    const id = idOf(order);
    const draft = refundDraft[id] ?? { amount: "", reason: "" };
    const amountMinor = draft.amount ? daToMinor(draft.amount) : remainingRefundMinor(order);
    const label = pickStr(order, ["order_number", "reference"]) || id.slice(0, 8);
    setPendingRefund({ order, amountMinor, label });
  }

  async function confirmRefund() {
    if (!pendingRefund) return;
    const { order, amountMinor, label } = pendingRefund;
    const id = idOf(order);
    const draft = refundDraft[id] ?? { amount: "", reason: "" };
    setBusyId(id);
    setActionError(null);
    setNotice(null);
    try {
      await firstSuccess([
        () =>
          api.post(`/admin/orders/${id}/refund`, {
            amount_minor: amountMinor,
            reason: draft.reason || "Refund issued from administration",
          }),
        () =>
          api.post(`/admin/refunds`, {
            order_id: id,
            amount_minor: amountMinor,
            reason: draft.reason || "Refund issued from administration",
          }),
      ]);
      setNotice(`Refund recorded for order ${label}.`);
      setPendingRefund(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Refund failed"));
      setPendingRefund(null);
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
            <table className={`${tableCls} min-w-[920px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Customer / seller</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Fulfillment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Payment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Shipment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold text-right">Total</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((o, i) => {
                  const id = idOf(o) || String(i);
                  const isOpen = expanded === id;
                  const current = pickStr(o, ["fulfillment_status", "status"]);
                  const refundInfo = pickStr(o, ["refund_status", "return_status"]);
                  const targets = validTransitions(current);
                  const drafted = draftStatus[id] ? normalizeOrderStatus(draftStatus[id]) : "";
                  const selectedStatus = targets.includes(drafted) ? drafted : (targets[0] ?? "");
                  const remainingMinor = remainingRefundMinor(o);
                  const refundedMinor = pickNum(o, ["refunded_total_minor"]);
                  const items = Array.isArray(o.items) ? (o.items as AnyRecord[]) : [];
                  return [
                    <tr key={id} className="border-b border-line/60 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <button
                          type="button"
                          className="font-semibold whitespace-nowrap text-forest hover:text-terra-dark"
                          aria-expanded={isOpen}
                          onClick={() => setExpanded(isOpen ? null : id)}
                        >
                          {pickStr(o, ["order_number", "number", "reference"]) || `#${id.slice(0, 8)}`} {isOpen ? "▾" : "▸"}
                        </button>
                        <span className="block text-xs whitespace-nowrap text-ink-soft">{formatDate(o.created_at ?? o.placed_at)}</span>
                      </td>
                      <td className="py-2.5 pr-3">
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
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">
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
                    </tr>,
                    isOpen ? (
                      <tr key={`${id}-detail`} className="border-b border-line/60 bg-cream/60">
                        <td colSpan={7} className="px-3 py-3">
                          <div className="grid gap-4 md:grid-cols-2">
                            <div>
                              <h3 className="mb-1.5 text-xs font-bold tracking-wide text-ink uppercase">Items</h3>
                              {items.length === 0 ? (
                                <p className="text-sm text-ink-soft">Line items were not included in this payload.</p>
                              ) : (
                                <ul className="space-y-1 text-sm text-ink">
                                  {items.map((it, j) => (
                                    <li key={j} className="flex justify-between gap-2">
                                      <span>{localized(it, "title") || localized(it, "name") || pickStr(it, ["product_title", "sku"]) || "Item"} × {pickNum(it, ["quantity", "qty"]) ?? 1}</span>
                                      <span className="tabular-nums">{formatMoneyMinor(pickNum(it, ["line_total_minor", "total_minor", "price_minor"]))}</span>
                                    </li>
                                  ))}
                                </ul>
                              )}
                              <p className="mt-2 text-xs text-ink-soft">
                                {truncate(pickStr(o, ["delivery_address", "address", "shipping_address"]), 160) || "No delivery address in payload."}
                              </p>
                            </div>
                            <div>
                              <h3 className="mb-1.5 text-xs font-bold tracking-wide text-ink uppercase">Refund / return</h3>
                              <div className="flex flex-wrap items-end gap-2">
                                <div>
                                  <label htmlFor={`refund-amount-${id}`} className={labelCls}>Amount (DA)</label>
                                  <input
                                    id={`refund-amount-${id}`}
                                    type="number"
                                    min="0"
                                    step="any"
                                    value={refundDraft[id]?.amount ?? minorToDaString(remainingMinor)}
                                    onChange={(e) => setRefundDraft((d) => ({ ...d, [id]: { amount: e.target.value, reason: d[id]?.reason ?? "" } }))}
                                    className={`${inputCls} w-32`}
                                    placeholder="0.00"
                                  />
                                </div>
                                <div className="min-w-[160px] flex-1">
                                  <label htmlFor={`refund-reason-${id}`} className={labelCls}>Reason</label>
                                  <input
                                    id={`refund-reason-${id}`}
                                    value={refundDraft[id]?.reason ?? ""}
                                    onChange={(e) => setRefundDraft((d) => ({ ...d, [id]: { amount: d[id]?.amount ?? "", reason: e.target.value } }))}
                                    className={inputCls}
                                    placeholder="e.g. Damaged item"
                                  />
                                </div>
                                <button type="button" className={btnPrimary} disabled={busyId === id || remainingMinor === 0} onClick={() => requestRefund(o)}>
                                  {busyId === id ? <Spinner label="Refunding…" /> : remainingMinor === 0 ? "Fully refunded" : "Issue refund"}
                                </button>
                              </div>
                              <p className="mt-1.5 text-xs text-ink-soft">
                                {refundedMinor !== undefined
                                  ? `Refunded so far ${formatMoneyMinor(refundedMinor)} · remaining ${formatMoneyMinor(remainingMinor)}. The amount defaults to the remaining refundable total.`
                                  : "The amount defaults to the remaining refundable total (order total minus any refunds already recorded)."}
                              </p>
                            </div>
                          </div>
                        </td>
                      </tr>
                    ) : null,
                  ];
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
      <ConfirmDialog
        open={pendingRefund !== null}
        title="Issue this refund?"
        description={
          pendingRefund ? (
            <>
              Refund <span className="font-semibold text-ink">{formatMoneyMinor(pendingRefund.amountMinor)}</span> for
              order <span className="font-semibold text-ink">{pendingRefund.label}</span>. This records a refund
              against the order.
            </>
          ) : null
        }
        confirmLabel="Issue refund"
        busy={busyId !== null}
        onConfirm={() => void confirmRefund()}
        onCancel={() => setPendingRefund(null)}
      />
    </div>
  );
}
