"use client";

import { api, qs, toPage } from "@/lib/api";
import {
  asRecord,
  formatMoneyMinor,
  idOf,
  isRecord,
  localized,
  pickNum,
  pickStr,
  productPricePair,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Banknote, Boxes, Package, RotateCcw, ShoppingCart, Store, Users, type LucideIcon } from "lucide-react";
import { Card, EmptyState, MediaImg, PriceCell, Stars, StatCard as StatCardBase, StatusBadge, TableSkeleton, tableCls, tableScrollCls, type StatTone } from "./ui";

const EXCLUDED_KEYS = new Set(["seller_id", "currency", "gross_minor"]);

interface Kpi {
  label: string;
  value: string;
  sub?: string;
  icon?: LucideIcon;
  tone?: StatTone;
}

function money(v: number | undefined): string {
  return formatMoneyMinor(v);
}

function count(v: number | undefined): string {
  if (v === undefined) return "—";
  return new Intl.NumberFormat("fr-DZ").format(v);
}

/** Curated KPIs from the summary payload. Revenue figures are net (paid orders
 *  minus completed refunds) per backend definitions; the duplicated gross
 *  figure and vanity fields (seller id, currency) are intentionally not shown. */
function kpisFor(summary: AnyRecord, variant: "seller" | "admin", detailed: boolean): Kpi[] {
  const revenue = pickNum(summary, ["revenue_minor"]);
  const refunds = pickNum(summary, ["refunded_minor"]);
  const orders = pickNum(summary, ["orders_count"]);
  const units = pickNum(summary, ["units_sold"]);
  const products = pickNum(summary, ["products_count"]);
  const revenueCard: Kpi = {
    label: "Net revenue",
    value: money(revenue),
    sub: "Paid orders, minus completed refunds",
    icon: Banknote,
    tone: "amber",
  };
  const refundsCard: Kpi = {
    label: "Refunds",
    value: money(refunds),
    sub: "Completed refunds already deducted above",
    icon: RotateCcw,
    tone: "terra",
  };
  const ordersCard: Kpi = { label: "Orders", value: count(orders), icon: ShoppingCart, tone: "forest", sub: "All time" };
  if (variant === "seller") {
    return detailed
      ? [
          revenueCard,
          refundsCard,
          ordersCard,
          { label: "Units sold", value: count(units), icon: Package, tone: "terra" },
        ]
      : [
          ordersCard,
          revenueCard,
          { label: "Units sold", value: count(units), icon: Package, tone: "terra" },
          { label: "Products listed", value: count(products), icon: Boxes, tone: "slate", sub: "In your catalog" },
        ];
  }
  const users = pickNum(summary, ["users_count"]);
  const sellers = pickNum(summary, ["sellers_count"]);
  return detailed
    ? [
        revenueCard,
        refundsCard,
        ordersCard,
        { label: "Products", value: count(products), icon: Boxes, tone: "slate" },
      ]
    : [
        { label: "Users", value: count(users), icon: Users, tone: "forest", sub: "All accounts" },
        { label: "Sellers", value: count(sellers), icon: Store, tone: "amber", sub: "Registered stores" },
        { label: "Products", value: count(products), icon: Boxes, tone: "terra" },
        ordersCard,
      ];
}

function StatusBreakdown({ byStatus }: { byStatus: AnyRecord }) {
  const rows = Object.entries(byStatus)
    .map(([status, v]) => ({ status, n: typeof v === "number" ? v : Number(v) || 0 }))
    .filter((r) => r.n > 0)
    .sort((a, b) => b.n - a.n);
  if (rows.length === 0) return null;
  const max = Math.max(...rows.map((r) => r.n), 1);
  const total = rows.reduce((s, r) => s + r.n, 0) || 1;
  return (
    <Card className="p-4">
      <h3 className="mb-3 text-sm font-bold text-ink">Orders by status</h3>
      <ul className="space-y-2.5">
        {rows.map((r) => (
          <li key={r.status} className="grid grid-cols-[110px_1fr_auto] items-center gap-3 text-sm sm:grid-cols-[150px_1fr_auto]">
            <StatusBadge status={r.status} />
            <span className="h-2.5 overflow-hidden rounded-full bg-sand" aria-hidden>
              <span
                className="block h-full rounded-full bg-forest"
                style={{ width: `${Math.max(3, (r.n / max) * 100)}%` }}
              />
            </span>
            <span className="font-semibold text-ink tabular-nums">
              {count(r.n)}
              <span className="ml-1.5 text-xs font-normal text-ink-soft">{Math.round((r.n / total) * 100)}%</span>
            </span>
          </li>
        ))}
      </ul>
    </Card>
  );
}

export function AnalyticsView({
  data,
  variant,
  detailed = false,
  title,
  breakdown = true,
}: {
  data: unknown;
  variant: "seller" | "admin";
  detailed?: boolean;
  title?: string;
  breakdown?: boolean;
}) {
  const root = asRecord(data);
  const summary: AnyRecord = isRecord(root.summary) ? root.summary : root;
  const kpis = kpisFor(summary, variant, detailed);
  const known =
    pickNum(summary, ["orders_count"]) !== undefined ||
    pickNum(summary, ["revenue_minor"]) !== undefined ||
    pickNum(summary, ["users_count"]) !== undefined;
  const byStatus = isRecord(summary.by_status) ? summary.by_status : {};

  if (!known && Object.keys(summary).length === 0) {
    return (
      <EmptyState
        title="No figures yet"
        description="Once orders are placed, your sales figures will appear here."
      />
    );
  }

  // Fallback for unexpected summary shapes: show remaining scalars (minus vanity keys).
  const fallbackKpis: Kpi[] = known
    ? []
    : Object.entries(summary)
        .filter(([k, v]) => !EXCLUDED_KEYS.has(k) && (typeof v === "number" || typeof v === "string"))
        .slice(0, 4)
        .map(([k, v]) => ({
          label: k.replace(/_/g, " ").replace(/^\w/, (c) => c.toUpperCase()),
          value: typeof v === "number" ? count(v) : String(v),
        }));
  const shown = known ? kpis : fallbackKpis;

  return (
    <div className="space-y-5">
      {title ? <h2 className="text-sm font-bold tracking-wide text-ink uppercase">{title}</h2> : null}
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {shown.map((k) => {
          const Icon = k.icon;
          return (
            <StatCardBase
              key={k.label}
              label={k.label}
              value={k.value}
              sub={k.sub}
              tone={k.tone}
              icon={Icon ? <Icon size={19} strokeWidth={2} aria-hidden /> : undefined}
            />
          );
        })}
      </div>
      {breakdown ? <StatusBreakdown byStatus={byStatus} /> : null}
    </div>
  );
}

/** Best sellers from the live catalog (units-sold field provided by the API). */
export function BestSellersCard({ endpoint, showSeller = false, compact = false }: { endpoint: string; showSeller?: boolean; compact?: boolean }) {
  const { data, loading, error } = useAsync(async () => {
    const payload = await api.get<unknown>(`${endpoint}${qs({ page: 1, limit: 100 })}`);
    return toPage<AnyRecord>(payload, 1, 100).items;
  }, [endpoint]);

  const rows = [...(data ?? [])]
    .map((p) => ({ p, sold: pickNum(p, ["sales_count"]) ?? 0 }))
    .sort((a, b) => b.sold - a.sold)
    .slice(0, 5);
  const hasSales = rows.some((r) => r.sold > 0);

  return (
    <Card className={compact ? "overflow-hidden" : "mt-5 overflow-hidden"}>
      <div className="border-b border-line px-4 py-3">
        <h3 className="text-sm font-bold text-ink">Best sellers by units sold</h3>
        <p className="mt-0.5 text-xs text-ink-soft">
          {showSeller ? "Across the marketplace catalog." : "From your current catalog."}
        </p>
      </div>
      {loading ? (
        <div className="p-4">
          <TableSkeleton rows={3} cols={4} />
        </div>
      ) : error || !hasSales ? (
        <p className="px-4 py-4 text-sm text-ink-soft">
          No units sold recorded yet. Best sellers will appear here once orders are delivered.
        </p>
      ) : compact ? (
        <ul className="divide-y divide-line/60">
          {rows.map(({ p, sold }) => {
            const seller = isRecord(p.seller) ? p.seller : {};
            const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
            const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
            const t =
              localized(p, "title") || localized(p, "name") || pickStr(p, ["title_en", "name_en"]) || "Untitled product";
            return (
              <li key={idOf(p)} className="flex items-center gap-3 px-4 py-2.5">
                <MediaImg src={thumb} alt={t} fallbackLabel={t} className="h-10 w-10 shrink-0 rounded-lg border border-line object-cover text-xs" />
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-medium text-ink">{t}</span>
                  <span className="block truncate text-xs text-ink-soft">
                    {showSeller
                      ? pickStr(seller, ["store_name", "name"]) || pickStr(p, ["seller_name", "store_name"]) || pickStr(p, ["sku"]) || "—"
                      : pickStr(p, ["sku"]) || "—"}
                    {productPricePair(p).price !== undefined
                      ? ` · ${formatMoneyMinor(productPricePair(p).price)}`
                      : ""}
                  </span>
                </span>
                <span className="text-right">
                  <span className="block font-bold text-ink tabular-nums">{count(sold)}</span>
                  <span className="block text-[11px] text-ink-soft">sold</span>
                </span>
              </li>
            );
          })}
        </ul>
      ) : (
        <div className={tableScrollCls}>
          <table className={tableCls}>
            <thead>
              <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                <th scope="col" className="px-4 py-2 font-semibold">Product</th>
                {showSeller ? <th scope="col" className="hidden px-4 py-2 font-semibold md:table-cell">Seller</th> : null}
                <th scope="col" className="hidden px-4 py-2 font-semibold md:table-cell">Rating</th>
                <th scope="col" className="px-4 py-2 text-right font-semibold">Price from</th>
                <th scope="col" className="px-4 py-2 text-right font-semibold">Units sold</th>
              </tr>
            </thead>
            <tbody>
              {rows.map(({ p, sold }) => {
                const seller = isRecord(p.seller) ? p.seller : {};
                const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
                const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
                const title =
                  localized(p, "title") || localized(p, "name") || pickStr(p, ["title_en", "name_en"]) || "Untitled product";
                return (
                  <tr key={idOf(p)} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                    <td className="px-4 py-2.5">
                      <span className="flex items-center gap-3">
                        <MediaImg src={thumb} alt={title} fallbackLabel={title} className="h-10 w-10 shrink-0 rounded-lg border border-line object-cover" />
                        <span className="min-w-0">
                          <span className="block truncate font-medium text-ink">{title}</span>
                          <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || "—"}</span>
                        </span>
                      </span>
                    </td>
                    {showSeller ? (
                      <td className="hidden px-4 py-2.5 text-ink md:table-cell">
                        {pickStr(seller, ["store_name", "name"]) || pickStr(p, ["seller_name", "store_name"]) || "—"}
                      </td>
                    ) : null}
                    <td className="hidden px-4 py-2.5 md:table-cell">
                      {(pickNum(p, ["rating_count"]) ?? 0) > 0 ? (
                        <Stars rating={pickNum(p, ["rating"])} />
                      ) : (
                        <span className="text-xs text-ink-soft">No ratings yet</span>
                      )}
                    </td>
                    <td className="px-4 py-2.5 text-right whitespace-nowrap">
                      <PriceCell {...productPricePair(p)} />
                    </td>
                    <td className="px-4 py-2.5 text-right font-semibold text-ink tabular-nums">{count(sold)}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </Card>
  );
}
