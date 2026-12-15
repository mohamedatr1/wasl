"use client";

import Link from "next/link";
import { AlertTriangle, LayoutGrid, ReceiptText, Users } from "lucide-react";
import { api, qs, toPage } from "@/lib/api";
import {
  formatMoneyMinor,
  idOf,
  isRecord,
  localized,
  pickNum,
  pickStr,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Badge, Card, MediaImg, StatCard } from "./ui";
import { CategoryIcon } from "./CategoryIcon";

function totalStock(p: AnyRecord): number | undefined {
  const variants = Array.isArray(p.variants) ? (p.variants as AnyRecord[]) : [];
  if (variants.length) {
    return variants.reduce((s, v) => s + (pickNum(v, ["stock_quantity", "stock", "inventory_quantity"]) ?? 0), 0);
  }
  return pickNum(p, ["stock_quantity", "stock", "inventory_quantity", "total_stock"]);
}

function customerKey(o: AnyRecord): string {
  const uid = pickStr(o, ["user_id", "customer_id"]);
  if (uid) return `u:${uid}`;
  const c = (o.user ?? o.customer ?? o.buyer ?? {}) as AnyRecord;
  const email = pickStr(c, ["email"]) || pickStr(o, ["customer_email"]);
  if (email) return `e:${email.toLowerCase()}`;
  const name = pickStr(c, ["full_name", "name"]) || pickStr(o, ["customer_name"]);
  return name ? `n:${name.toLowerCase()}` : "";
}

/**
 * Honest computed insights from data already returned by the API.
 * Every widget labels its basis; nothing is extrapolated or invented.
 */
export function InsightsWidgets({
  variant,
  revenueMinor,
  ordersCount,
}: {
  variant: "seller" | "admin";
  revenueMinor?: number;
  ordersCount?: number;
}) {
  const ordersPath = variant === "seller" ? "/seller/orders" : "/admin/orders";
  const productsPath = variant === "seller" ? "/seller/products" : "/admin/products";

  const ordersFetch = useAsync(async () => {
    const payload = await api.get<unknown>(`${ordersPath}${qs({ page: 1, limit: 100 })}`).catch(() => null);
    return payload ? toPage<AnyRecord>(payload, 1, 100).items : [];
  }, [ordersPath]);
  const productsFetch = useAsync(async () => {
    const payload = await api.get<unknown>(`${productsPath}${qs({ page: 1, limit: 100 })}`).catch(() => null);
    return payload ? toPage<AnyRecord>(payload, 1, 100).items : [];
  }, [productsPath]);

  const orders = ordersFetch.data ?? [];
  const products = productsFetch.data ?? [];
  const loading = ordersFetch.loading || productsFetch.loading;

  // Average order value — prefer summary figures (net revenue ÷ orders).
  const summaryAov =
    revenueMinor !== undefined && ordersCount !== undefined && ordersCount > 0
      ? Math.round(revenueMinor / ordersCount)
      : undefined;
  const fetchedTotal = orders.reduce((s, o) => s + (pickNum(o, ["total_minor", "grand_total_minor", "amount_minor"]) ?? 0), 0);
  const fetchedAov = orders.length > 0 ? Math.round(fetchedTotal / orders.length) : undefined;
  const aov = summaryAov ?? fetchedAov;
  const aovBasis =
    summaryAov !== undefined
      ? "Net revenue ÷ orders, all time"
      : orders.length > 0
        ? `From the latest ${orders.length} orders`
        : "No orders yet";

  // Repeat-customer share over the fetched orders.
  const byCustomer = new Map<string, number>();
  for (const o of orders) {
    const k = customerKey(o);
    if (k) byCustomer.set(k, (byCustomer.get(k) ?? 0) + 1);
  }
  const distinctCustomers = byCustomer.size;
  const repeatCustomers = [...byCustomer.values()].filter((n) => n > 1).length;
  const repeatShare = distinctCustomers > 0 ? Math.round((repeatCustomers / distinctCustomers) * 100) : undefined;

  // Top categories by units sold (sales_count grouped by category).
  const byCategory = new Map<string, { label: string; slug: string; units: number }>();
  for (const p of products) {
    const cat: AnyRecord = isRecord(p.category) ? p.category : {};
    const key = pickStr(cat, ["id"]) || pickStr(cat, ["slug"]) || pickStr(p, ["category_id"]) || " uncategorized";
    const label =
      localized(cat, "names") || pickStr(cat, ["name", "slug"]) || pickStr(p, ["category_name"]) || "Uncategorized";
    const units = pickNum(p, ["sales_count"]) ?? 0;
    const prev = byCategory.get(key) ?? { label, slug: pickStr(cat, ["slug"]), units: 0 };
    prev.units += units;
    byCategory.set(key, prev);
  }
  const topCategories = [...byCategory.values()].sort((a, b) => b.units - a.units).slice(0, 5);
  const maxCatUnits = Math.max(...topCategories.map((c) => c.units), 0);

  // Low stock (total variant stock under 5).
  const lowStock = products
    .map((p) => ({ p, stock: totalStock(p) }))
    .filter((x): x is { p: AnyRecord; stock: number } => x.stock !== undefined && x.stock < 5)
    .sort((a, b) => a.stock - b.stock)
    .slice(0, 5);

  const productHref = (p: AnyRecord) =>
    variant === "seller" ? `/seller/products/${idOf(p)}/edit` : `/admin/products/${idOf(p)}`;

  return (
    <div className="grid gap-5 sm:grid-cols-2 xl:grid-cols-4">
      <StatCard
        label="Average order value"
        value={aov === undefined ? "—" : formatMoneyMinor(aov)}
        sub={aovBasis}
        icon={<ReceiptText size={19} aria-hidden />}
        tone="forest"
      />
      <StatCard
        label="Repeat customers"
        value={repeatShare === undefined ? "—" : `${repeatShare}%`}
        sub={
          distinctCustomers > 0
            ? `${repeatCustomers} of ${distinctCustomers} customers ordered more than once · latest ${orders.length} orders`
            : "From the latest orders"
        }
        icon={<Users size={19} aria-hidden />}
        tone="amber"
      />

      <Card className="p-4">
        <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
          <LayoutGrid size={16} className="text-forest" aria-hidden /> Top categories
        </h3>
        <p className="mt-0.5 text-xs text-ink-soft">Units sold, from the current catalog.</p>
        {loading ? (
          <div className="skeleton mt-3 h-24 w-full" aria-busy="true" />
        ) : topCategories.length === 0 || maxCatUnits === 0 ? (
          <p className="mt-3 text-sm text-ink-soft">No category sales recorded yet.</p>
        ) : (
          <ul className="mt-3 space-y-2.5">
            {topCategories.map((c) => (
              <li key={c.label} className="grid grid-cols-[auto_1fr_auto] items-center gap-2.5 text-sm">
                <span className="flex h-8 w-8 items-center justify-center rounded-lg bg-sand text-forest" aria-hidden>
                  <CategoryIcon slug={c.slug} size={16} />
                </span>
                <span className="min-w-0">
                  <span className="block truncate font-medium text-ink" title={c.label}>{c.label}</span>
                  <span className="mt-1 block h-1.5 overflow-hidden rounded-full bg-sand" aria-hidden>
                    <span className="block h-full rounded-full bg-forest" style={{ width: `${Math.max(3, (c.units / maxCatUnits) * 100)}%` }} />
                  </span>
                </span>
                <span className="font-semibold text-ink tabular-nums">{c.units}</span>
              </li>
            ))}
          </ul>
        )}
      </Card>

      <Card className="p-4">
        <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
          <AlertTriangle size={16} className="text-[#C77414]" aria-hidden /> Low stock
        </h3>
        <p className="mt-0.5 text-xs text-ink-soft">Products with fewer than 5 units in stock.</p>
        {loading ? (
          <div className="skeleton mt-3 h-24 w-full" aria-busy="true" />
        ) : lowStock.length === 0 ? (
          <p className="mt-3 text-sm text-ink-soft">Nothing is running low right now.</p>
        ) : (
          <ul className="mt-3 space-y-2">
            {lowStock.map(({ p, stock }) => {
              const t = localized(p, "title") || localized(p, "name") || "Untitled product";
              const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
              const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
              return (
                <li key={idOf(p)}>
                  <Link href={productHref(p)} className="flex items-center gap-2.5 hover:text-forest">
                    <MediaImg src={thumb || undefined} alt={t} fallbackLabel={t} className="h-9 w-9 shrink-0 rounded-lg border border-line object-cover text-xs" />
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-sm font-medium text-ink" title={t}>{t}</span>
                      <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || "—"}</span>
                    </span>
                    <Badge tone={stock === 0 ? "red" : "amber"}>{stock === 0 ? "Out of stock" : `${stock} left`}</Badge>
                  </Link>
                </li>
              );
            })}
          </ul>
        )}
      </Card>
    </div>
  );
}
