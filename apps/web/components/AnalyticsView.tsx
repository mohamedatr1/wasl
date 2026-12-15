import { asRecord, formatMoneyMinor, isRecord, pickNum, prettifyKey, truncate, type AnyRecord } from "@/lib/format";
import { Card, EmptyState, StatCard } from "./ui";

function isMoneyKey(key: string): boolean {
  return /(minor|revenue|amount|sales|earnings|payout|gmv|balance)/i.test(key);
}

function formatScalar(key: string, v: unknown): string {
  if (typeof v === "number") {
    if (isMoneyKey(key)) return formatMoneyMinor(v);
    if (/percent|rate|conversion/i.test(key)) return Number.isInteger(v) ? `${v}%` : `${v.toFixed(2)}%`;
    return new Intl.NumberFormat("fr-DZ").format(v);
  }
  if (typeof v === "boolean") return v ? "Yes" : "No";
  return truncate(String(v ?? "—"), 60);
}

/** Render an analytics summary payload generically — every number comes from the API. */
export function AnalyticsView({ data, title = "Summary" }: { data: unknown; title?: string }) {
  const root = asRecord(data);
  const summary: AnyRecord = isRecord(root.summary) ? root.summary : root;

  const scalars = Object.entries(summary).filter(
    ([, v]) => typeof v === "number" || typeof v === "string" || typeof v === "boolean",
  );
  const arrays = Object.entries(summary).filter(([, v]) => Array.isArray(v)) as Array<[string, unknown[]]>;
  const objects = Object.entries(summary).filter(([, v]) => isRecord(v)) as Array<[string, AnyRecord]>;

  if (scalars.length === 0 && arrays.length === 0 && objects.length === 0) {
    return (
      <EmptyState
        title="No analytics returned yet"
        description="The summary endpoint responded without metrics. Once orders are placed, sales figures will appear here."
      />
    );
  }

  // Pick the first breakdown that can be drawn as bars.
  let barSection: { label: string; value: number; money: boolean }[] | null = null;
  for (const [key, arr] of arrays) {
    const rows: { label: string; value: number; money: boolean }[] = [];
    for (const r of arr.filter(isRecord)) {
      const label = String(r.name ?? r.title ?? r.product ?? r.label ?? r.date ?? r.period ?? r.id ?? "—");
      const moneyKey = Object.keys(r).find((k) => /minor|revenue|amount|sales/i.test(k));
      const numKey = moneyKey ?? Object.keys(r).find((k) => typeof r[k] === "number" && !["id"].includes(k));
      const value = numKey ? pickNum(r, [numKey]) : undefined;
      if (value !== undefined) rows.push({ label, value, money: Boolean(moneyKey) });
    }
    if (rows.length > 0 && rows.length <= 12) {
      barSection = rows.map((r) => ({ ...r, label: `${key}: ${r.label}` }));
      break;
    }
  }
  const barMax = barSection ? Math.max(...barSection.map((r) => Math.abs(r.value)), 1) : 1;

  return (
    <div className="space-y-5">
      {scalars.length > 0 ? (
        <div>
          <h2 className="mb-2 text-sm font-bold tracking-wide text-ink uppercase">{title}</h2>
          <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            {scalars.map(([k, v]) => (
              <StatCard key={k} label={prettifyKey(k)} value={formatScalar(k, v)} />
            ))}
          </div>
        </div>
      ) : null}

      {barSection ? (
        <Card className="p-4">
          <h3 className="mb-3 text-sm font-bold text-ink">Breakdown</h3>
          <ul className="space-y-2">
            {barSection.map((row, i) => (
              <li key={i} className="grid grid-cols-[minmax(120px,220px)_1fr_auto] items-center gap-3 text-sm">
                <span className="truncate text-ink-soft" title={row.label}>
                  {row.label.replace(/^[^:]+: /, "")}
                </span>
                <span className="h-2.5 overflow-hidden rounded-full bg-sand" aria-hidden>
                  <span
                    className="block h-full rounded-full bg-forest"
                    style={{ width: `${Math.max(3, (Math.abs(row.value) / barMax) * 100)}%` }}
                  />
                </span>
                <span className="font-semibold text-ink tabular-nums">
                  {row.money ? formatMoneyMinor(row.value) : new Intl.NumberFormat("fr-DZ").format(row.value)}
                </span>
              </li>
            ))}
          </ul>
        </Card>
      ) : null}

      {arrays.map(([key, arr]) => {
        const rows = arr.filter(isRecord) as AnyRecord[];
        if (rows.length === 0) return null;
        const cols = Object.keys(rows[0]).slice(0, 5);
        return (
          <Card key={key} className="overflow-hidden">
            <h3 className="border-b border-line px-4 py-3 text-sm font-bold text-ink capitalize">
              {prettifyKey(key)}
            </h3>
            <div className="thin-scroll overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead>
                  <tr className="border-b border-line bg-cream/60 text-xs tracking-wide text-ink-soft uppercase">
                    {cols.map((c) => (
                      <th key={c} scope="col" className="px-4 py-2 font-semibold">
                        {prettifyKey(c)}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {rows.slice(0, 10).map((r, i) => (
                    <tr key={i} className="border-b border-line/60 last:border-0">
                      {cols.map((c) => (
                        <td key={c} className="px-4 py-2 whitespace-nowrap text-ink">
                          {formatScalar(c, r[c])}
                        </td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </Card>
        );
      })}

      {objects.length > 0 ? (
        <div className="grid gap-3 md:grid-cols-2">
          {objects.map(([key, obj]) => (
            <Card key={key} className="p-4">
              <h3 className="mb-2 text-sm font-bold text-ink">{prettifyKey(key)}</h3>
              <dl className="space-y-1 text-sm">
                {Object.entries(obj).slice(0, 12).map(([k, v]) => (
                  <div key={k} className="flex justify-between gap-3">
                    <dt className="text-ink-soft">{prettifyKey(k)}</dt>
                    <dd className="text-right font-medium text-ink">{formatScalar(k, v)}</dd>
                  </div>
                ))}
              </dl>
            </Card>
          ))}
        </div>
      ) : null}
    </div>
  );
}
