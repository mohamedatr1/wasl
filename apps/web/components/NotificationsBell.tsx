"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Bell } from "lucide-react";
import { api, toPage } from "@/lib/api";
import { formatDate, idOf, isRecord, pickStr, type AnyRecord } from "@/lib/format";

interface Notif {
  id: string;
  title: string;
  body: string;
  isRead: boolean;
  createdAt: string;
  orderId: string | null;
}

function orderIdOf(n: AnyRecord): string | null {
  const payload = isRecord(n.payload) ? n.payload : {};
  const fromPayload = payload.order_id ?? payload.orderId;
  if (fromPayload !== undefined && fromPayload !== null && fromPayload !== "") return String(fromPayload);
  const body = pickStr(n, ["body"]);
  const match = body.match(/VOR[A-Z0-9]+/i);
  return match ? match[0] : null;
}

export function NotificationsBell({ variant }: { variant: "seller" | "admin" }) {
  const router = useRouter();
  const [items, setItems] = useState<Notif[]>([]);
  const [unread, setUnread] = useState(0);
  const [open, setOpen] = useState(false);
  const wrapRef = useRef<HTMLDivElement>(null);

  const load = useCallback(async () => {
    try {
      const [listPayload, unreadPayload] = await Promise.all([
        api.get<unknown>("/notifications?page=1&limit=10"),
        api.get<unknown>("/notifications?unread_only=true&page=1&limit=1").catch(() => null),
      ]);
      const list = toPage<AnyRecord>(listPayload, 1, 10);
      setItems(
        list.items.map((n) => ({
          id: idOf(n),
          title: pickStr(n, ["title"]) || "Notification",
          body: pickStr(n, ["body"]),
          isRead: n.is_read === true,
          createdAt: typeof n.created_at === "string" ? n.created_at : "",
          orderId: orderIdOf(n),
        })),
      );
      setUnread(unreadPayload ? toPage<AnyRecord>(unreadPayload, 1, 1).total : list.items.filter((n) => n.is_read !== true).length);
    } catch {
      // Bell is non-critical chrome; keep the last known state.
    }
  }, []);

  useEffect(() => {
    void load();
    const t = setInterval(() => void load(), 60_000);
    return () => clearInterval(t);
  }, [load]);

  useEffect(() => {
    const onDown = (e: MouseEvent) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target as Node)) setOpen(false);
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setOpen(false);
    };
    document.addEventListener("mousedown", onDown);
    document.addEventListener("keydown", onKey);
    return () => {
      document.removeEventListener("mousedown", onDown);
      document.removeEventListener("keydown", onKey);
    };
  }, []);

  async function handleClick(n: Notif) {
    setOpen(false);
    if (!n.isRead && n.id) {
      setItems((prev) => prev.map((x) => (x.id === n.id ? { ...x, isRead: true } : x)));
      setUnread((c) => Math.max(0, c - 1));
      api.patch(`/notifications/${n.id}/read`, {}).catch(() => {});
    }
    if (n.orderId) {
      // orderId may be a numeric id or an order number — order detail routes take the numeric id when available.
      router.push(`/${variant}/orders/${n.orderId}`);
    }
  }

  return (
    <div ref={wrapRef} className="relative">
      <button
        type="button"
        aria-label={unread > 0 ? `Notifications, ${unread} unread` : "Notifications"}
        aria-expanded={open}
        onClick={() => {
          setOpen((v) => !v);
          if (!open) void load();
        }}
        className="relative rounded-lg border border-line bg-white p-2 text-ink transition hover:border-forest/40 hover:text-forest"
      >
        <Bell size={16} />
        {unread > 0 ? (
          <span className="absolute -top-1.5 -right-1.5 flex h-5 min-w-5 items-center justify-center rounded-full bg-terra px-1 text-[10px] font-bold text-white">
            {unread > 99 ? "99+" : unread}
          </span>
        ) : null}
      </button>

      {open ? (
        <div className="absolute top-full right-0 z-40 mt-2 w-80 max-w-[calc(100vw-2rem)] overflow-hidden rounded-xl border border-line bg-white shadow-xl">
          <div className="flex items-center justify-between border-b border-line px-4 py-3">
            <h2 className="text-sm font-bold text-ink">Notifications</h2>
            {unread > 0 ? <span className="text-xs font-semibold text-terra-dark">{unread} unread</span> : null}
          </div>
          {items.length === 0 ? (
            <p className="px-4 py-6 text-center text-sm text-ink-soft">No notifications yet.</p>
          ) : (
            <>
            <ul className="max-h-96 overflow-y-auto">
              {items.map((n) => (
                <li key={n.id}>
                  <button
                    type="button"
                    onClick={() => void handleClick(n)}
                    className="flex w-full gap-3 px-4 py-3 text-left transition hover:bg-cream"
                  >
                    <span
                      aria-hidden
                      className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${n.isRead ? "bg-line" : "bg-terra"}`}
                    />
                    <span className="min-w-0">
                      <span className={`block text-sm ${n.isRead ? "text-ink-soft" : "font-semibold text-ink"}`}>{n.title}</span>
                      {n.body ? <span className="block truncate text-xs text-ink-soft">{n.body}</span> : null}
                      {n.createdAt ? <span className="mt-0.5 block text-[11px] text-ink-soft">{formatDate(n.createdAt)}</span> : null}
                    </span>
                  </button>
                </li>
              ))}
            </ul>
            <Link
              href={`/${variant}/notifications`}
              onClick={() => setOpen(false)}
              className="block border-t border-line px-4 py-2.5 text-center text-sm font-semibold text-forest transition hover:bg-cream hover:text-terra-dark"
            >
              View all notifications
            </Link>
            </>
          )}
        </div>
      ) : null}
    </div>
  );
}
