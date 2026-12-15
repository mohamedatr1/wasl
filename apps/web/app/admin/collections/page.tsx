"use client";

import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";

const fields: FieldDef[] = [
  { key: "title_en", label: "Title (EN)", required: true },
  { key: "title_fr", label: "Title (FR)" },
  { key: "title_ar", label: "Title (AR)" },
  { key: "slug", label: "Slug", placeholder: "summer-essentials", required: true },
  { key: "description_en", label: "Description (EN)", type: "textarea" },
  { key: "description_fr", label: "Description (FR)", type: "textarea" },
  { key: "description_ar", label: "Description (AR)", type: "textarea" },
  { key: "image_url", label: "Cover image URL", type: "url" },
  { key: "product_ids", label: "Product IDs", placeholder: "id1, id2, id3", help: "Comma-separated product IDs included in this collection." },
  { key: "sort_order", label: "Sort order", type: "number" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "image_url", label: "Cover", format: "image" },
  { key: "title", label: "Collection" },
  { key: "slug", label: "Slug" },
  { key: "product_ids", label: "Products" },
  { key: "sort_order", label: "Order" },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminCollectionsPage() {
  return (
    <AdminCrud
      title="Featured collections"
      description="Curated collections surfaced on the storefront, including featured placements."
      endpoint="/admin/collections"
      fields={fields}
      columns={columns}
      createLabel="New collection"
    />
  );
}
