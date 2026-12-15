"use client";

import { useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, localized, pickNum, pickStr, type AnyRecord } from "@/lib/format";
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
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
} from "@/components/ui";

const FULFILLMENT_STATUSES = [
  "pending",
  "confirmed",
  "preparing",
  "prepared",
  "shipped",
  "out_for_delivery",
  "delivered",
  "cancelled",
];

function orderItems(o: AnyRecord): AnyRecord[] {
  const raw = o.items ?? o.order_items ?? o.lines;
  return Array.isArray(raw) ? (raw as AnyRecord[]) : [];
}

function customerLabel(o: AnyRecord): string {
  const c = o.user ?? o.customer ?? o.buyer;
  if (c && typeof c === "object") {
    const rec = c as AnyRecord;
    return pickStr(rec, ["full_name", "name", "email"]) || "—";
  }
  return pickStr(o, ["customer_name", "customer_email", "buyer_email"]) || "—";
}

export default function SellerOrdersPage() {
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState("");
  const [expanded, setExpanded] = useState<string | null>(null);
  const [draftStatus, setDraftStatus] = useState<Record<string, string>>({});
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [savedId, setSavedId] = useState<string | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () =>
      toPage<AnyRecord>(
        await firstSuccess([
          () => api.get<unknown>(`/seller/orders${qs({ page, limit, status: status || undefined })}`),
          () => api.get<unknown>(`/orders${qs({ page, limit, status: status || undefined })}`),
        ]),
        page,
        limit,
      ),
    [page, status],
  );

  async function updateStatus(order: AnyRecord) {
    const id = idOf(order);
    const next = draftStatus[id] || pickStr(order, ["fulfillment_status", "status"]);
    if (!next) return;
    if (!window.confirm(`Update order ${pickStr(order, ["order_number", "reference"]) || id.slice(0, 8)} to “${next.replace(/_/g, " ")}”?`)) return;
    setBusyId(id);
    setActionError(null);
    setSavedId(null);
    try {
      await api.patch(`/seller/orders/${id}/status`, { status: next, fulfillment_status: next });
      setSavedId(id);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Status update failed"));
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div>
      <PageHeader
        title="Orders"
        description="Orders for your store only. Update fulfillment status as you prepare and ship each order."
      />

      {actionError ? (
        <div className="mb-4">
          <ErrorBanner error={actionError} onRetry={reload} />
        </div>
      ) : null}
      {savedId ? (
        <p role="status" className="mb-4 rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
          Order status updated.
        </p>
      ) : null}

      <div className="mb-4 max-w-xs">
        <label htmlFor="order-status" className={labelCls}>
          Fulfillment status
        </label>
        <select
          id="order-status"
          value={status}
          onChange={(e) => { setStatus(e.target.value); setPage(1); }}
          className={inputCls}
        >
          <option value="">All statuses</option>
          {FULFILLMENT_STATUSES.map((s) => (
            <option key={s} value={s}>
              {s.replace(/_/g, " ")}
            </option>
          ))}
        </select>
      </div>

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={5} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Orders unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState
            title={status ? "No orders with that status" : "No orders yet"}
            description={
              status
                ? "No orders for your store currently have this fulfillment status."
                : "When customers order your products, those orders will be listed here for fulfillment."
            }
          />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[860px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Placed</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Customer</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Fulfillment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Payment</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold text-right">Total</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((o, i) => {
                  const id = idOf(o) || String(i);
                  const items = orderItems(o);
                  const isOpen = expanded === id;
                  const current = pickStr(o, ["fulfillment_status", "status"]);
                  return [
                    <tr key={id} className="border-b border-line/60 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <button
                          type="button"
                          className="font-semibold text-forest hover:text-terra-dark"
                          aria-expanded={isOpen}
                          onClick={() => setExpanded(isOpen ? null : id)}
                        >
                          {pickStr(o, ["order_number", "number", "reference"]) || `#${id.slice(0, 8)}`} {isOpen ? "▾" : "▸"}
                        </button>
                        <span className="block text-xs text-ink-soft">{items.length ? `${items.length} item line${items.length === 1 ? "" : "s"}` : ""}</span>
                      </td>
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">{formatDate(o.created_at ?? o.placed_at)}</td>
                      <td className="py-2.5 pr-3 text-ink">{customerLabel(o)}</td>
                      <td className="py-2.5 pr-3"><StatusBadge status={current} /></td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pickStr(o, ["payment_status", "payment_state"])} />
                      </td>
                      <td className="py-2.5 pr-3 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                        {formatMoneyMinor(pickNum(o, ["total_minor", "grand_total_minor", "amount_minor", "subtotal_minor"]))}
                      </td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex items-center justify-end gap-1.5">
                          <label className="sr-only" htmlFor={`status-${id}`}>New status for order {id}</label>
                          <select
                            id={`status-${id}`}
                            value={draftStatus[id] ?? current}
                            onChange={(e) => setDraftStatus((d) => ({ ...d, [id]: e.target.value }))}
                            className="rounded-md border border-line bg-white px-2 py-1.5 text-xs font-medium text-ink"
                          >
                            {FULFILLMENT_STATUSES.map((s) => (
                              <option key={s} value={s}>{s.replace(/_/g, " ")}</option>
                            ))}
                          </select>
                          <button type="button" className={btnSmall} disabled={busyId === id} onClick={() => void updateStatus(o)}>
                            {busyId === id ? <Spinner label="" /> : "Update"}
                          </button>
                        </span>
                      </td>
                    </tr>,
                    isOpen ? (
                      <tr key={`${id}-detail`} className="border-b border-line/60 bg-cream/60">
                        <td colSpan={7} className="px-3 py-3">
                          {items.length === 0 ? (
                            <p className="text-sm text-ink-soft">Line items were not included in this order payload.</p>
                          ) : (
                            <ul className="space-y-1.5 text-sm">
                              {items.map((it, j) => (
                                <li key={j} className="flex flex-wrap justify-between gap-2">
                                  <span className="text-ink">
                                    {localized(it, "title") || localized(it, "name") || pickStr(it, ["product_title", "sku"]) || "Item"}{" "}
                                    <span className="text-ink-soft">× {pickNum(it, ["quantity", "qty"]) ?? 1}</span>
                                  </span>
                                  <span className="font-medium text-ink tabular-nums">
                                    {formatMoneyMinor(pickNum(it, ["line_total_minor", "total_minor", "price_minor", "unit_price_minor"]))}
                                  </span>
                                </li>
                              ))}
                            </ul>
                          )}
                          <p className="mt-2 text-xs text-ink-soft">
                            Delivery: {pickStr(o, ["delivery_address", "address", "city"]) || "—"}
                            {pickStr(o, ["tracking_number"]) ? ` · Tracking ${pickStr(o, ["tracking_number"])}` : ""}
                          </p>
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
    </div>
  );
}
