"use client";

import { use } from "react";
import Link from "next/link";
import { api, firstSuccess, qs, toPage } from "@/lib/api";
import { idOf, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { ProductForm } from "@/components/ProductForm";
import { Card, ErrorBanner, PageHeader, btnGhost } from "@/components/ui";

export default function EditProductPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);

  const { data, loading, error, reload } = useAsync(async () => {
    try {
      const single = await api.get<unknown>(`/seller/products/${id}`);
      const rec = (single ?? {}) as AnyRecord;
      // Some APIs wrap the entity; unwrap a single-item envelope if present.
      if (typeof rec === "object" && rec !== null && !Array.isArray(rec) && "id" in rec) return rec;
      if (Array.isArray(rec)) return (rec[0] ?? {}) as AnyRecord;
      return rec;
    } catch {
      // Fallback: locate the product in the seller's list.
      return firstSuccess([
        async () => {
          const page = toPage<AnyRecord>(await api.get<unknown>(`/seller/products${qs({ page: 1, limit: 100 })}`), 1, 100);
          const found = page.items.find((p) => idOf(p) === id);
          if (!found) throw new Error("not found");
          return found;
        },
      ]);
    }
  }, [id]);

  return (
    <div>
      <PageHeader
        title="Edit product"
        description="Changes are saved to your store's catalog entry only."
        actions={
          <Link href="/seller/products" className={btnGhost}>
            ← Back to products
          </Link>
        }
      />

      {loading ? (
        <div className="space-y-3" aria-busy="true">
          <div className="skeleton h-40 w-full" />
          <div className="skeleton h-40 w-full" />
          <div className="skeleton h-40 w-full" />
        </div>
      ) : error ? (
        <div className="space-y-4">
          <ErrorBanner error={error} onRetry={reload} title="Could not load this product" />
          <Card className="p-4 text-sm text-ink-soft">
            The product may have been removed, or the single-product endpoint may be unavailable. You can return
            to the product list and open it again.
          </Card>
        </div>
      ) : (
        <ProductForm mode="edit" initial={data} />
      )}
    </div>
  );
}
