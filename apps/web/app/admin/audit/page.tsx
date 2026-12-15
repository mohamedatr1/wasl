"use client";

import { useState } from "react";
import { api, qs, toPage } from "@/lib/api";
import { formatDate, pickStr, prettifyKey, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { useAuth } from "@/lib/auth";
import { Badge, Card, EmptyState, ErrorBanner, PageHeader, Pagination, TableSkeleton, tableCls, tableScrollCls } from "@/components/ui";

function actorLabel(row: AnyRecord, currentUserId: string | null): string {
  const actor = row.actor ?? row.user;
  if (actor && typeof actor === "object") {
    return pickStr(actor as AnyRecord, ["full_name", "name", "email"]) || "—";
  }
  const named = pickStr(row, ["actor_email", "actor_name", "user_email"]);
  if (named) return named;
  const actorId = row.actor_id;
  if (actorId === undefined || actorId === null || actorId === "") return "System";
  if (currentUserId && String(actorId) === currentUserId) return "You";
  return `User #${actorId}`;
}

const ACTION_LABELS: Record<string, string> = {
  "auth.login": "Signed in",
  "auth.logout": "Signed out",
  "checkout.completed": "Checkout completed",
  "seller.order_status": "Order status updated",
  "seller.product_updated": "Product updated",
  "admin.seller_approved": "Seller approved",
  "admin.seller_suspended": "Seller suspended",
  "admin.seller_status": "Seller status changed",
  "admin.product_moderated": "Product moderated",
  "admin.brand_created": "Brand created",
  "admin.brand_updated": "Brand updated",
  "admin.brand_deleted": "Brand deleted",
  "admin.delivery_zone_created": "Delivery zone created",
  "admin.delivery_zone_updated": "Delivery zone updated",
  "admin.delivery_zone_deleted": "Delivery zone deleted",
};

function actionLabel(action: string): string {
  if (ACTION_LABELS[action]) return ACTION_LABELS[action];
  const tail = action.split(".").pop() ?? action;
  const pretty = prettifyKey(tail);
  return pretty.charAt(0).toUpperCase() + pretty.slice(1).toLowerCase();
}

function entityLabel(row: AnyRecord): string {
  const type = pickStr(row, ["entity_type", "target_type", "model"]);
  const rawId = pickStr(row, ["entity_id", "target_id"]);
  if (!type) return rawId || "—";
  const niceType = prettifyKey(type).toLowerCase();
  if (!rawId) return niceType;
  // Long ids (checkout groups etc.) show a short reference instead of the full hash.
  const short = rawId.length > 14 ? `#${rawId.slice(0, 8)}…` : `#${rawId}`;
  return `${niceType} ${short}`;
}

export default function AdminAuditPage() {
  const { user: currentUser } = useAuth();
  const [page, setPage] = useState(1);
  const [expanded, setExpanded] = useState<string | null>(null);
  const limit = 25;

  const { data, loading, error, reload } = useAsync(
    async () =>
      toPage<AnyRecord>(
        await api.get<unknown>(`/admin/audit-logs${qs({ page, limit })}`),
        page,
        limit,
      ),
    [page],
  );

  return (
    <div>
      <PageHeader
        title="Audit log"
        description="Every administrative action across the marketplace, newest first. Select a row to see its details."
      />
      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={8} cols={4} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Audit log unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No audit records yet" description="Administrative actions will be recorded here as they occur." />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} min-w-[760px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">When</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Actor</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Action</th>
                  <th scope="col" className="pb-2 font-semibold">Entity</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((r, i) => {
                  const key = String(r.id ?? i);
                  const open = expanded === key;
                  const rawAction = pickStr(r, ["action", "event", "operation"]);
                  return [
                    <tr key={key} className="border-b border-line/60 hover:bg-cream/50">
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">{formatDate(r.created_at ?? r.timestamp)}</td>
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink">{actorLabel(r, currentUser?.id ?? null)}</td>
                      <td className="py-2.5 pr-3">
                        <Badge tone="gray">
                          <span title={rawAction || undefined}>{rawAction ? actionLabel(rawAction) : "—"}</span>
                        </Badge>
                      </td>
                      <td className="py-2.5">
                        <button
                          type="button"
                          className="text-left font-medium text-forest hover:text-terra-dark"
                          aria-expanded={open}
                          onClick={() => setExpanded(open ? null : key)}
                        >
                          {truncate(entityLabel(r), 60)} {r.metadata || r.details || r.payload ? (open ? "▾" : "▸") : ""}
                        </button>
                      </td>
                    </tr>,
                    open ? (
                      <tr key={`${key}-detail`} className="border-b border-line/60 bg-cream/60">
                        <td colSpan={4} className="px-3 py-3">
                          <pre className="thin-scroll max-h-64 overflow-auto rounded-lg bg-white p-3 text-xs text-ink">
                            {JSON.stringify(r.metadata ?? r.details ?? r.payload ?? r, null, 2)}
                          </pre>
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
