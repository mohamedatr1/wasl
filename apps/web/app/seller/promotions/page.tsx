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
  { key: "title", label: "Title" },
  { key: "discount_type", label: "Type" },
  { key: "discount_bps", label: "Discount", format: "percent" },
  { key: "starts_at", label: "Starts", format: "date", hideOnMobile: true },
  { key: "ends_at", label: "Ends", format: "date", hideOnMobile: true },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function SellerPromotionsPage() {
  return (
    <AdminCrud
      title="Promotions"
      description="Discount codes for your store. Customers apply them at checkout."
      endpoint="/seller/promotions"
      fields={fields}
      columns={columns}
      createLabel="New promotion"
    />
  );
}
