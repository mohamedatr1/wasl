"use client";

import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";

const fields: FieldDef[] = [
  { key: "title_en", label: "Title (EN)", required: true },
  { key: "title_fr", label: "Title (FR)" },
  { key: "title_ar", label: "Title (AR)" },
  { key: "image_url", label: "Image URL", type: "url", required: true, help: "Paste the web address of the banner image." },
  { key: "link_url", label: "Click URL", type: "url", placeholder: "/collections/sale" },
  { key: "sort_order", label: "Sort order", type: "number" },
  { key: "starts_at", label: "Starts at", type: "datetime" },
  { key: "ends_at", label: "Ends at", type: "datetime" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "image_url", label: "Image", format: "image" },
  { key: "title", label: "Title" },
  { key: "link_url", label: "Link", hideOnMobile: true },
  { key: "starts_at", label: "Starts", format: "date" },
  { key: "ends_at", label: "Ends", format: "date" },
  { key: "sort_order", label: "Order", hideOnMobile: true },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminBannersPage() {
  return (
    <AdminCrud
      title="Banners"
      description="Homepage and campaign banners shown to shoppers, ordered by sort order."
      endpoint="/admin/banners"
      fields={fields}
      columns={columns}
      createLabel="New banner"
    />
  );
}
