"use client";

import { useRef, useState, type FormEvent } from "react";
import { api, ApiError } from "@/lib/api";
import { idOf, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { useConversationEvents } from "@/lib/useConversationEvents";
import {
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Spinner,
  btnPrimary,
  inputCls,
} from "@/components/ui";

interface ThreadData {
  conversation: AnyRecord;
  messages: AnyRecord[];
}

export default function SellerMessagesPage() {
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [draft, setDraft] = useState("");
  const [sending, setSending] = useState(false);
  const [sendError, setSendError] = useState<ApiError | null>(null);

  const list = useAsync(async () => {
    const r = await api.get<{ items: AnyRecord[] }>("/conversations");
    return r.items ?? [];
  }, []);

  const thread = useAsync(async () => {
    if (!selectedId) return null;
    return api.get<ThreadData>(`/conversations/${selectedId}`);
  }, [selectedId]);

  const selectedRef = useRef<string | null>(null);
  selectedRef.current = selectedId;
  const lastTypingSent = useRef(0);

  const { connected, typing } = useConversationEvents({
    onMessage: (data) => {
      if (String(data.conversation_id ?? "") === String(selectedRef.current ?? "")) thread.reload();
      list.reload();
    },
    onRead: (data) => {
      if (String(data.conversation_id ?? "") === String(selectedRef.current ?? "")) thread.reload();
    },
  });

  function onDraftChange(value: string) {
    setDraft(value);
    if (!selectedId) return;
    const now = Date.now();
    if (now - lastTypingSent.current > 2500) {
      lastTypingSent.current = now;
      api.post(`/conversations/${selectedId}/typing`).catch(() => {});
    }
  }

  async function onSend(e: FormEvent) {
    e.preventDefault();
    const body = draft.trim();
    if (!body || !selectedId) return;
    setSending(true);
    setSendError(null);
    try {
      await api.post(`/conversations/${selectedId}/messages`, { body });
      setDraft("");
      thread.reload();
      list.reload();
    } catch (err) {
      setSendError(err instanceof ApiError ? err : new ApiError("Could not send message"));
    } finally {
      setSending(false);
    }
  }

  const conv = thread.data?.conversation;
  const messages = thread.data?.messages ?? [];

  return (
    <div>
      <PageHeader
        title="Messages"
        description="Conversations with your customers about orders and products. Customers see your replies in the app and by notification."
        actions={
          <span
            className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-xs font-semibold ${
              connected ? "border-forest/30 bg-forest-soft text-forest-deep" : "border-line bg-white text-ink-soft"
            }`}
            title={connected ? "Live updates connected" : "Live updates reconnecting — message list still loads manually"}
          >
            <span className={`h-1.5 w-1.5 rounded-full ${connected ? "bg-forest" : "bg-ink-soft"}`} aria-hidden />
            {connected ? "Live" : "Connecting…"}
          </span>
        }
      />
      {list.error ? <ErrorBanner error={list.error} onRetry={list.reload} title="Messages unavailable" /> : null}
      <div className="grid gap-4 lg:grid-cols-[340px,1fr]">
        <Card className={`p-0 ${selectedId ? "hidden lg:block" : ""}`}>
          {list.loading ? (
            <div className="space-y-2 p-4" aria-busy="true">
              <div className="skeleton h-16 w-full" />
              <div className="skeleton h-16 w-full" />
              <div className="skeleton h-16 w-full" />
            </div>
          ) : (list.data ?? []).length === 0 ? (
            <div className="p-4">
              <EmptyState
                title="No messages yet"
                description="When a customer messages your store from an order or your storefront, the conversation appears here."
              />
            </div>
          ) : (
            <ul className="divide-y divide-line">
              {(list.data ?? []).map((c) => {
                const id = idOf(c);
                const name = pickStr(c, ["buyer_name"]) || "Customer";
                const last = (c.last_message as AnyRecord | undefined)?.body;
                const unread = typeof c.unread_count === "number" ? c.unread_count : 0;
                return (
                  <li key={id}>
                    <button
                      type="button"
                      onClick={() => setSelectedId(id)}
                      className={`flex w-full items-center gap-3 px-4 py-3 text-left transition hover:bg-sand ${selectedId === id ? "bg-forest-soft" : ""}`}
                    >
                      <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-forest-soft text-sm font-bold text-forest">
                        {name.slice(0, 1).toUpperCase()}
                      </span>
                      <span className="min-w-0 flex-1">
                        <span className="block truncate text-sm font-semibold text-ink">{name}</span>
                        <span className="block truncate text-xs text-ink-soft">
                          {pickStr(c, ["order_number"]) ? `${pickStr(c, ["order_number"])} · ` : ""}
                          {typeof last === "string" ? last : "—"}
                        </span>
                      </span>
                      {unread > 0 ? (
                        <span className="flex h-5 min-w-5 items-center justify-center rounded-full bg-terra px-1 text-[11px] font-bold text-white">
                          {unread}
                        </span>
                      ) : null}
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </Card>

        <Card className={`p-5 ${selectedId ? "" : "hidden lg:block"}`}>
          {!selectedId ? (
            <EmptyState
              title="Select a conversation"
              description="Choose a customer conversation to read and reply."
            />
          ) : thread.loading ? (
            <div className="space-y-2" aria-busy="true">
              <div className="skeleton h-12 w-2/3" />
              <div className="skeleton ml-auto h-12 w-1/2" />
              <div className="skeleton h-12 w-3/5" />
            </div>
          ) : thread.error ? (
            <ErrorBanner error={thread.error} onRetry={thread.reload} title="Conversation unavailable" />
          ) : (
            <div className="flex min-h-[420px] flex-col">
              <div className="mb-4 flex items-center gap-3 border-b border-line pb-3">
                <button type="button" className="text-sm font-semibold text-forest lg:hidden" onClick={() => setSelectedId(null)}>
                  ← All messages
                </button>
                <div className="min-w-0">
                  <p className="truncate font-semibold text-ink">
                    {conv ? pickStr(conv, ["buyer_name"]) || "Customer" : "Conversation"}
                  </p>
                  {conv && pickStr(conv, ["order_number"]) ? (
                    <p className="text-xs text-ink-soft">Order {pickStr(conv, ["order_number"])}</p>
                  ) : null}
                  {typing && String(typing.conversation_id) === String(selectedId) ? (
                    <p className="text-xs font-medium text-forest" aria-live="polite">
                      {typing.name || "Customer"} is typing…
                    </p>
                  ) : null}
                </div>
              </div>
              <div className="flex-1 space-y-2 overflow-y-auto pr-1">
                {messages.map((m) => {
                  const mine = conv ? String(m.sender_id) !== String(conv.buyer_id) : false;
                  return (
                    <div key={String(m.id)} className={`max-w-[78%] rounded-2xl px-3.5 py-2.5 text-sm leading-relaxed ${mine ? "ml-auto bg-forest text-white" : "mr-auto bg-sand text-ink"}`}>
                      {String(m.body ?? "")}
                      {mine ? (
                        <span className={`mt-1 block text-right text-[10px] font-semibold tracking-wide uppercase ${m.read_at ? "text-white/80" : "text-white/55"}`}>
                          {m.read_at ? "✓✓ Read" : "Sent"}
                        </span>
                      ) : null}
                    </div>
                  );
                })}
                {messages.length === 0 ? (
                  <p className="text-sm text-ink-soft">No messages yet in this conversation.</p>
                ) : null}
              </div>
              {sendError ? <div className="mt-3"><ErrorBanner error={sendError} title="Could not send" /></div> : null}
              <form onSubmit={onSend} className="mt-4 flex items-center gap-2 border-t border-line pt-4">
                <input
                  value={draft}
                  onChange={(e) => onDraftChange(e.target.value)}
                  className={inputCls}
                  placeholder="Write a reply…"
                  aria-label="Reply message"
                />
                <button type="submit" className={btnPrimary} disabled={sending || !draft.trim()}>
                  {sending ? <Spinner label="" /> : "Send"}
                </button>
              </form>
            </div>
          )}
        </Card>
      </div>
    </div>
  );
}
