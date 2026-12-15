"use client";

import Link from "next/link";
import { useState } from "react";
import { ArrowLeft, CreditCard, ExternalLink, MapPin, Package, Truck, User as UserIcon } from "lucide-react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import {
  daToMinor,
  formatDate,
  formatMoneyMinor,
  idOf,
  isRecord,
  localized,
  pickNum,
  pickStr,
  prettifyKey,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { normalizeOrderStatus, remainingRefundMinor, validTransitions } from "@/lib/orderStatus";
import { statusDotClass } from "@/lib/activity";
import {
  Card,
  ConfirmDialog,
  ErrorBanner,
  PageHeader,
  Spinner,
  StatusBadge,
  btnGhost,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
  tableCls,
  tableScrollCls,
} from "./ui";
import { cn } from "./cn";

interface TimelineEvent {
  id: string;
  status: string;
  location: string;
  note: string;
  at: string;
}

function variantLabel(v: unknown): string {
  if (typeof v === "string" && v.trim()) return v;
  if (isRecord(v)) {
    const name = pickStr(v, ["name", "title"]);
    const parts: string[] = [];
    for (const [k, val] of Object.entries(v)) {
      if (val === null || val === undefined || val === "" || k === "id" || k === "sku") continue;
      if (isRecord(val)) {
        for (const [sk, sv] of Object.entries(val)) {
          if (sv !== null && sv !== undefined && sv !== "") parts.push(`${prettifyKey(sk)}: ${String(sv)}`);
        }
      } else if (k !== "name" && k !== "title") {
        parts.push(`${prettifyKey(k)}: ${String(val)}`);
      }
    }
    return [name, ...parts].filter(Boolean).join(" · ");
  }
  return "";
}

function itemTitle(it: AnyRecord): string {
  for (const key of ["title", "title_snapshot"]) {
    const v = it[key];
    if (typeof v === "string" && v.trim()) return v;
    if (isRecord(v)) {
      const nested = pickStr(v, ["name", "title", "en"]);
      if (nested) return nested;
    }
  }
  return localized(it, "title") || localized(it, "name") || pickStr(it, ["product_title", "sku"]) || "Item";
}

function paymentMethodLabel(method: string): string {
  const m = method.toLowerCase();
  if (m === "cod" || m.includes("cash")) return "Cash on delivery";
  if (m === "sandbox") return "Sandbox (test) payment";
  if (m === "card") return "Card";
  if (!m) return "—";
  return prettifyKey(m);
}

function SectionTitle({ icon, children }: { icon: React.ReactNode; children: React.ReactNode }) {
  return (
    <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
      <span className="text-forest" aria-hidden>{icon}</span>
      {children}
    </h3>
  );
}

export function OrderDetail({ variant, orderRef }: { variant: "seller" | "admin"; orderRef: string }) {
  const [notice, setNotice] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [busy, setBusy] = useState(false);
  const [pendingStatus, setPendingStatus] = useState<string | null>(null);
  const [pendingRefund, setPendingRefund] = useState(false);
  const [refundAmount, setRefundAmount] = useState("");
  const [refundReason, setRefundReason] = useState("");

  const isNumeric = /^\d+$/.test(orderRef);
  const listPath = variant === "seller" ? "/seller/orders" : "/admin/orders";
  const backHref = variant === "seller" ? "/seller/orders" : "/admin/orders";

  const { data, loading, error, reload } = useAsync(async () => {
    let numericId = orderRef;
    if (!isNumeric) {
      const list = toPage<AnyRecord>(await api.get<unknown>(`${listPath}?page=1&limit=100`), 1, 100).items;
      const found = list.find((o) => pickStr(o, ["order_number", "reference"]) === orderRef);
      if (!found) throw new ApiError("Order not found", { status: 404, code: "not_found" });
      numericId = idOf(found);
    }
    const order = (await api.get<unknown>(`/orders/${numericId}`)) as AnyRecord;
    const tracking = await api.get<unknown>(`/orders/${numericId}/tracking`).catch(() => null);
    const refunds =
      variant === "admin"
        ? await api.get<unknown>(`/admin/refunds${qs({ order_id: numericId, page: 1, limit: 20 })}`).catch(() => null)
        : null;
    return { order, tracking: tracking as AnyRecord | null, refunds };
  }, [orderRef, variant]);

  const order = (data?.order ?? {}) as AnyRecord;
  const orderNumber = pickStr(order, ["order_number", "reference"]) || orderRef;
  const currentStatus = pickStr(order, ["fulfillment_status", "status"]);
  const targets = validTransitions(currentStatus);

  const shipment = isRecord(order.shipment) ? order.shipment : {};
  const trackingEvents: AnyRecord[] = Array.isArray((data?.tracking as AnyRecord | null)?.events)
    ? ((data?.tracking as AnyRecord).events as AnyRecord[])
    : Array.isArray(shipment.events)
      ? (shipment.events as AnyRecord[])
      : [];
  const events: TimelineEvent[] = trackingEvents
    .map((e, i) => ({
      id: String(e.id ?? i),
      status: pickStr(e, ["status"]) || currentStatus,
      location: pickStr(e, ["location"]),
      note: pickStr(e, ["note"]),
      at: typeof e.created_at === "string" ? e.created_at : "",
    }))
    .sort((a, b) => a.at.localeCompare(b.at));
  if (events.length === 0 && order.created_at) {
    events.push({
      id: "placed",
      status: currentStatus || "pending_payment",
      location: "",
      note: "Order placed",
      at: typeof order.created_at === "string" ? order.created_at : "",
    });
  }

  const items: AnyRecord[] = Array.isArray(order.items) ? (order.items as AnyRecord[]) : [];
  const customer: AnyRecord = isRecord(order.user)
    ? order.user
    : isRecord(order.customer)
      ? (order.customer as AnyRecord)
      : isRecord(order.buyer)
        ? (order.buyer as AnyRecord)
        : {};
  const address: AnyRecord = isRecord(order.address_snapshot)
    ? order.address_snapshot
    : isRecord(order.address)
      ? (order.address as AnyRecord)
      : {};
  const payments: AnyRecord[] = Array.isArray(order.payments) ? (order.payments as AnyRecord[]) : [];

  const refundRows: AnyRecord[] = data?.refunds ? toPage<AnyRecord>(data.refunds, 1, 20).items : [];
  const completedRefunds = refundRows
    .filter((r) => pickStr(r, ["status"]).toLowerCase() === "completed")
    .reduce((s, r) => s + (pickNum(r, ["amount_minor"]) ?? 0), 0);
  const totalMinor = pickNum(order, ["total_minor"]);
  const remainingMinor =
    variant === "admin" && totalMinor !== undefined
      ? Math.max(0, totalMinor - completedRefunds)
      : remainingRefundMinor(order);
  const discountMinor = pickNum(order, ["discount_minor"]) ?? 0;
  const deliveryFeeMinor =
    pickNum(shipment, ["delivery_fee_minor"]) ?? pickNum(order, ["delivery_fee_minor"]) ?? 0;

  async function applyStatus(next: string) {
    const id = idOf(order);
    setBusy(true);
    setActionError(null);
    setNotice(null);
    try {
      if (variant === "seller") {
        await api.patch(`/seller/orders/${id}/status`, { status: next, fulfillment_status: next });
      } else {
        await firstSuccess([
          () => api.patch(`/admin/orders/${id}/status`, { status: next, fulfillment_status: next }),
          () => api.patch(`/admin/orders/${id}`, { status: next, fulfillment_status: next }),
        ]);
      }
      setNotice(`Order status updated to “${next.replace(/_/g, " ")}”.`);
      setPendingStatus(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Status update failed"));
      setPendingStatus(null);
    } finally {
      setBusy(false);
    }
  }

  async function applyRefund() {
    const id = idOf(order);
    const amountMinor = refundAmount.trim() ? daToMinor(refundAmount) : remainingMinor;
    setBusy(true);
    setActionError(null);
    setNotice(null);
    try {
      await firstSuccess([
        () =>
          api.post(`/admin/orders/${id}/refund`, {
            amount_minor: amountMinor,
            reason: refundReason || "Refund issued from administration",
          }),
        () =>
          api.post(`/admin/refunds`, {
            order_id: id,
            amount_minor: amountMinor,
            reason: refundReason || "Refund issued from administration",
          }),
      ]);
      setNotice(`Refund of ${formatMoneyMinor(amountMinor)} recorded for this order.`);
      setPendingRefund(false);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Refund failed"));
      setPendingRefund(false);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <PageHeader
        title={orderNumber}
        description={
          loading
            ? "Loading order…"
            : `Placed ${formatDate(order.created_at)} · ${currentStatus.replace(/_/g, " ") || "—"}`
        }
        actions={
          <Link href={backHref} className={btnGhost}>
            <ArrowLeft size={15} aria-hidden /> Back to orders
          </Link>
        }
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}
      {notice ? (
        <p role="status" className="mb-4 rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
          {notice}
        </p>
      ) : null}

      {loading ? (
        <div className="grid gap-5 lg:grid-cols-3" aria-busy="true">
          <div className="space-y-5 lg:col-span-2">
            <div className="skeleton h-48 w-full" />
            <div className="skeleton h-40 w-full" />
          </div>
          <div className="space-y-5">
            <div className="skeleton h-32 w-full" />
            <div className="skeleton h-32 w-full" />
          </div>
        </div>
      ) : error ? (
        <Card className="p-5">
          <ErrorBanner error={error} onRetry={reload} title="Order unavailable" />
          <p className="mt-3 text-sm text-ink-soft">
            This order couldn't be loaded. It may belong to another store or account, or no longer exist.
          </p>
        </Card>
      ) : (
        <div className="grid items-start gap-5 lg:grid-cols-3">
          {/* Main column */}
          <div className="space-y-5 lg:col-span-2">
            <Card className="overflow-hidden">
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-line px-4 py-3">
                <SectionTitle icon={<Package size={16} />}>Items</SectionTitle>
                <StatusBadge status={currentStatus} />
              </div>
              {items.length === 0 ? (
                <p className="px-4 py-6 text-sm text-ink-soft">No line items were included with this order.</p>
              ) : (
                <div className={tableScrollCls}>
                  <table className={`${tableCls} md:min-w-[520px]`}>
                    <thead>
                      <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                        <th scope="col" className="px-4 py-2 font-semibold">Item</th>
                        <th scope="col" className="px-4 py-2 font-semibold">Qty</th>
                        <th scope="col" className="hidden px-4 py-2 font-semibold md:table-cell">Unit price</th>
                        <th scope="col" className="px-4 py-2 text-right font-semibold">Total</th>
                      </tr>
                    </thead>
                    <tbody>
                      {items.map((it, i) => {
                        const variantText = variantLabel(it.variant_snapshot ?? it.variant);
                        return (
                          <tr key={idOf(it) || i} className="border-b border-line/60 last:border-0">
                            <td className="px-4 py-2.5">
                              <span className="font-medium text-ink">{itemTitle(it)}</span>
                              {variantText ? <span className="block text-xs text-ink-soft">{variantText}</span> : null}
                              {pickStr(it, ["sku", "sku_snapshot"]) ? (
                                <span className="block text-xs text-ink-soft">{pickStr(it, ["sku", "sku_snapshot"])}</span>
                              ) : null}
                            </td>
                            <td className="px-4 py-2.5 text-ink tabular-nums">{pickNum(it, ["quantity", "qty"]) ?? 1}</td>
                            <td className="hidden px-4 py-2.5 whitespace-nowrap text-ink tabular-nums md:table-cell">
                              {formatMoneyMinor(pickNum(it, ["unit_price_minor", "price_minor"]))}
                            </td>
                            <td className="px-4 py-2.5 text-right whitespace-nowrap font-medium text-ink tabular-nums">
                              {formatMoneyMinor(pickNum(it, ["total_minor", "line_total_minor", "price_minor"]))}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )}
              <dl className="space-y-1.5 border-t border-line px-4 py-3 text-sm">
                <div className="flex justify-between">
                  <dt className="text-ink-soft">Subtotal</dt>
                  <dd className="tabular-nums text-ink">{formatMoneyMinor(pickNum(order, ["subtotal_minor"]))}</dd>
                </div>
                {discountMinor > 0 ? (
                  <div className="flex justify-between">
                    <dt className="text-ink-soft">Discount{pickStr(order, ["coupon_code"]) ? ` (${pickStr(order, ["coupon_code"])})` : ""}</dt>
                    <dd className="tabular-nums text-terra-dark">−{formatMoneyMinor(discountMinor)}</dd>
                  </div>
                ) : null}
                <div className="flex justify-between">
                  <dt className="text-ink-soft">Delivery fee</dt>
                  <dd className="tabular-nums text-ink">{formatMoneyMinor(deliveryFeeMinor)}</dd>
                </div>
                <div className="flex justify-between border-t border-line pt-2 text-base font-bold">
                  <dt className="text-ink">Total</dt>
                  <dd className="tabular-nums text-ink">{formatMoneyMinor(totalMinor)}</dd>
                </div>
              </dl>
            </Card>

            <Card className="p-4">
              <SectionTitle icon={<Truck size={16} />}>Delivery timeline</SectionTitle>
              {events.length === 0 ? (
                <p className="mt-3 text-sm text-ink-soft">No delivery events recorded yet.</p>
              ) : (
                <ol className="relative mt-4 ml-2 space-y-4 border-l-2 border-line pl-6">
                  {events.map((ev, i) => (
                    <li key={ev.id} className="relative">
                      <span
                        aria-hidden
                        className={cn(
                          "absolute top-1 -left-[31px] h-3 w-3 rounded-full ring-2 ring-white",
                          i === events.length - 1 ? statusDotClass(ev.status) : "bg-line",
                        )}
                      />
                      <p className="text-sm font-medium text-ink">
                        {ev.status.replace(/_/g, " ")}
                        {ev.location ? <span className="font-normal text-ink-soft"> · {ev.location}</span> : null}
                      </p>
                      {ev.note ? <p className="text-sm text-ink-soft">{ev.note}</p> : null}
                      {ev.at ? <p className="text-xs text-ink-soft">{formatDate(ev.at)}</p> : null}
                    </li>
                  ))}
                </ol>
              )}
            </Card>
          </div>

          {/* Side column */}
          <div className="space-y-5">
            {targets.length > 0 ? (
              <Card className="p-4">
                <SectionTitle icon={<Package size={16} />}>Update status</SectionTitle>
                <p className="mt-1.5 text-sm text-ink-soft">Move this order to its next step.</p>
                <div className="mt-3 flex flex-wrap gap-1.5">
                  {targets.map((t) => (
                    <button key={t} type="button" className={btnSmall} disabled={busy} onClick={() => setPendingStatus(t)}>
                      {t.replace(/_/g, " ")}
                    </button>
                  ))}
                </div>
              </Card>
            ) : (
              <Card className="p-4">
                <SectionTitle icon={<Package size={16} />}>Status</SectionTitle>
                <p className="mt-1.5 text-sm text-ink-soft">
                  This order is {currentStatus.replace(/_/g, " ") || "—"} and can't move to another status.
                </p>
              </Card>
            )}

            {variant === "admin" ? (
              <Card className="p-4">
                <SectionTitle icon={<CreditCard size={16} />}>Refund</SectionTitle>
                <p className="mt-1.5 text-sm text-ink-soft">
                  Remaining refundable: <span className="font-semibold text-ink tabular-nums">{formatMoneyMinor(remainingMinor)}</span>
                </p>
                <div className="mt-3">
                  <label htmlFor="refund-amount" className={labelCls}>Amount (DA)</label>
                  <input
                    id="refund-amount"
                    type="text"
                    inputMode="decimal"
                    value={refundAmount}
                    onChange={(e) => setRefundAmount(e.target.value)}
                    className={inputCls}
                    placeholder={remainingMinor !== undefined ? String(remainingMinor / 100) : "0"}
                  />
                </div>
                <div className="mt-3">
                  <label htmlFor="refund-reason" className={labelCls}>Reason</label>
                  <input
                    id="refund-reason"
                    value={refundReason}
                    onChange={(e) => setRefundReason(e.target.value)}
                    className={inputCls}
                    placeholder="e.g. Damaged item"
                  />
                </div>
                <button
                  type="button"
                  className={`${btnPrimary} mt-4 w-full`}
                  disabled={busy || remainingMinor === 0}
                  onClick={() => setPendingRefund(true)}
                >
                  {busy ? <Spinner label="Working…" /> : remainingMinor === 0 ? "Fully refunded" : "Issue refund"}
                </button>
                {refundRows.length > 0 ? (
                  <ul className="mt-3 space-y-1.5 border-t border-line pt-3 text-sm">
                    {refundRows.map((r, i) => (
                      <li key={idOf(r) || i} className="flex items-center justify-between gap-2">
                        <span className="tabular-nums text-ink">{formatMoneyMinor(pickNum(r, ["amount_minor"]))}</span>
                        <StatusBadge status={pickStr(r, ["status"])} />
                      </li>
                    ))}
                  </ul>
                ) : null}
              </Card>
            ) : null}

            <Card className="p-4">
              <SectionTitle icon={<UserIcon size={16} />}>Customer</SectionTitle>
              <dl className="mt-3 space-y-1.5 text-sm">
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Name</dt>
                  <dd className="text-right font-medium text-ink">
                    {pickStr(customer, ["full_name", "name"]) || pickStr(order, ["customer_name"]) || "—"}
                  </dd>
                </div>
                {pickStr(customer, ["email"]) || pickStr(order, ["customer_email"]) ? (
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Email</dt>
                    <dd className="truncate text-right text-ink">{pickStr(customer, ["email"]) || pickStr(order, ["customer_email"])}</dd>
                  </div>
                ) : null}
                {pickStr(customer, ["phone"]) ? (
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Phone</dt>
                    <dd className="text-right text-ink tabular-nums">{pickStr(customer, ["phone"])}</dd>
                  </div>
                ) : null}
              </dl>
            </Card>

            <Card className="p-4">
              <SectionTitle icon={<MapPin size={16} />}>Delivery address</SectionTitle>
              {pickStr(address, ["address_line"]) || pickStr(order, ["delivery_address"]) ? (
                <div className="mt-2 text-sm text-ink">
                  <p>{pickStr(address, ["full_name"]) || pickStr(customer, ["full_name", "name"])}</p>
                  <p className="text-ink-soft">
                    {[
                      pickStr(address, ["address_line"]),
                      pickStr(address, ["commune"]),
                      [pickStr(address, ["wilaya_code"]), pickStr(address, ["wilaya"])].filter(Boolean).join(" — "),
                    ]
                      .filter(Boolean)
                      .join(", ") || pickStr(order, ["delivery_address"])}
                  </p>
                  {pickStr(address, ["phone"]) ? <p className="text-ink-soft tabular-nums">{pickStr(address, ["phone"])}</p> : null}
                  {(() => {
                    const lat = pickNum(address, ["lat", "latitude"]) ?? pickNum(shipment, ["lat", "latitude"]);
                    const lng =
                      pickNum(address, ["lng", "lon", "longitude"]) ?? pickNum(shipment, ["lng", "lon", "longitude"]);
                    const query =
                      lat !== undefined && lng !== undefined
                        ? `${lat},${lng}`
                        : encodeURIComponent(
                            [
                              pickStr(address, ["address_line"]),
                              pickStr(address, ["commune"]),
                              pickStr(address, ["wilaya"]),
                            ]
                              .filter(Boolean)
                              .join(", "),
                          );
                    return (
                      <span className="mt-2 block">
                        {lat !== undefined && lng !== undefined ? (
                          <span className="mb-1 block text-xs text-ink-soft tabular-nums">
                            GPS {lat}, {lng}
                          </span>
                        ) : null}
                        <a
                          href={`https://www.google.com/maps/search/?api=1&query=${query}`}
                          target="_blank"
                          rel="noreferrer"
                          className="inline-flex items-center gap-1 text-sm font-semibold text-forest hover:text-terra-dark"
                        >
                          Open in Maps <ExternalLink size={13} aria-hidden />
                        </a>
                      </span>
                    );
                  })()}
                </div>
              ) : (
                <p className="mt-2 text-sm text-ink-soft">No delivery address recorded for this order.</p>
              )}
            </Card>

            <Card className="p-4">
              <SectionTitle icon={<CreditCard size={16} />}>Payment</SectionTitle>
              <dl className="mt-3 space-y-1.5 text-sm">
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Method</dt>
                  <dd className="font-medium text-ink">{paymentMethodLabel(pickStr(order, ["payment_method"]))}</dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Status</dt>
                  <dd><StatusBadge status={pickStr(order, ["payment_status"])} /></dd>
                </div>
                {payments.length > 0 ? (
                  <div className="border-t border-line pt-2">
                    {payments.map((pmt, i) => (
                      <div key={idOf(pmt) || i} className="flex justify-between gap-3 py-0.5">
                        <span className="text-ink-soft">
                          {paymentMethodLabel(pickStr(pmt, ["method"]))}
                          {pickStr(pmt, ["provider_ref"]) ? <span className="block text-xs">{pickStr(pmt, ["provider_ref"])}</span> : null}
                        </span>
                        <span className="text-right">
                          <span className="block font-medium text-ink tabular-nums">{formatMoneyMinor(pickNum(pmt, ["amount_minor"]))}</span>
                          <StatusBadge status={pickStr(pmt, ["status"])} />
                        </span>
                      </div>
                    ))}
                  </div>
                ) : null}
                {pickStr(order, ["coupon_code"]) ? (
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Promo code</dt>
                    <dd className="font-medium text-ink">{pickStr(order, ["coupon_code"])}</dd>
                  </div>
                ) : null}
              </dl>
            </Card>

            <Card className="p-4">
              <SectionTitle icon={<Truck size={16} />}>Shipment</SectionTitle>
              {Object.keys(shipment).length > 0 ? (
                <dl className="mt-3 space-y-1.5 text-sm">
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Carrier</dt>
                    <dd className="text-right font-medium text-ink">
                      {(pickStr(shipment, ["carrier"]) || pickStr(order, ["carrier"])).replace(/\s*\(demo\)\s*$/i, "") || "—"}
                    </dd>
                  </div>
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Tracking</dt>
                    <dd className="text-right font-medium break-all text-ink">
                      {pickStr(shipment, ["tracking_code"]) || pickStr(order, ["tracking_number", "tracking_code"]) || "—"}
                    </dd>
                  </div>
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Status</dt>
                    <dd><StatusBadge status={pickStr(shipment, ["status"]) || pickStr(order, ["shipment_status"])} /></dd>
                  </div>
                  {pickStr(shipment, ["wilaya"]) ? (
                    <div className="flex justify-between gap-3">
                      <dt className="text-ink-soft">Wilaya</dt>
                      <dd className="text-right text-ink">{pickStr(shipment, ["wilaya"])}</dd>
                    </div>
                  ) : null}
                </dl>
              ) : (
                <p className="mt-2 text-sm text-ink-soft">No shipment recorded yet.</p>
              )}
            </Card>
          </div>
        </div>
      )}

      <ConfirmDialog
        open={pendingStatus !== null}
        title="Update order status?"
        description={
          pendingStatus ? (
            <>
              Set order <span className="font-semibold text-ink">{orderNumber}</span> to “
              {pendingStatus.replace(/_/g, " ")}”.
            </>
          ) : null
        }
        confirmLabel="Update status"
        busy={busy}
        onConfirm={() => pendingStatus && void applyStatus(pendingStatus)}
        onCancel={() => setPendingStatus(null)}
      />
      <ConfirmDialog
        open={pendingRefund}
        title="Issue this refund?"
        description={
          <>
            Refund{" "}
            <span className="font-semibold text-ink">
              {formatMoneyMinor(refundAmount.trim() ? daToMinor(refundAmount) : remainingMinor)}
            </span>{" "}
            for order <span className="font-semibold text-ink">{orderNumber}</span>. This records a refund against
            the order.
          </>
        }
        confirmLabel="Issue refund"
        busy={busy}
        onConfirm={() => void applyRefund()}
        onCancel={() => setPendingRefund(false)}
      />
    </div>
  );
}
