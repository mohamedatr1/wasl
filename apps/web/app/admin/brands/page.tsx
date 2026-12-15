"use client";

import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";

const fields: FieldDef[] = [
  { key: "name_en", label: "Name (EN)", required: true },
  { key: "name_fr", label: "Name (FR)" },
  { key: "name_ar", label: "Name (AR)" },
  { key: "slug", label: "Slug", placeholder: "acme" },
  { key: "description_en", label: "Description (EN)", type: "textarea" },
  { key: "description_fr", label: "Description (FR)", type: "textarea" },
  { key: "description_ar", label: "Description (AR)", type: "textarea" },
  { key: "logo_url", label: "Logo URL", type: "url" },
  { key: "website_url", label: "Website URL", type: "url" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "logo_url", label: "Logo", format: "image" },
  { key: "name", label: "Brand" },
  { key: "slug", label: "Slug" },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminBrandsPage() {
  return (
    <AdminCrud
      title="Brands"
      description="Brands sellers can attach to their products."
      endpoint="/admin/brands"
      listEndpoint="/brands"
      fields={fields}
      columns={columns}
      createLabel="New brand"
    />
  );
}
