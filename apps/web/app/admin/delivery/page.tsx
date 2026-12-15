"use client";

import { api, firstSuccess, ApiError } from "@/lib/api";
import { useAsync } from "@/lib/hooks";
import { AdminCrud, type ColumnDef, type FieldDef } from "@/components/AdminCrud";
import { ErrorBanner, PageHeader, TableSkeleton } from "@/components/ui";

const CANDIDATES = [
  "/admin/delivery-zones",
  "/admin/delivery/fees",
  "/admin/delivery-zones/fees",
  "/admin/shipping/zones",
];

const fields: FieldDef[] = [
  { key: "name", label: "Zone name", required: true, placeholder: "Algiers Centre" },
  { key: "name_en", label: "Name (EN)" },
  { key: "name_fr", label: "Name (FR)" },
  { key: "wilaya", label: "Wilaya / code", placeholder: "16 — Alger" },
  { key: "fee_minor", label: "Delivery fee (DA)", type: "money", required: true },
  { key: "free_over_minor", label: "Free over (DA)", type: "money", help: "Orders above this amount ship free. Leave 0 for never free." },
  { key: "estimated_days_min", label: "Min. days", type: "number" },
  { key: "estimated_days_max", label: "Max. days", type: "number" },
  { key: "is_active", label: "Active", type: "checkbox" },
];

const columns: ColumnDef[] = [
  { key: "name_en", label: "Zone" },
  { key: "name", label: "Name" },
  { key: "wilaya", label: "Wilaya" },
  { key: "fee_minor", label: "Fee", format: "money" },
  { key: "free_over_minor", label: "Free over", format: "money" },
  { key: "is_active", label: "Active", format: "bool" },
];

export default function AdminDeliveryPage() {
  const { data, loading, error, reload } = useAsync(async () => {
    const endpoint = await firstSuccess(
      CANDIDATES.map((path) => async () => {
        await api.get<unknown>(path);
        return path;
      }),
    );
    return endpoint;
  }, []);

  if (loading) {
    return (
      <div>
        <PageHeader title="Delivery zones & fees" description="Locating the delivery configuration endpoint…" />
        <TableSkeleton rows={5} cols={4} />
      </div>
    );
  }

  if (error || !data) {
    return (
      <div>
        <PageHeader
          title="Delivery zones & fees"
          description="Delivery zones determine shipping fees and free-shipping thresholds at checkout."
        />
        <ErrorBanner
          error={error ?? new ApiError("No delivery endpoint responded", { code: "not_found", status: 404 })}
          onRetry={reload}
          title="Delivery endpoint not found"
        />
        <p className="mt-3 text-sm text-ink-soft">
          Tried: {CANDIDATES.join(", ")}. None responded successfully, so zone management stays disabled rather
          than guessing another path. Once the backend exposes one of these routes, this screen manages it
          directly.
        </p>
      </div>
    );
  }

  return (
    <AdminCrud
      title="Delivery zones & fees"
      description={`Managing delivery zones via ${data}. Fees are entered in DA and sent as minor units.`}
      endpoint={data}
      fields={fields}
      columns={columns}
      createLabel="New zone"
    />
  );
}
