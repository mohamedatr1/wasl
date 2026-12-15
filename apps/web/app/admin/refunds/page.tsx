"use client";

import { useState } from "react";
import Link from "next/link";
import { api, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, pickNum, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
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
  tableCls,
  tableScrollCls,
} from "@/components/ui";

export default function AdminRefundsPage() {
  const [refundsPage, setRefundsPage] = useState(1);
  const [returnsPage, setReturnsPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [pendingReturn, setPendingReturn] = useState<{ ret: AnyRecord; action: "approve" | "reject" } | null>(null);
  const limit = 20;

  const refunds = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`/admin/refunds${qs({ page: refundsPage, limit })}`), refundsPage, limit),
    [refundsPage],
  );
  const returns = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`/admin/returns${qs({ page: returnsPage, limit })}`), returnsPage, limit),
    [returnsPage],
  );

  async function confirmReturn() {
    if (!pendingReturn) return;
    const { ret, action } = pendingReturn;
    const id = idOf(ret);
    setBusyId(id);
    setActionError(null);
    setNotice(null);
    try {
      await api.post(`/admin/returns/${id}/${action}`, {});
      setNotice(action === "approve" ? "Return approved — the order is now marked returned." : "Return request rejected.");
      setPendingReturn(null);
      returns.reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Return action failed"));
      setPendingReturn(null);
    } finally {
      setBusyId(null);
    }
  }

  const returnLabel = pendingReturn
    ? pickStr(pendingReturn.ret, ["order_number"]) || idOf(pendingReturn.ret)
    : "";

  return (
    <div>
      <PageHeader
        title="Refunds & returns"
        description="Money returned to customers, and return requests awaiting a decision."
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={() => { refunds.reload(); returns.reload(); }} /></div>
      ) : null}
      {notice ? (
        <p role="status" className="mb-4 rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
          {notice}
        </p>
      ) : null}

      <Card className="overflow-hidden">
        <div className="border-b border-line px-4 py-3">
          <h2 className="text-sm font-bold text-ink">Refunds</h2>
          <p className="mt-0.5 text-xs text-ink-soft">Refunds issued against orders, newest first.</p>
        </div>
        <div className="p-4">
          {refunds.loading ? (
            <TableSkeleton rows={4} cols={5} />
          ) : refunds.error ? (
            <ErrorBanner error={refunds.error} onRetry={refunds.reload} title="Refunds unavailable" />
          ) : (refunds.data?.items ?? []).length === 0 ? (
            <EmptyState title="No refunds yet" description="Refunds issued from order pages will be listed here." />
          ) : (
            <div className={tableScrollCls}>
              <table className={`${tableCls} md:min-w-[720px]`}>
                <thead>
                  <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                    <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Amount</th>
                    <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Method</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Reason</th>
                    <th scope="col" className="pb-2 font-semibold">Date</th>
                  </tr>
                </thead>
                <tbody>
                  {(refunds.data?.items ?? []).map((r, i) => {
                    const id = idOf(r) || String(i);
                    const oid = pickStr(r, ["order_id"]);
                    return (
                      <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                        <td className="py-2.5 pr-3">
                          {oid ? (
                            <Link href={`/admin/orders/${oid}`} className="font-medium whitespace-nowrap text-forest hover:text-terra-dark hover:underline">
                              {pickStr(r, ["order_number"]) || `#${oid.slice(0, 8)}`}
                            </Link>
                          ) : (
                            <span className="text-ink-soft">—</span>
                          )}
                        </td>
                        <td className="py-2.5 pr-3 font-semibold whitespace-nowrap text-ink tabular-nums">
                          {formatMoneyMinor(pickNum(r, ["amount_minor"]))}
                        </td>
                        <td className="hidden py-2.5 pr-3 text-ink capitalize md:table-cell">{pickStr(r, ["method"]) || "—"}</td>
                        <td className="py-2.5 pr-3"><StatusBadge status={pickStr(r, ["status"])} /></td>
                        <td className="max-w-xs py-2.5 pr-3 text-ink-soft">{truncate(pickStr(r, ["reason"]), 80) || "—"}</td>
                        <td className="py-2.5 whitespace-nowrap text-ink-soft">{formatDate(r.created_at)}</td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </Card>
      {refunds.data && !refunds.error ? (
        <Pagination page={refunds.data.page} total={refunds.data.total} limit={refunds.data.limit} onPage={setRefundsPage} />
      ) : null}

      <Card className="mt-5 overflow-hidden">
        <div className="border-b border-line px-4 py-3">
          <h2 className="text-sm font-bold text-ink">Return requests</h2>
          <p className="mt-0.5 text-xs text-ink-soft">Approve to mark the order returned, or reject to keep it as-is.</p>
        </div>
        <div className="p-4">
          {returns.loading ? (
            <TableSkeleton rows={4} cols={5} />
          ) : returns.error ? (
            <ErrorBanner error={returns.error} onRetry={returns.reload} title="Returns unavailable" />
          ) : (returns.data?.items ?? []).length === 0 ? (
            <EmptyState title="No return requests" description="Return requests from customers will appear here for a decision." />
          ) : (
            <div className={tableScrollCls}>
              <table className={`${tableCls} md:min-w-[780px]`}>
                <thead>
                  <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                    <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Customer</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Reason</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Order total</th>
                    <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                    <th scope="col" className="pb-2 font-semibold text-right">Decision</th>
                  </tr>
                </thead>
                <tbody>
                  {(returns.data?.items ?? []).map((r, i) => {
                    const id = idOf(r) || String(i);
                    const status = pickStr(r, ["status"]);
                    const pendingDecision = status === "pending";
                    return (
                      <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                        <td className="py-2.5 pr-3">
                          {pickStr(r, ["order_id"]) ? (
                            <Link href={`/admin/orders/${pickStr(r, ["order_id"])}`} className="font-medium whitespace-nowrap text-forest hover:text-terra-dark hover:underline">
                              {pickStr(r, ["order_number"]) || `#${pickStr(r, ["order_id"]).slice(0, 8)}`}
                            </Link>
                          ) : (
                            <span className="text-ink-soft">—</span>
                          )}
                          <span className="block text-xs whitespace-nowrap text-ink-soft">{formatDate(r.created_at)}</span>
                        </td>
                        <td className="py-2.5 pr-3 text-ink">
                          {pickStr(r, ["customer_name"]) || "—"}
                          {pickStr(r, ["customer_email"]) ? (
                            <span className="block text-xs text-ink-soft">{pickStr(r, ["customer_email"])}</span>
                          ) : null}
                        </td>
                        <td className="max-w-xs py-2.5 pr-3 text-ink-soft">{truncate(pickStr(r, ["reason"]), 100) || "—"}</td>
                        <td className="py-2.5 pr-3 whitespace-nowrap text-ink tabular-nums">
                          {formatMoneyMinor(pickNum(r, ["total_minor"]))}
                        </td>
                        <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                        <td className="py-2.5 whitespace-nowrap">
                          {pendingDecision ? (
                            <span className="flex justify-end gap-1.5">
                              <button type="button" className={btnSmall} disabled={busyId === id} onClick={() => setPendingReturn({ ret: r, action: "approve" })}>
                                {busyId === id ? <Spinner label="" /> : "Approve"}
                              </button>
                              <button
                                type="button"
                                className="inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50"
                                disabled={busyId === id}
                                onClick={() => setPendingReturn({ ret: r, action: "reject" })}
                              >
                                Reject
                              </button>
                            </span>
                          ) : (
                            <span className="text-xs text-ink-soft">Decided</span>
                          )}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </Card>
      {returns.data && !returns.error ? (
        <Pagination page={returns.data.page} total={returns.data.total} limit={returns.data.limit} onPage={setReturnsPage} />
      ) : null}

      <ConfirmDialog
        open={pendingReturn !== null}
        title={pendingReturn?.action === "approve" ? "Approve this return?" : "Reject this return?"}
        description={
          pendingReturn?.action === "approve" ? (
            <>
              Approve the return for order <span className="font-semibold text-ink">{returnLabel}</span>? The order
              will be marked returned.
            </>
          ) : (
            <>
              Reject the return request for order <span className="font-semibold text-ink">{returnLabel}</span>? The
              order stays as it is.
            </>
          )
        }
        confirmLabel={pendingReturn?.action === "approve" ? "Approve return" : "Reject return"}
        danger={pendingReturn?.action === "reject"}
        busy={busyId !== null}
        onConfirm={() => void confirmReturn()}
        onCancel={() => setPendingReturn(null)}
      />
    </div>
  );
}
