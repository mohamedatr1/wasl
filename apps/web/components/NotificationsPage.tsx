"use client";

import { useState } from "react";
import Link from "next/link";
import { Bell } from "lucide-react";
import { api, toPage, ApiError } from "@/lib/api";
import { formatDate, idOf, isRecord, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Card, EmptyState, ErrorBanner, PageHeader, Pagination, btnGhost } from "./ui";
import { cn } from "./cn";

export function NotificationsPage({ variant }: { variant: "seller" | "admin" }) {
  const [page, setPage] = useState(1);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`/notifications?page=${page}&limit=${limit}`), page, limit),
    [page],
  );

  const items = data?.items ?? [];
  const unread = items.filter((n) => n.is_read !== true);

  async function markRead(n: AnyRecord) {
    const id = idOf(n);
    if (!id || n.is_read === true) return;
    try {
      await api.patch(`/notifications/${id}/read`, {});
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Could not mark as read"));
    }
  }

  async function markAllRead() {
    setActionError(null);
    try {
      for (const n of unread) {
        const id = idOf(n);
        if (id) await api.patch(`/notifications/${id}/read`, {}).catch(() => {});
      }
      reload();
    } catch {
      setActionError(new ApiError("Could not mark all as read"));
    }
  }

  function orderHref(n: AnyRecord): string | null {
    const payload = isRecord(n.payload) ? n.payload : {};
    const oid = payload.order_id ?? payload.orderId;
    return oid !== undefined && oid !== null && oid !== "" ? `/${variant}/orders/${oid}` : null;
  }

  return (
    <div>
      <PageHeader
        title="Notifications"
        description="Updates about your orders and store activity."
        actions={
          unread.length > 0 ? (
            <button type="button" className={btnGhost} onClick={() => void markAllRead()}>
              Mark all as read
            </button>
          ) : undefined
        }
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <Card className="overflow-hidden">
        {loading ? (
          <div className="space-y-2 p-4" aria-busy="true">
            <div className="skeleton h-14 w-full" />
            <div className="skeleton h-14 w-full" />
            <div className="skeleton h-14 w-full" />
          </div>
        ) : error ? (
          <div className="p-4">
            <ErrorBanner error={error} onRetry={reload} title="Notifications unavailable" />
          </div>
        ) : items.length === 0 ? (
          <div className="p-4">
            <EmptyState
              title="No notifications yet"
              description="Order updates and store activity will appear here."
              icon={<Bell size={20} />}
            />
          </div>
        ) : (
          <ul className="divide-y divide-line/60">
            {items.map((n, i) => {
              const id = idOf(n) || String(i);
              const read = n.is_read === true;
              const href = orderHref(n);
              const inner = (
                <>
                  <span aria-hidden className={cn("mt-1.5 h-2 w-2 shrink-0 rounded-full", read ? "bg-line" : "bg-terra")} />
                  <span className="min-w-0 flex-1">
                    <span className={`block text-sm ${read ? "text-ink-soft" : "font-semibold text-ink"}`}>
                      {pickStr(n, ["title"]) || "Notification"}
                    </span>
                    {pickStr(n, ["body"]) ? <span className="block text-sm text-ink-soft">{pickStr(n, ["body"])}</span> : null}
                    <span className="mt-0.5 block text-xs text-ink-soft">{formatDate(n.created_at)}</span>
                  </span>
                </>
              );
              return (
                <li key={id}>
                  {href ? (
                    <Link
                      href={href}
                      onClick={() => void markRead(n)}
                      className="flex gap-3 px-4 py-3 transition hover:bg-cream"
                    >
                      {inner}
                    </Link>
                  ) : (
                    <button
                      type="button"
                      onClick={() => void markRead(n)}
                      className="flex w-full gap-3 px-4 py-3 text-left transition hover:bg-cream"
                    >
                      {inner}
                    </button>
                  )}
                </li>
              );
            })}
          </ul>
        )}
      </Card>

      {data && !error ? <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} /> : null}
    </div>
  );
}
