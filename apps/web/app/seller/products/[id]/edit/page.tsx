"use client";

import { use } from "react";
import Link from "next/link";
import { api, firstSuccess, qs, toPage } from "@/lib/api";
import { idOf, localized, pickNum, pickStr, productPricePair, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { ProductForm } from "@/components/ProductForm";
import { Card, ErrorBanner, MediaImg, PageHeader, PriceCell, Stars, StatusBadge, btnGhost } from "@/components/ui";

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
        <>
          <ProductSummary product={data} />
          <div className="mt-5">
            <ProductForm mode="edit" initial={data} />
          </div>
        </>
      )}
    </div>
  );
}

function ProductSummary({ product }: { product: AnyRecord | null | undefined }) {
  const p = product ?? {};
  const title = localized(p, "title") || localized(p, "name") || "Product";
  const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
  const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
  const variants = Array.isArray(p.variants) ? (p.variants as AnyRecord[]) : [];
  const prices = variants
    .map((v) => pickNum(v, ["price_minor"]))
    .filter((n): n is number => n !== undefined);
  const priceFrom = prices.length ? Math.min(...prices) : pickNum(p, ["price_minor"]);
  const stock = variants.length
    ? variants.reduce((s, v) => s + (pickNum(v, ["stock_quantity", "stock"]) ?? 0), 0)
    : pickNum(p, ["stock_quantity", "stock"]);
  return (
    <Card className="flex flex-wrap items-center gap-4 p-4">
      <MediaImg src={thumb || undefined} alt={title} fallbackLabel={title} className="h-16 w-16 shrink-0 rounded-xl border border-line object-cover text-sm" />
      <div className="min-w-0 flex-1">
        <p className="truncate font-bold text-ink">{title}</p>
        <p className="mt-0.5 flex flex-wrap items-center gap-x-2 text-sm text-ink-soft">
          <span>{pickStr(p, ["sku"]) || "No SKU"}</span>
          <span aria-hidden>·</span>
          <PriceCell align="left" {...productPricePair(p)} />
          <span aria-hidden>·</span>
          <span>{stock ?? "—"} in stock</span>
        </p>
        <p className="mt-1 flex flex-wrap items-center gap-2 text-sm">
          <Stars rating={(pickNum(p, ["rating_count"]) ?? 0) > 0 ? pickNum(p, ["rating"]) : undefined} />
          <span className="text-ink-soft tabular-nums">{pickNum(p, ["sales_count"]) ?? 0} sold</span>
        </p>
      </div>
      <StatusBadge status={pickStr(p, ["status", "publish_status"])} />
    </Card>
  );
}
