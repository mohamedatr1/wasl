"use client";

import { useState } from "react";
import { api, qs, toPage } from "@/lib/api";
import { formatDate, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { actionLabel, actorLabel, entityLabel } from "@/lib/activity";
import { useAsync } from "@/lib/hooks";
import { useAuth } from "@/lib/auth";
import { Badge, Card, EmptyState, ErrorBanner, PageHeader, Pagination, TableSkeleton, tableCls, tableScrollCls } from "@/components/ui";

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
            <table className={`${tableCls} md:min-w-[760px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">When</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Actor</th>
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
                      <td className="hidden py-2.5 pr-3 whitespace-nowrap text-ink md:table-cell">{actorLabel(r, currentUser?.id ?? null)}</td>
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
                          title={entityLabel(r)}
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
