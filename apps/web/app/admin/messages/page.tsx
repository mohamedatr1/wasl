"use client";

import { useState } from "react";
import { api } from "@/lib/api";
import { idOf, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

export default function AdminMessagesPage() {
  const [selectedId, setSelectedId] = useState<string | null>(null);

  const list = useAsync(async () => {
    const r = await api.get<{ items: AnyRecord[] }>("/admin/conversations");
    return r.items ?? [];
  }, []);

  const thread = useAsync(async () => {
    if (!selectedId) return null;
    return api.get<{ conversation: AnyRecord; messages: AnyRecord[] }>(`/conversations/${selectedId}`);
  }, [selectedId]);

  return (
    <div>
      <PageHeader
        title="Messages"
        description="All buyer–seller conversations for moderation. Open a conversation to read it in full."
      />
      {list.error ? <ErrorBanner error={list.error} onRetry={list.reload} title="Messages unavailable" /> : null}

      <Card className="p-0">
        {list.loading ? (
          <div className="space-y-2 p-4" aria-busy="true">
            <div className="skeleton h-10 w-full" />
            <div className="skeleton h-10 w-full" />
            <div className="skeleton h-10 w-full" />
          </div>
        ) : (list.data ?? []).length === 0 ? (
          <div className="p-4">
            <EmptyState title="No conversations yet" description="Buyer–seller conversations will appear here." />
          </div>
        ) : (
          <div className={tableScrollCls}>
            <table className={tableCls}>
              <thead>
                <tr>
                  <th scope="col">Customer</th>
                  <th scope="col" className="hidden md:table-cell">Store</th>
                  <th scope="col" className="hidden lg:table-cell">Order</th>
                  <th scope="col">Last message</th>
                </tr>
              </thead>
              <tbody>
                {(list.data ?? []).map((c, i) => {
                  const id = idOf(c) || String(i);
                  const last = (c.last_message as AnyRecord | undefined)?.body;
                  return (
                    <tr
                      key={id}
                      className={`cursor-pointer ${selectedId === id ? "bg-forest-soft" : ""}`}
                      onClick={() => setSelectedId(id)}
                    >
                      <td className="font-medium text-ink">{pickStr(c, ["buyer_name"]) || "—"}</td>
                      <td className="hidden md:table-cell">{pickStr(c, ["store_name"]) || "—"}</td>
                      <td className="hidden lg:table-cell">{pickStr(c, ["order_number"]) || "—"}</td>
                      <td className="max-w-[320px] truncate text-ink-soft">{typeof last === "string" ? last : "—"}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>

      {selectedId ? (
        <Card className="mt-4 p-5">
          {thread.loading ? (
            <div className="space-y-2" aria-busy="true">
              <div className="skeleton h-10 w-2/3" />
              <div className="skeleton h-10 w-1/2" />
            </div>
          ) : thread.error ? (
            <ErrorBanner error={thread.error} onRetry={thread.reload} title="Conversation unavailable" />
          ) : (
            <div className="space-y-2">
              <p className="text-sm font-semibold text-ink">
                {thread.data ? pickStr(thread.data.conversation, ["buyer_name"]) : ""} ↔{" "}
                {thread.data ? pickStr(thread.data.conversation, ["store_name"]) : ""}
              </p>
              {(thread.data?.messages ?? []).map((m) => {
                const fromBuyer = thread.data && String(m.sender_id) === String(thread.data.conversation.buyer_id);
                return (
                  <div
                    key={String(m.id)}
                    className={`max-w-[78%] rounded-2xl px-3.5 py-2.5 text-sm leading-relaxed ${fromBuyer ? "mr-auto bg-sand text-ink" : "ml-auto bg-forest text-white"}`}
                  >
                    <span className="mb-0.5 block text-[10px] font-bold tracking-wide uppercase opacity-70">
                      {fromBuyer ? "Customer" : "Seller"}
                    </span>
                    {String(m.body ?? "")}
                  </div>
                );
              })}
              {(thread.data?.messages ?? []).length === 0 ? (
                <p className="text-sm text-ink-soft">No messages in this conversation.</p>
              ) : null}
            </div>
          )}
        </Card>
      ) : null}
    </div>
  );
}
