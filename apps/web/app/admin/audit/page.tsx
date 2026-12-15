"use client";

import { useState } from "react";
import { api, qs, toPage } from "@/lib/api";
import { formatDate, pickStr, truncate, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Badge, Card, EmptyState, ErrorBanner, PageHeader, Pagination, TableSkeleton } from "@/components/ui";

function actorLabel(row: AnyRecord): string {
  const actor = row.actor ?? row.user;
  if (actor && typeof actor === "object") {
    return pickStr(actor as AnyRecord, ["full_name", "name", "email"]) || "—";
  }
  return pickStr(row, ["actor_email", "actor_name", "user_email"]) || "System";
}

export default function AdminAuditPage() {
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
        description="Administrative actions recorded by the platform, newest first. Expand a row to inspect its payload."
      />
      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={8} cols={4} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Audit log unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No audit records yet" description="Administrative actions will be recorded here as they occur." />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[760px] text-left text-sm">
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
                  const entity = [pickStr(r, ["entity_type", "target_type", "model"]), pickStr(r, ["entity_id", "target_id"])]
                    .filter(Boolean)
                    .join(" ");
                  return [
                    <tr key={key} className="border-b border-line/60 hover:bg-cream/50">
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">{formatDate(r.created_at ?? r.timestamp)}</td>
                      <td className="py-2.5 pr-3 text-ink">{actorLabel(r)}</td>
                      <td className="py-2.5 pr-3">
                        <Badge tone="gray">{pickStr(r, ["action", "event", "operation"]) || "—"}</Badge>
                      </td>
                      <td className="py-2.5">
                        <button
                          type="button"
                          className="text-left font-medium text-forest hover:text-terra-dark"
                          aria-expanded={open}
                          onClick={() => setExpanded(open ? null : key)}
                        >
                          {truncate(entity || "—", 60)} {r.metadata || r.details || r.payload ? (open ? "▾" : "▸") : ""}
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
