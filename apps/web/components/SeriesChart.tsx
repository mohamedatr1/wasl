"use client";

import { useState } from "react";
import { TrendingUp } from "lucide-react";
import { api } from "@/lib/api";
import { formatMoneyMinor, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Card, ErrorBanner } from "./ui";
import { cn } from "./cn";

interface SeriesPoint {
  date: string;
  orders: number;
  revenueMinor: number;
}

function parseItems(payload: unknown): SeriesPoint[] {
  const root = (payload ?? {}) as AnyRecord;
  const items = Array.isArray(root.items) ? (root.items as AnyRecord[]) : [];
  return items
    .map((r) => ({
      date: typeof r.date === "string" ? r.date : "",
      orders: typeof r.orders === "number" ? r.orders : Number(r.orders) || 0,
      revenueMinor:
        typeof r.revenue_minor === "number" ? r.revenue_minor : Number(r.revenue_minor) || 0,
    }))
    .filter((p) => p.date !== "");
}

function shortDate(iso: string): string {
  const d = new Date(iso.length <= 10 ? `${iso}T00:00:00` : iso);
  if (Number.isNaN(d.getTime())) return iso;
  return new Intl.DateTimeFormat("fr-DZ", { day: "numeric", month: "short" }).format(d);
}

const DAY_OPTIONS = [7, 30, 90] as const;

export function SeriesChart({
  endpoint,
  title = "Sales trend",
}: {
  endpoint: string;
  title?: string;
}) {
  const [days, setDays] = useState<(typeof DAY_OPTIONS)[number]>(30);
  const { data, loading, error, reload } = useAsync(
    async () => parseItems(await api.get<unknown>(`${endpoint}?days=${days}`)),
    [endpoint, days],
  );

  const points: SeriesPoint[] = data ?? [];
  const width = 720;
  const height = 240;
  const padX = 10;
  const padTop = 16;
  const padBottom = 26;
  const innerW = width - padX * 2;
  const innerH = height - padTop - padBottom;
  const maxRevenue = Math.max(...points.map((p) => p.revenueMinor), 0);
  const maxOrders = Math.max(...points.map((p) => p.orders), 0);
  const x = (i: number) => padX + (points.length <= 1 ? innerW / 2 : (i / (points.length - 1)) * innerW);
  const yRevenue = (v: number) => padTop + innerH - (maxRevenue > 0 ? (v / maxRevenue) * innerH : 0);
  const yOrders = (v: number) => padTop + innerH - (maxOrders > 0 ? (v / maxOrders) * innerH : 0);

  const linePath = (get: (p: SeriesPoint) => number, getY: (v: number) => number) =>
    points.map((p, i) => `${i === 0 ? "M" : "L"}${x(i).toFixed(1)} ${getY(get(p)).toFixed(1)}`).join(" ");
  const revenueLine = points.length ? linePath((p) => p.revenueMinor, yRevenue) : "";
  const revenueArea = revenueLine
    ? `${revenueLine} L${x(points.length - 1).toFixed(1)} ${(padTop + innerH).toFixed(1)} L${x(0).toFixed(1)} ${(padTop + innerH).toFixed(1)} Z`
    : "";
  const ordersLine = points.length ? linePath((p) => p.orders, yOrders) : "";

  const totalRevenue = points.reduce((s, p) => s + p.revenueMinor, 0);
  const totalOrders = points.reduce((s, p) => s + p.orders, 0);
  const labelIdx = [...new Set([0, Math.floor(points.length / 4), Math.floor(points.length / 2), Math.floor((points.length * 3) / 4), points.length - 1])].filter(
    (i) => i >= 0 && i < points.length,
  );

  return (
    <Card className="overflow-hidden">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-line px-4 py-3">
        <div>
          <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
            <TrendingUp size={16} className="text-forest" aria-hidden /> {title}
          </h3>
          <p className="mt-0.5 text-xs text-ink-soft">Net revenue (paid orders minus completed refunds) and orders per day.</p>
        </div>
        <div className="flex gap-1.5" role="group" aria-label="Chart period">
          {DAY_OPTIONS.map((d) => (
            <button
              key={d}
              type="button"
              onClick={() => setDays(d)}
              aria-pressed={days === d}
              className={cn(
                "rounded-full px-3 py-1 text-xs font-semibold transition",
                days === d ? "bg-forest text-white" : "bg-sand text-ink hover:text-forest",
              )}
            >
              {d}d
            </button>
          ))}
        </div>
      </div>

      <div className="p-4">
        {loading ? (
          <div className="skeleton h-56 w-full" aria-busy="true" aria-label="Loading chart" />
        ) : error ? (
          <div>
            <ErrorBanner error={error} onRetry={reload} title="Sales chart unavailable" />
            <p className="mt-2 text-sm text-ink-soft">
              Trend data isn't available yet. This chart will populate as soon as daily sales figures are ready.
            </p>
          </div>
        ) : points.length === 0 || (maxRevenue === 0 && maxOrders === 0) ? (
          <div className="flex h-56 flex-col items-center justify-center text-center">
            <p className="text-sm font-semibold text-ink">No sales in this period yet</p>
            <p className="mt-1 max-w-xs text-sm text-ink-soft">
              Orders placed in the last {days} days will appear here.
            </p>
          </div>
        ) : (
          <>
            <svg viewBox={`0 0 ${width} ${height}`} className="h-auto w-full" role="img" aria-label={`${title}: net revenue and orders over the last ${days} days`}>
              <defs>
                <linearGradient id="series-fill" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stopColor="#17493B" stopOpacity="0.28" />
                  <stop offset="100%" stopColor="#17493B" stopOpacity="0.02" />
                </linearGradient>
              </defs>
              {[0.25, 0.5, 0.75, 1].map((f) => (
                <line
                  key={f}
                  x1={padX}
                  x2={width - padX}
                  y1={padTop + innerH - innerH * f}
                  y2={padTop + innerH - innerH * f}
                  stroke="#E6DAC6"
                  strokeDasharray="3 4"
                  strokeWidth="1"
                />
              ))}
              {revenueArea ? <path d={revenueArea} fill="url(#series-fill)" /> : null}
              {revenueLine ? (
                <path d={revenueLine} fill="none" stroke="#17493B" strokeWidth="2.4" strokeLinejoin="round" strokeLinecap="round" />
              ) : null}
              {ordersLine ? (
                <path d={ordersLine} fill="none" stroke="#C9724A" strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
              ) : null}
              {points.map((p, i) => (
                <g key={`${p.date}-${i}`}>
                  <circle cx={x(i)} cy={yRevenue(p.revenueMinor)} r="3.2" fill="#17493B">
                    <title>{`${shortDate(p.date)} — Net revenue ${formatMoneyMinor(p.revenueMinor)} · ${p.orders} order${p.orders === 1 ? "" : "s"}`}</title>
                  </circle>
                  <circle cx={x(i)} cy={yOrders(p.orders)} r="2.6" fill="#C9724A">
                    <title>{`${shortDate(p.date)} — ${p.orders} order${p.orders === 1 ? "" : "s"}`}</title>
                  </circle>
                </g>
              ))}
              {labelIdx.map((i) => (
                <text key={i} x={x(i)} y={height - 6} textAnchor="middle" fontSize="11" fill="#6B6459">
                  {shortDate(points[i].date)}
                </text>
              ))}
            </svg>
            <div className="mt-2 flex flex-wrap items-center gap-x-5 gap-y-1 text-sm text-ink-soft">
              <span className="inline-flex items-center gap-1.5">
                <span className="h-2.5 w-2.5 rounded-full bg-forest" aria-hidden /> Net revenue
                <strong className="font-semibold text-ink tabular-nums">{formatMoneyMinor(totalRevenue)}</strong>
              </span>
              <span className="inline-flex items-center gap-1.5">
                <span className="h-2.5 w-2.5 rounded-full bg-terra" aria-hidden /> Orders
                <strong className="font-semibold text-ink tabular-nums">{totalOrders}</strong>
              </span>
              <span className="ml-auto text-xs">Peak day: {formatMoneyMinor(maxRevenue)}</span>
            </div>
          </>
        )}
      </div>
    </Card>
  );
}
