"use client";

import { useEffect, useState, type FormEvent } from "react";
import { api, qs, toPage, ApiError } from "@/lib/api";
import { asRecord, formatDate, formatMoneyMinor, idOf, isRecord, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Pagination,
  Spinner,
  StatCard,
  StatusBadge,
  TableSkeleton,
  btnPrimary,
  inputCls,
  labelCls,
  selectCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

interface PayoutDetailsForm {
  method: string;
  account_name: string;
  account_number: string;
  bank_name: string;
  notes: string;
}

export default function SellerPayoutsPage() {
  const [page, setPage] = useState(1);
  const limit = 20;
  const [details, setDetails] = useState<PayoutDetailsForm>({
    method: "bank",
    account_name: "",
    account_number: "",
    bank_name: "",
    notes: "",
  });
  const [savingDetails, setSavingDetails] = useState(false);
  const [detailsError, setDetailsError] = useState<ApiError | null>(null);
  const [detailsSaved, setDetailsSaved] = useState(false);

  const { data, loading, error, reload } = useAsync(async () => {
    const payload = await api.get<AnyRecord>(`/seller/payouts${qs({ page, limit })}`);
    return payload;
  }, [page]);

  const pageData = toPage<AnyRecord>(data, page, limit);
  const summary = data && isRecord(data.summary) ? data.summary : {};
  const savedDetails = data && isRecord(data.payout_details) ? data.payout_details : null;

  useEffect(() => {
    if (!savedDetails) return;
    setDetails({
      method: pickStr(savedDetails, ["method"]) || "bank",
      account_name: pickStr(savedDetails, ["account_name"]),
      account_number: pickStr(savedDetails, ["account_number"]),
      bank_name: pickStr(savedDetails, ["bank_name"]),
      notes: pickStr(savedDetails, ["notes"]),
    });
  }, [savedDetails]);

  async function saveDetails(e: FormEvent) {
    e.preventDefault();
    setSavingDetails(true);
    setDetailsError(null);
    setDetailsSaved(false);
    try {
      await api.put("/seller/payout-details", {
        method: details.method,
        account_name: details.account_name.trim(),
        account_number: details.account_number.trim(),
        bank_name: details.bank_name.trim() || undefined,
        notes: details.notes.trim() || undefined,
      });
      setDetailsSaved(true);
      reload();
    } catch (err) {
      setDetailsError(err instanceof ApiError ? err : new ApiError("Could not save payout details"));
    } finally {
      setSavingDetails(false);
    }
  }

  const summaryCards: Array<{ key: string; label: string; value: number }> = [
    { key: "pending_minor", label: "Pending", value: pickNum(summary, ["pending_minor"]) ?? 0 },
    { key: "approved_minor", label: "Approved", value: pickNum(summary, ["approved_minor"]) ?? 0 },
    { key: "paid_minor", label: "Paid out", value: pickNum(summary, ["paid_minor"]) ?? 0 },
    { key: "total_minor", label: "Total earnings", value: pickNum(summary, ["total_minor"]) ?? 0 },
  ];
  const detailsConfigured = savedDetails?.configured === true;

  return (
    <div>
      <PageHeader
        title="Payouts"
        description="Settlements for your store's sales. Payouts are created for delivered orders, approved by an admin, then marked paid with a transfer reference."
      />

      <div className="mb-5 grid grid-cols-2 gap-3 lg:grid-cols-4">
        {summaryCards.map((c) => (
          <StatCard key={c.key} label={c.label} value={formatMoneyMinor(c.value)} />
        ))}
      </div>

      <Card className="mb-5 p-5">
        <div className="mb-1 flex flex-wrap items-center justify-between gap-2">
          <h2 className="text-sm font-bold tracking-wide text-ink uppercase">Payout details</h2>
          <StatusBadge status={detailsConfigured ? "configured" : "pending"} />
        </div>
        <p className="mb-4 text-sm text-ink-soft">
          Where should WASL send your money? Add your bank (RIB) or CCP account so admins can settle approved payouts.
        </p>
        {detailsError ? <div className="mb-3"><ErrorBanner error={detailsError} title="Could not save payout details" /></div> : null}
        {detailsSaved ? (
          <p role="status" className="mb-3 rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
            Payout details saved.
          </p>
        ) : null}
        <form onSubmit={saveDetails} className="grid gap-4 md:grid-cols-2">
          <div>
            <label htmlFor="payout-method" className={labelCls}>Method</label>
            <select
              id="payout-method"
              value={details.method}
              onChange={(e) => setDetails((d) => ({ ...d, method: e.target.value }))}
              className={selectCls}
            >
              <option value="bank">Bank transfer (RIB)</option>
              <option value="ccp">CCP (Algérie Poste)</option>
            </select>
          </div>
          <div>
            <label htmlFor="payout-bank" className={labelCls}>Bank / office name</label>
            <input
              id="payout-bank"
              value={details.bank_name}
              onChange={(e) => setDetails((d) => ({ ...d, bank_name: e.target.value }))}
              className={inputCls}
              placeholder={details.method === "ccp" ? "e.g. Alger Centre" : "e.g. BNA"}
            />
          </div>
          <div>
            <label htmlFor="payout-name" className={labelCls}>Account holder name</label>
            <input
              id="payout-name"
              value={details.account_name}
              onChange={(e) => setDetails((d) => ({ ...d, account_name: e.target.value }))}
              className={inputCls}
              placeholder="Full name on the account"
              required
            />
          </div>
          <div>
            <label htmlFor="payout-number" className={labelCls}>
              {details.method === "ccp" ? "CCP account number" : "Bank RIB / account number"}
            </label>
            <input
              id="payout-number"
              value={details.account_number}
              onChange={(e) => setDetails((d) => ({ ...d, account_number: e.target.value }))}
              className={inputCls}
              placeholder={details.method === "ccp" ? "0012345678 12" : "20-digit RIB"}
              required
            />
          </div>
          <div className="md:col-span-2">
            <label htmlFor="payout-notes" className={labelCls}>Notes for the finance team (optional)</label>
            <input
              id="payout-notes"
              value={details.notes}
              onChange={(e) => setDetails((d) => ({ ...d, notes: e.target.value }))}
              className={inputCls}
              placeholder="Anything the admin should know"
            />
          </div>
          <div className="md:col-span-2">
            <button type="submit" className={btnPrimary} disabled={savingDetails || !details.account_name.trim() || !details.account_number.trim()}>
              {savingDetails ? <Spinner label="Saving…" /> : "Save payout details"}
            </button>
          </div>
        </form>
      </Card>

      <h2 className="mb-2 text-sm font-bold tracking-wide text-ink uppercase">Payout history</h2>
      {loading ? (
        <Card className="p-4">
          <TableSkeleton rows={6} cols={5} />
        </Card>
      ) : error ? (
        <Card className="p-4">
          <ErrorBanner error={error} onRetry={reload} title="Payouts unavailable" />
        </Card>
      ) : pageData.items.length === 0 ? (
        <EmptyState
          title="No payouts yet"
          description="Payouts are created automatically once an order is delivered."
        />
      ) : (
        <Card className="p-4">
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[760px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Order</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Created</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Reference</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold lg:table-cell">Paid</th>
                  <th scope="col" className="pb-2 text-right font-semibold">Amount</th>
                </tr>
              </thead>
              <tbody>
                {pageData.items.map((p, i) => (
                  <tr key={idOf(p) || i} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                    <td className="py-2.5 pr-3 font-medium whitespace-nowrap text-ink">
                      {pickStr(p, ["order_number"]) || (pickStr(p, ["order_id"]) ? `Order #${pickStr(p, ["order_id"])}` : `Payout #${idOf(p).slice(0, 8)}`)}
                    </td>
                    <td className="hidden py-2.5 pr-3 whitespace-nowrap text-ink-soft md:table-cell">{formatDate(p.created_at)}</td>
                    <td className="py-2.5 pr-3"><StatusBadge status={pickStr(p, ["status", "state"])} /></td>
                    <td className="hidden py-2.5 pr-3 text-ink md:table-cell">
                      {pickStr(p, ["reference"]) || "—"}
                      {p.method ? <span className="block text-xs text-ink-soft">{String(p.method)}</span> : null}
                    </td>
                    <td className="hidden py-2.5 pr-3 whitespace-nowrap text-ink-soft lg:table-cell">
                      {p.paid_at ? formatDate(p.paid_at) : "—"}
                    </td>
                    <td className="py-2.5 text-right font-semibold whitespace-nowrap text-ink tabular-nums">
                      {formatMoneyMinor(pickNum(p, ["amount_minor", "total_minor", "net_minor", "gross_minor"]))}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </Card>
      )}
      {data && !error ? <Pagination page={pageData.page} total={pageData.total} limit={pageData.limit} onPage={setPage} /> : null}
    </div>
  );
}
