import type { ReactNode } from "react";
import { ApiError, API_BASE_URL } from "@/lib/api";
import { cn } from "./cn";

export const inputCls =
  "w-full rounded-lg border border-line bg-white px-3 py-2 text-sm text-ink placeholder:text-ink-soft/60 focus:border-forest focus:outline-none focus:ring-2 focus:ring-forest/20";
export const labelCls = "mb-1 block text-xs font-semibold tracking-wide text-ink-soft uppercase";
export const btnPrimary =
  "inline-flex items-center justify-center gap-2 rounded-lg bg-forest px-4 py-2 text-sm font-semibold text-white transition hover:bg-forest-deep disabled:cursor-not-allowed disabled:opacity-50";
export const btnTerra =
  "inline-flex items-center justify-center gap-2 rounded-lg bg-terra px-4 py-2 text-sm font-semibold text-white transition hover:bg-terra-dark disabled:cursor-not-allowed disabled:opacity-50";
export const btnGhost =
  "inline-flex items-center justify-center gap-2 rounded-lg border border-line bg-white px-3 py-2 text-sm font-medium text-ink transition hover:border-forest/40 hover:text-forest disabled:cursor-not-allowed disabled:opacity-50";
export const btnSmall =
  "inline-flex items-center justify-center gap-1.5 rounded-md border border-line bg-white px-2.5 py-1.5 text-xs font-semibold text-ink transition hover:border-forest/40 hover:text-forest disabled:cursor-not-allowed disabled:opacity-50";

export function Card({ children, className }: { children: ReactNode; className?: string }) {
  return (
    <section className={cn("rounded-xl border border-line bg-white shadow-[0_1px_2px_rgba(38,34,29,0.04)]", className)}>
      {children}
    </section>
  );
}

export function PageHeader({
  title,
  description,
  actions,
}: {
  title: string;
  description?: string;
  actions?: ReactNode;
}) {
  return (
    <header className="mb-5 flex flex-wrap items-start justify-between gap-3">
      <div>
        <h1 className="text-xl font-bold tracking-tight text-ink sm:text-2xl">{title}</h1>
        {description ? <p className="mt-1 max-w-2xl text-sm text-ink-soft">{description}</p> : null}
      </div>
      {actions ? <div className="flex flex-wrap items-center gap-2">{actions}</div> : null}
    </header>
  );
}

/** Map domain status words to restrained badge tones. */
export function statusTone(status: string): "green" | "terra" | "gray" | "amber" | "red" {
  const s = status.toLowerCase();
  if (/(delivered|completed|paid|active|approved|published|fulfilled)/.test(s)) return "green";
  if (/(cancel|reject|suspend|failed|returned|refunded|inactive|banned)/.test(s)) return "red";
  if (/(pending|draft|processing|awaiting)/.test(s)) return "amber";
  if (/(shipped|confirmed|prepared|out_for)/.test(s)) return "terra";
  return "gray";
}

const toneCls: Record<string, string> = {
  green: "bg-forest-soft text-forest-deep",
  terra: "bg-terra-soft text-terra-dark",
  gray: "bg-sand text-ink-soft",
  amber: "bg-amber-soft text-[#7a5a12]",
  red: "bg-danger-soft text-danger",
};

export function Badge({ children, tone = "gray" }: { children: ReactNode; tone?: string }) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[11px] font-semibold whitespace-nowrap",
        toneCls[tone] ?? toneCls.gray,
      )}
    >
      {children}
    </span>
  );
}

export function StatusBadge({ status }: { status: string }) {
  if (!status) return <span className="text-ink-soft">—</span>;
  return <Badge tone={statusTone(status)}>{status.replace(/_/g, " ")}</Badge>;
}

export function ErrorBanner({
  error,
  onRetry,
  title,
}: {
  error: ApiError;
  onRetry?: () => void;
  title?: string;
}) {
  return (
    <div role="alert" className="rounded-xl border border-danger/25 bg-danger-soft px-4 py-3 text-sm text-danger">
      <p className="font-semibold">
        {title ?? (error.unreachable ? "API unreachable" : "Something went wrong")}
      </p>
      <p className="mt-0.5">{error.message}</p>
      {error.unreachable ? (
        <p className="mt-1 text-xs text-danger/80">
          Expected backend: <code className="rounded bg-white/60 px-1">{API_BASE_URL}</code>. Check that the API
          server is running, then retry.
        </p>
      ) : null}
      <div className="mt-2 flex items-center gap-2">
        {onRetry ? (
          <button type="button" onClick={onRetry} className={btnSmall}>
            Retry
          </button>
        ) : null}
        {error.code && error.code !== "error" ? (
          <span className="text-xs opacity-70">({error.code})</span>
        ) : null}
      </div>
    </div>
  );
}

export function EmptyState({
  title,
  description,
  action,
}: {
  title: string;
  description?: string;
  action?: ReactNode;
}) {
  return (
    <div className="rounded-xl border border-dashed border-line bg-white/60 px-4 py-10 text-center">
      <p className="text-base font-semibold text-ink">{title}</p>
      {description ? <p className="mx-auto mt-1 max-w-md text-sm text-ink-soft">{description}</p> : null}
      {action ? <div className="mt-4 flex justify-center gap-2">{action}</div> : null}
    </div>
  );
}

export function TableSkeleton({ rows = 5, cols = 4 }: { rows?: number; cols?: number }) {
  return (
    <div className="space-y-2" aria-busy="true" aria-label="Loading">
      {Array.from({ length: rows }).map((_, r) => (
        <div key={r} className="flex gap-3">
          {Array.from({ length: cols }).map((_, c) => (
            <div key={c} className="skeleton h-9 flex-1" />
          ))}
        </div>
      ))}
    </div>
  );
}

export function SkeletonCard() {
  return (
    <div className="rounded-xl border border-line bg-white p-4" aria-busy="true">
      <div className="skeleton h-3 w-24" />
      <div className="skeleton mt-3 h-8 w-32" />
      <div className="skeleton mt-2 h-3 w-20" />
    </div>
  );
}

export function StatCard({ label, value, sub }: { label: string; value: ReactNode; sub?: string }) {
  return (
    <Card className="p-4">
      <p className="text-xs font-semibold tracking-wide text-ink-soft uppercase">{label}</p>
      <p className="mt-1.5 text-2xl font-bold tracking-tight text-ink">{value}</p>
      {sub ? <p className="mt-1 text-xs text-ink-soft">{sub}</p> : null}
    </Card>
  );
}

export function Pagination({
  page,
  total,
  limit,
  onPage,
}: {
  page: number;
  total: number;
  limit: number;
  onPage: (p: number) => void;
}) {
  const pages = Math.max(1, Math.ceil(total / limit));
  if (total === 0) return null;
  return (
    <nav aria-label="Pagination" className="mt-4 flex flex-wrap items-center justify-between gap-2 text-sm">
      <p className="text-ink-soft">
        Page <span className="font-semibold text-ink">{page}</span> of {pages}
        <span className="mx-1">·</span>
        {total} item{total === 1 ? "" : "s"}
      </p>
      <div className="flex gap-2">
        <button type="button" className={btnGhost} disabled={page <= 1} onClick={() => onPage(page - 1)}>
          ← Previous
        </button>
        <button type="button" className={btnGhost} disabled={page >= pages} onClick={() => onPage(page + 1)}>
          Next →
        </button>
      </div>
    </nav>
  );
}

export function Spinner({ label = "Loading…" }: { label?: string }) {
  return (
    <span className="inline-flex items-center gap-2 text-sm text-ink-soft" role="status">
      <span className="h-4 w-4 animate-spin rounded-full border-2 border-line border-t-forest" aria-hidden />
      {label}
    </span>
  );
}
