"use client";

import { useState, type FormEvent } from "react";
import { api, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, formatMoneyMinor, idOf, isRecord, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  EmptyState,
  ErrorBanner,
  Modal,
  PageHeader,
  Pagination,
  Spinner,
  StatCard,
  StatusBadge,
  TableSkeleton,
  btnDanger,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
  selectCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

const STATUS_FILTERS: Array<{ value: string; label: string }> = [
  { value: "", label: "All" },
  { value: "pending", label: "Pending" },
  { value: "approved", label: "Approved" },
  { value: "paid", label: "Paid" },
  { value: "rejected", label: "Rejected" },
];

export default function AdminPayoutsPage() {
  const [page, setPage] = useState(1);
  const [statusFilter, setStatusFilter] = useState("");
  const limit = 20;
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [paidTarget, setPaidTarget] = useState<AnyRecord | null>(null);
  const [rejectTarget, setRejectTarget] = useState<AnyRecord | null>(null);
  const [reference, setReference] = useState("");
  const [paidMethod, setPaidMethod] = useState("bank");
  const [paidNotes, setPaidNotes] = useState("");
  const [rejectReason, setRejectReason] = useState("");
  const [modalError, setModalError] = useState<ApiError | null>(null);

  const list = useAsync(async () => {
    const payload = await api.get<AnyRecord>(`/admin/payouts${qs({ page, limit, status: statusFilter || undefined })}`);
    return payload;
  }, [page, statusFilter]);

  const pageData = toPage<AnyRecord>(list.data, page, limit);
  const summary = list.data && isRecord(list.data.summary) ? list.data.summary : {};

  async function approve(payout: AnyRecord) {
    setActionError(null);
    setBusyId(idOf(payout));
    try {
      await api.post(`/admin/payouts/${idOf(payout)}/approve`);
      list.reload();
    } catch (err) {
      setActionError(err instanceof ApiError ? err : new ApiError("Could not approve payout"));
    } finally {
      setBusyId(null);
    }
  }

  function openPaid(payout: AnyRecord) {
    const details = isRecord(payout.payout_details) ? payout.payout_details : {};
    setPaidTarget(payout);
    setReference("");
    setPaidMethod(pickStr(details, ["method"]) || "bank");
    setPaidNotes("");
    setModalError(null);
  }

  async function submitPaid(e: FormEvent) {
    e.preventDefault();
    if (!paidTarget) return;
    setModalError(null);
    setBusyId(idOf(paidTarget));
    try {
      await api.post(`/admin/payouts/${idOf(paidTarget)}/mark-paid`, {
        reference: reference.trim(),
        method: paidMethod,
        notes: paidNotes.trim() || undefined,
      });
      setPaidTarget(null);
      list.reload();
    } catch (err) {
      setModalError(err instanceof ApiError ? err : new ApiError("Could not mark payout paid"));
    } finally {
      setBusyId(null);
    }
  }

  async function submitReject(e: FormEvent) {
    e.preventDefault();
    if (!rejectTarget) return;
    setModalError(null);
    setBusyId(idOf(rejectTarget));
    try {
      await api.post(`/admin/payouts/${idOf(rejectTarget)}/reject`, { reason: rejectReason.trim() });
      setRejectTarget(null);
      list.reload();
    } catch (err) {
      setModalError(err instanceof ApiError ? err : new ApiError("Could not reject payout"));
    } finally {
      setBusyId(null);
    }
  }

  const summaryCards = [
    { key: "pending_minor", label: "Pending", value: pickNum(summary, ["pending_minor"]) ?? 0 },
    { key: "approved_minor", label: "Approved", value: pickNum(summary, ["approved_minor"]) ?? 0 },
    { key: "paid_minor", label: "Paid out", value: pickNum(summary, ["paid_minor"]) ?? 0 },
    { key: "total_minor", label: "Total payouts", value: pickNum(summary, ["total_minor"]) ?? 0 },
  ];

  return (
    <div>
      <PageHeader
        title="Payouts"
        description="Approve seller settlements, mark bank/CCP transfers as paid with a reference, or reject payouts with a reason."
      />

      <div className="mb-5 grid grid-cols-2 gap-3 lg:grid-cols-4">
        {summaryCards.map((c) => (
          <StatCard key={c.key} label={c.label} value={formatMoneyMinor(c.value)} />
        ))}
      </div>

      <div className="mb-4 flex flex-wrap items-center gap-2" role="group" aria-label="Filter payouts by status">
        {STATUS_FILTERS.map((f) => (
          <button
            key={f.value || "all"}
            type="button"
            aria-pressed={statusFilter === f.value}
            onClick={() => {
              setStatusFilter(f.value);
              setPage(1);
            }}
            className={`rounded-full border px-3 py-1.5 text-xs font-semibold transition ${
              statusFilter === f.value
                ? "border-forest bg-forest text-white"
                : "border-line bg-white text-ink hover:border-forest/40 hover:text-forest"
            }`}
          >
            {f.label}
          </button>
        ))}
      </div>

      {actionError ? <div className="mb-4"><ErrorBanner error={actionError} onRetry={list.reload} title="Payout action failed" /></div> : null}

      <Card className="p-0">
        {list.loading ? (
          <div className="p-4"><TableSkeleton rows={6} cols={6} /></div>
        ) : list.error ? (
          <div className="p-4"><ErrorBanner error={list.error} onRetry={list.reload} title="Payouts unavailable" /></div>
        ) : pageData.items.length === 0 ? (
          <div className="p-4">
            <EmptyState
              title="No payouts found"
              description={statusFilter ? "No payouts with this status." : "Seller payouts appear here once delivered orders settle."}
            />
          </div>
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[900px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="px-4 py-3 font-semibold">Store</th>
                  <th scope="col" className="px-3 py-3 font-semibold">Order</th>
                  <th scope="col" className="px-3 py-3 text-right font-semibold">Amount</th>
                  <th scope="col" className="px-3 py-3 font-semibold">Status</th>
                  <th scope="col" className="px-3 py-3 font-semibold">Payout details</th>
                  <th scope="col" className="px-4 py-3 font-semibold">Actions</th>
                </tr>
              </thead>
              <tbody>
                {pageData.items.map((p, i) => {
                  const id = idOf(p);
                  const status = pickStr(p, ["status"]).toLowerCase();
                  const details = isRecord(p.payout_details) ? p.payout_details : {};
                  const busy = busyId === id;
                  return (
                    <tr key={id || i} className="border-b border-line/60 last:border-0 hover:bg-cream/50 align-top">
                      <td className="px-4 py-3">
                        <span className="block font-medium text-ink">{pickStr(p, ["store_name"]) || "—"}</span>
                        <span className="block text-xs text-ink-soft">{pickStr(p, ["seller_email"])}</span>
                      </td>
                      <td className="px-3 py-3 whitespace-nowrap text-ink">
                        {pickStr(p, ["order_number"]) || (pickStr(p, ["order_id"]) ? `#${pickStr(p, ["order_id"])}` : "—")}
                        <span className="block text-xs text-ink-soft">{formatDate(p.created_at)}</span>
                      </td>
                      <td className="px-3 py-3 text-right font-semibold whitespace-nowrap tabular-nums text-ink">
                        {formatMoneyMinor(pickNum(p, ["amount_minor"]))}
                      </td>
                      <td className="px-3 py-3">
                        <StatusBadge status={status} />
                        {p.paid_at ? <span className="mt-1 block text-xs text-ink-soft">Paid {formatDate(p.paid_at)}</span> : null}
                        {pickStr(p, ["reference"]) ? <span className="mt-1 block text-xs text-ink-soft">Ref {pickStr(p, ["reference"])}</span> : null}
                        {pickStr(p, ["notes"]) ? <span className="mt-1 block max-w-[180px] text-xs text-ink-soft">{pickStr(p, ["notes"])}</span> : null}
                      </td>
                      <td className="px-3 py-3 text-sm text-ink">
                        {pickStr(details, ["account_name"]) ? (
                          <>
                            <span className="block font-medium">{pickStr(details, ["method"]).toUpperCase()} · {pickStr(details, ["account_name"])}</span>
                            <span className="block text-xs text-ink-soft">
                              {pickStr(details, ["account_number"])}
                              {pickStr(details, ["bank_name"]) ? ` · ${pickStr(details, ["bank_name"])}` : ""}
                            </span>
                          </>
                        ) : (
                          <span className="text-ink-soft">Not provided</span>
                        )}
                      </td>
                      <td className="px-4 py-3">
                        {status === "pending" || status === "approved" ? (
                          <div className="flex flex-wrap gap-1.5">
                            {status === "pending" ? (
                              <button type="button" className={btnSmall} disabled={busy} onClick={() => approve(p)}>
                                Approve
                              </button>
                            ) : null}
                            <button type="button" className={btnPrimary} disabled={busy} onClick={() => openPaid(p)}>
                              Mark paid
                            </button>
                            <button type="button" className={btnDanger} disabled={busy} onClick={() => { setRejectTarget(p); setRejectReason(""); setModalError(null); }}>
                              Reject
                            </button>
                          </div>
                        ) : (
                          <span className="text-xs text-ink-soft">{status === "paid" ? "Settled" : "Closed"}</span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>
      {list.data && !list.error ? <Pagination page={pageData.page} total={pageData.total} limit={pageData.limit} onPage={setPage} /> : null}

      <Modal open={!!paidTarget} title="Mark payout as paid" onClose={() => setPaidTarget(null)}>
        {modalError ? <div className="mb-3"><ErrorBanner error={modalError} title="Could not mark paid" /></div> : null}
        <form onSubmit={submitPaid} className="space-y-4">
          <p className="text-sm text-ink-soft">
            {paidTarget ? `${pickStr(paidTarget, ["store_name"])} — ${formatMoneyMinor(pickNum(paidTarget, ["amount_minor"]))}` : ""}
          </p>
          <div>
            <label htmlFor="payout-reference" className={labelCls}>Transfer reference</label>
            <input
              id="payout-reference"
              value={reference}
              onChange={(e) => setReference(e.target.value)}
              className={inputCls}
              placeholder="e.g. CCP-2026-00123"
              required
              autoFocus
            />
          </div>
          <div>
            <label htmlFor="payout-paid-method" className={labelCls}>Paid via</label>
            <select id="payout-paid-method" value={paidMethod} onChange={(e) => setPaidMethod(e.target.value)} className={selectCls}>
              <option value="bank">Bank transfer</option>
              <option value="ccp">CCP</option>
            </select>
          </div>
          <div>
            <label htmlFor="payout-paid-notes" className={labelCls}>Notes (optional)</label>
            <input id="payout-paid-notes" value={paidNotes} onChange={(e) => setPaidNotes(e.target.value)} className={inputCls} />
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" className={btnSmall} onClick={() => setPaidTarget(null)}>Cancel</button>
            <button type="submit" className={btnPrimary} disabled={busyId !== null || reference.trim().length < 2}>
              {busyId ? <Spinner label="Saving…" /> : "Confirm paid"}
            </button>
          </div>
        </form>
      </Modal>

      <Modal open={!!rejectTarget} title="Reject payout" onClose={() => setRejectTarget(null)}>
        {modalError ? <div className="mb-3"><ErrorBanner error={modalError} title="Could not reject payout" /></div> : null}
        <form onSubmit={submitReject} className="space-y-4">
          <p className="text-sm text-ink-soft">
            {rejectTarget ? `${pickStr(rejectTarget, ["store_name"])} — ${formatMoneyMinor(pickNum(rejectTarget, ["amount_minor"]))}` : ""}
          </p>
          <div>
            <label htmlFor="payout-reject-reason" className={labelCls}>Reason</label>
            <input
              id="payout-reject-reason"
              value={rejectReason}
              onChange={(e) => setRejectReason(e.target.value)}
              className={inputCls}
              placeholder="Why is this payout rejected?"
              autoFocus
            />
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" className={btnSmall} onClick={() => setRejectTarget(null)}>Cancel</button>
            <button type="submit" className={btnDanger} disabled={busyId !== null}>
              {busyId ? <Spinner label="Saving…" /> : "Reject payout"}
            </button>
          </div>
        </form>
      </Modal>
    </div>
  );
}
