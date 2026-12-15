"use client";

import { useMemo, useState } from "react";
import Link from "next/link";
import { api, qs, toPage } from "@/lib/api";
import { idOf, localized, pickNum, pickStr, productPricePair, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  EmptyState,
  ErrorBanner,
  MediaImg,
  PageHeader,
  PriceCell,
  Pagination,
  StatusBadge,
  TableSkeleton,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
  selectCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

function variantStock(p: AnyRecord): number | undefined {
  if (Array.isArray(p.variants)) {
    return (p.variants as unknown[]).reduce<number>((sum, v) => {
      const rec = (v ?? {}) as AnyRecord;
      return sum + (pickNum(rec, ["stock_quantity", "stock", "inventory_quantity", "quantity"]) ?? 0);
    }, 0);
  }
  return pickNum(p, ["stock_quantity", "stock", "inventory_quantity", "total_stock"]);
}

export default function SellerProductsPage() {
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState("");
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () =>
      toPage<AnyRecord>(
        await api.get<unknown>(`/seller/products${qs({ page, limit, status: status || undefined })}`),
        page,
        limit,
      ),
    [page, status],
  );

  const items = useMemo(() => {
    const all = data?.items ?? [];
    if (!search.trim()) return all;
    const q = search.toLowerCase();
    return all.filter((p) =>
      [localized(p, "title"), localized(p, "name"), pickStr(p, ["sku"])].join(" ").toLowerCase().includes(q),
    );
  }, [data, search]);

  return (
    <div>
      <PageHeader
        title="Products"
        description="Products belonging to your store. Stock sums all variants of each product."
        actions={
          <Link href="/seller/products/new" className={btnPrimary}>
            + New product
          </Link>
        }
      />

      <div className="mb-4 flex flex-wrap items-end gap-3">
        <div className="min-w-[220px] flex-1">
          <label htmlFor="product-search" className={labelCls}>
            Search
          </label>
          <input
            id="product-search"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className={inputCls}
            placeholder="Title or SKU…"
          />
        </div>
        <div>
          <label htmlFor="product-status" className={labelCls}>
            Status
          </label>
          <select id="product-status" value={status} onChange={(e) => { setStatus(e.target.value); setPage(1); }} className={selectCls}>
            <option value="">All statuses</option>
            <option value="published">Published</option>
            <option value="draft">Draft</option>
            <option value="moderation">Moderation</option>
            <option value="suspended">Suspended</option>
          </select>
        </div>
      </div>

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={5} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Products unavailable" />
        ) : items.length === 0 ? (
          <EmptyState
            title={search || status ? "No products match the filters" : "No products yet"}
            description={
              search || status
                ? "Try a different search or status filter."
                : "Create your first product with localized titles, photos, variants and inventory."
            }
            action={
              <Link href="/seller/products/new" className={btnPrimary}>
                + New product
              </Link>
            }
          />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[720px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Product</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">SKU</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold text-right">Price from</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold text-right md:table-cell">Stock</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {items.map((p, i) => {
                  const stock = variantStock(p);
                  const title = localized(p, "title") || localized(p, "name") || "Untitled";
                  const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
                  const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
                  return (
                    <tr key={idOf(p) || i} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3 font-medium text-ink">
                        <Link href={`/seller/products/${idOf(p)}/edit`} className="flex items-center gap-3 hover:text-forest">
                          <MediaImg src={thumb || undefined} alt={title} fallbackLabel={title} className="h-10 w-10 shrink-0 rounded-lg border border-line object-cover text-xs" />
                          <span className="min-w-0">{title}</span>
                        </Link>
                      </td>
                      <td className="hidden py-2.5 pr-3 text-ink-soft md:table-cell">{pickStr(p, ["sku"]) || "—"}</td>
                      <td className="py-2.5 pr-3">
                        <StatusBadge status={pickStr(p, ["status", "publish_status"])} />
                      </td>
                      <td className="py-2.5 pr-3 text-right whitespace-nowrap">
                        <PriceCell {...productPricePair(p)} />
                      </td>
                      <td className="hidden py-2.5 pr-3 text-right text-ink tabular-nums md:table-cell">
                        {stock === undefined ? "—" : stock}
                        {stock !== undefined && stock <= 5 ? (
                          <span className="ml-1.5 text-xs font-semibold text-terra-dark">low</span>
                        ) : null}
                      </td>
                      <td className="py-2.5 text-right">
                        <Link href={`/seller/products/${idOf(p)}/edit`} className={btnSmall}>
                          Edit
                        </Link>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>

      {data && !error ? <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} /> : null}
    </div>
  );
}
