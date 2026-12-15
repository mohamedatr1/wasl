"use client";

import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";

// Aligned with the backend BrandIn schema (name/slug/logo_url/is_active).
const fields: FieldDef[] = [
  { key: "name", label: "Name", required: true },
  { key: "slug", label: "Slug", placeholder: "acme", required: true },
  { key: "logo_url", label: "Logo URL", type: "url" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "logo_url", label: "Logo", format: "image" },
  { key: "name", label: "Brand" },
  { key: "slug", label: "Slug", hideOnMobile: true },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminBrandsPage() {
  return (
    <AdminCrud
      title="Brands"
      description="Brands sellers can attach to their products."
      endpoint="/admin/brands"
      fields={fields}
      columns={columns}
      createLabel="New brand"
    />
  );
}
