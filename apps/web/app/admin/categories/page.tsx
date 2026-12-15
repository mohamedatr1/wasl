"use client";

import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";

const fields: FieldDef[] = [
  { key: "name_en", label: "Name (EN)", required: true },
  { key: "name_fr", label: "Name (FR)" },
  { key: "name_ar", label: "Name (AR)" },
  { key: "slug", label: "Slug", placeholder: "electronics", help: "The category icon is chosen automatically from the slug." },
  { key: "description_en", label: "Description (EN)", type: "textarea" },
  { key: "description_fr", label: "Description (FR)", type: "textarea" },
  { key: "description_ar", label: "Description (AR)", type: "textarea" },
  { key: "image_url", label: "Image URL", type: "url" },
  { key: "sort_order", label: "Sort order", type: "number" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "icon", label: "Icon", format: "categoryIcon" },
  { key: "names", label: "Name" },
  { key: "slug", label: "Slug" },
  { key: "sort_order", label: "Order", hideOnMobile: true },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminCategoriesPage() {
  return (
    <AdminCrud
      title="Categories"
      description="Categories shoppers browse on the storefront, in English, French and Arabic."
      endpoint="/admin/categories"
      fields={fields}
      columns={columns}
      createLabel="New category"
    />
  );
}
