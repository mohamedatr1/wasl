import { pickNum, type AnyRecord } from "./format";

/** Canonical order statuses (backend `Order.status`). */
export const CANONICAL_ORDER_STATUSES = [
  "pending_payment",
  "confirmed",
  "processing",
  "shipped",
  "delivered",
  "cancelled",
  "returned",
] as const;

/** Mirror of the backend VALID_TRANSITIONS map — the only legal moves. */
export const VALID_TRANSITIONS: Record<string, string[]> = {
  pending_payment: ["confirmed", "cancelled"],
  confirmed: ["processing", "shipped", "cancelled"],
  processing: ["shipped", "cancelled", "delivered"],
  shipped: ["delivered", "returned"],
  delivered: ["returned"],
  cancelled: [],
  returned: [],
};

/** Legacy dashboard spellings the backend normalizes server-side. */
const STATUS_ALIASES: Record<string, string> = {
  pending: "pending_payment",
  preparing: "processing",
  prepared: "processing",
  out_for_delivery: "shipped",
};

export function normalizeOrderStatus(status: string): string {
  const v = status.trim().toLowerCase();
  return STATUS_ALIASES[v] ?? v;
}

/** Legal next statuses from the order's current status ([] = terminal/unknown). */
export function validTransitions(current: string): string[] {
  return VALID_TRANSITIONS[normalizeOrderStatus(current)] ?? [];
}

/**
 * Refundable remainder for an order, in minor units:
 * backend `remaining_minor` if present, else total − `refunded_total_minor`,
 * else the order total (previous behavior).
 */
export function remainingRefundMinor(order: AnyRecord): number | undefined {
  const remaining = pickNum(order, ["remaining_minor"]);
  if (remaining !== undefined) return remaining;
  const total = pickNum(order, ["total_minor", "grand_total_minor", "amount_minor"]);
  const refunded = pickNum(order, ["refunded_total_minor"]);
  if (refunded !== undefined && total !== undefined) return Math.max(0, total - refunded);
  return total;
}
