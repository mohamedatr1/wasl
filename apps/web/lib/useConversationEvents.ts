"use client";

import { useEffect, useRef, useState } from "react";
import { conversationStreamUrl } from "./api";
import { asRecord, type AnyRecord } from "./format";

export interface TypingEvent {
  conversation_id: string;
  name: string;
}

interface Handlers {
  enabled?: boolean;
  onMessage?: (data: AnyRecord) => void;
  onRead?: (data: AnyRecord) => void;
  onTyping?: (data: AnyRecord) => void;
}

/**
 * Subscribe to the API's SSE conversation stream (`message`, `typing`, `read`)
 * for the signed-in user. Reconnects with a fresh access token if the stream
 * drops. Returns connection state + the latest typing event (auto-clears
 * after 4s of silence; typing events are ephemeral by design).
 */
export function useConversationEvents(handlers: Handlers) {
  const handlersRef = useRef(handlers);
  handlersRef.current = handlers;
  const enabled = handlers.enabled !== false;
  const [connected, setConnected] = useState(false);
  const [typing, setTyping] = useState<TypingEvent | null>(null);
  const typingTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    if (!enabled || typeof window === "undefined") return;
    let closed = false;
    let es: EventSource | null = null;
    let retry: ReturnType<typeof setTimeout> | null = null;

    const connect = () => {
      const url = conversationStreamUrl();
      if (!url || closed) return;
      es = new EventSource(url);
      es.onopen = () => setConnected(true);
      es.onerror = () => {
        setConnected(false);
        es?.close();
        if (!closed) retry = setTimeout(connect, 3000);
      };
      const parse = (e: Event): AnyRecord | null => {
        try {
          return asRecord(JSON.parse((e as MessageEvent).data));
        } catch {
          return null;
        }
      };
      es.addEventListener("message", (e) => {
        const d = parse(e);
        if (d) handlersRef.current.onMessage?.(d);
      });
      es.addEventListener("read", (e) => {
        const d = parse(e);
        if (d) handlersRef.current.onRead?.(d);
      });
      es.addEventListener("typing", (e) => {
        const d = parse(e);
        if (!d) return;
        const cid = String(d.conversation_id ?? "");
        const name = String(d.name ?? "");
        setTyping({ conversation_id: cid, name });
        if (typingTimer.current) clearTimeout(typingTimer.current);
        typingTimer.current = setTimeout(() => setTyping(null), 4000);
        handlersRef.current.onTyping?.(d);
      });
    };

    connect();
    return () => {
      closed = true;
      if (retry) clearTimeout(retry);
      if (typingTimer.current) clearTimeout(typingTimer.current);
      es?.close();
    };
  }, [enabled]);

  return { connected, typing };
}
