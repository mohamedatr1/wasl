"use client";

import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";

const fields: FieldDef[] = [
  { key: "code", label: "Promo code", required: true, placeholder: "WELCOME10" },
  { key: "title", label: "Title", placeholder: "Welcome offer" },
  { key: "discount_type", label: "Discount type", type: "select", options: ["percent", "fixed_amount"], required: true },
  { key: "discount_bps", label: "Discount (%)", type: "percent", placeholder: "10" },
  { key: "discount_amount_minor", label: "Fixed amount (DA)", type: "money" },
  { key: "max_discount_minor", label: "Max discount (DA)", type: "money" },
  { key: "min_order_minor", label: "Minimum order (DA)", type: "money" },
  { key: "max_uses", label: "Max uses", type: "number" },
  { key: "starts_at", label: "Starts at", type: "datetime" },
  { key: "ends_at", label: "Ends at", type: "datetime" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "code", label: "Code" },
  { key: "title", label: "Campaign" },
  { key: "discount_type", label: "Type", hideOnMobile: true },
  { key: "discount_bps", label: "Discount", format: "percent" },
  { key: "discount_amount_minor", label: "Fixed (DA)", format: "money" },
  { key: "used_count", label: "Used", hideOnMobile: true },
  { key: "starts_at", label: "Starts", format: "date", hideOnMobile: true },
  { key: "ends_at", label: "Ends", format: "date", hideOnMobile: true },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminPromotionsPage() {
  return (
    <AdminCrud
      title="Promotions & campaigns"
      description="Platform-wide promo codes and campaign windows enforced at checkout."
      endpoint="/admin/promotions"
      fields={fields}
      columns={columns}
      createLabel="New promotion"
    />
  );
}
