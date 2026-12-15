import { pickStr, prettifyKey, type AnyRecord } from "./format";

/** Human labels for audit/activity rows (dashboard timeline + audit log). */

export function actorLabel(row: AnyRecord, currentUserId: string | null): string {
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
  "auth.refresh_reuse_detected": "Session security event",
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
  "admin.return_approved": "Return approved",
  "admin.return_rejected": "Return rejected",
  "order.cancelled": "Order cancelled",
  "order.return_requested": "Return requested",
};

export function actionLabel(action: string): string {
  if (ACTION_LABELS[action]) return ACTION_LABELS[action];
  const tail = action.split(".").pop() ?? action;
  const pretty = prettifyKey(tail);
  return pretty.charAt(0).toUpperCase() + pretty.slice(1).toLowerCase();
}

export function entityLabel(row: AnyRecord): string {
  const type = pickStr(row, ["entity_type", "target_type", "model"]);
  const rawId = pickStr(row, ["entity_id", "target_id"]);
  if (!type) return rawId || "—";
  const niceType = prettifyKey(type).toLowerCase();
  if (!rawId) return niceType;
  const short = rawId.length > 14 ? `#${rawId.slice(0, 8)}…` : `#${rawId}`;
  return `${niceType} ${short}`;
}

/** Timeline dot classes by order/status word. */
export function statusDotClass(status: string): string {
  const s = status.toLowerCase();
  if (/(delivered|completed|paid|active|approved|published)/.test(s)) return "bg-forest";
  if (/(cancel|reject|suspend|failed|returned|refunded|inactive)/.test(s)) return "bg-danger";
  if (/(pending|draft|processing|awaiting)/.test(s)) return "bg-[#C77414]";
  if (/(shipped|confirmed|prepared|out_for|in_transit)/.test(s)) return "bg-terra";
  return "bg-[#5B7183]";
}
