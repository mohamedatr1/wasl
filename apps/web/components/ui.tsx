"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";
import { ApiError } from "@/lib/api";
import { absMediaUrl } from "@/lib/format";
import { cn } from "./cn";

export const inputCls =
  "w-full rounded-lg border border-line bg-white px-3 py-2 text-sm text-ink placeholder:text-ink-soft focus:border-forest focus:outline-none focus:ring-2 focus:ring-forest/20";

/** Native select styled to match text inputs (custom chevron via .sel in globals.css). */
export const selectCls = `${inputCls} sel`;
/** Compact select for table row editors. */
export const selectSmCls =
  "sel rounded-md border border-line bg-white px-2 py-1.5 text-xs font-medium text-ink disabled:cursor-not-allowed disabled:opacity-50 focus:border-forest focus:outline-none focus:ring-2 focus:ring-forest/20";

/** Scroll wrapper + table classes: horizontal scroll below lg with visible
 *  edge affordance and a sticky first column (see globals.css). */
export const tableScrollCls = "thin-scroll table-scroll overflow-x-auto";
export const tableCls = "dtable w-full text-left text-sm";
export const labelCls = "mb-1 block text-xs font-semibold tracking-wide text-ink-soft uppercase";
export const btnPrimary =
  "inline-flex items-center justify-center gap-2 rounded-lg bg-forest px-4 py-2 text-sm font-semibold text-white transition hover:bg-forest-deep disabled:cursor-not-allowed disabled:opacity-50";
export const btnTerra =
  "inline-flex items-center justify-center gap-2 rounded-lg bg-terra px-4 py-2 text-sm font-semibold text-white transition hover:bg-terra-dark disabled:cursor-not-allowed disabled:opacity-50";
export const btnGhost =
  "inline-flex items-center justify-center gap-2 rounded-lg border border-line bg-white px-3 py-2 text-sm font-medium text-ink transition hover:border-forest/40 hover:text-forest disabled:cursor-not-allowed disabled:opacity-50";
export const btnSmall =
  "inline-flex items-center justify-center gap-1.5 rounded-md border border-line bg-white px-2.5 py-1.5 text-xs font-semibold text-ink transition hover:border-forest/40 hover:text-forest disabled:cursor-not-allowed disabled:opacity-50";
export const btnDanger =
  "inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50";
export const btnDangerSolid =
  "inline-flex items-center justify-center gap-2 rounded-lg bg-danger px-4 py-2 text-sm font-semibold text-white transition hover:bg-[#93291f] disabled:cursor-not-allowed disabled:opacity-50";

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
  // Cash on delivery awaiting collection is the normal state, not a warning.
  if (/(cod|cash)/.test(s)) return "gray";
  if (/(delivered|completed|paid|active|approved|published|fulfilled)/.test(s)) return "green";
  if (/(cancel|reject|suspend|failed|returned|refunded|inactive|banned)/.test(s)) return "red";
  if (/(pending|draft|processing|awaiting)/.test(s)) return "amber";
  if (/(shipped|confirmed|prepared|out_for|in_transit)/.test(s)) return "terra";
  return "gray";
}

const toneCls: Record<string, string> = {
  green: "bg-forest-soft text-forest-deep",
  terra: "bg-terra-soft text-[#9a4e2c]",
  gray: "bg-sand text-ink-soft",
  amber: "bg-amber-soft text-[#6e4f0e]",
  red: "bg-danger-soft text-danger",
  solid: "bg-forest text-white",
};

export function Badge({ children, tone = "gray" }: { children: ReactNode; tone?: string }) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-xs font-semibold whitespace-nowrap",
        toneCls[tone] ?? toneCls.gray,
      )}
    >
      {children}
    </span>
  );
}

const STATUS_LABELS: Record<string, string> = {
  cod: "cash on delivery",
  cod_pending: "cash on delivery",
  cash_on_delivery: "cash on delivery",
};

export function StatusBadge({ status }: { status: string }) {
  if (!status) return <span className="text-ink-soft">—</span>;
  const key = status.toLowerCase();
  const label = STATUS_LABELS[key] ?? status.replace(/_/g, " ");
  return <Badge tone={statusTone(status)}>{label}</Badge>;
}

/** Friendly title/message per error code — raw codes and URLs never reach users. */
function friendlyError(error: ApiError): { title: string; message: string } {
  if (error.unreachable) {
    return {
      title: "Can't reach the server",
      message: "We couldn't reach VORIO just now. Check your connection and try again.",
    };
  }
  switch (error.code) {
    case "invalid_credentials":
      return {
        title: "Incorrect email or password",
        message: "Double-check your email and password, then try again.",
      };
    case "unauthorized":
    case "session_expired":
      return {
        title: "Your session has expired",
        message: "Please sign in again to continue.",
      };
    case "forbidden":
      return {
        title: "Access denied",
        message: "Your account doesn't have permission to do that.",
      };
    case "not_found":
      return {
        title: "Not found",
        message: "We couldn't find what you were looking for. It may have been moved or removed.",
      };
    default:
      if (error.status === 401) {
        return { title: "Your session has expired", message: "Please sign in again to continue." };
      }
      if (error.status === 403) {
        return { title: "Access denied", message: "Your account doesn't have permission to do that." };
      }
      if (error.status === 404) {
        return {
          title: "Not found",
          message: "We couldn't find what you were looking for. It may have been moved or removed.",
        };
      }
      return { title: "Something went wrong", message: error.message };
  }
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
  const friendly = friendlyError(error);
  return (
    <div role="alert" className="rounded-xl border border-danger/25 bg-danger-soft px-4 py-3 text-sm text-danger">
      <p className="font-semibold">{title ?? friendly.title}</p>
      <p className="mt-0.5">{friendly.message}</p>
      {onRetry ? (
        <div className="mt-2 flex items-center gap-2">
          <button type="button" onClick={onRetry} className={btnSmall}>
            Retry
          </button>
        </div>
      ) : null}
    </div>
  );
}

export function EmptyState({
  title,
  description,
  action,
  icon,
}: {
  title: string;
  description?: string;
  action?: ReactNode;
  icon?: ReactNode;
}) {
  return (
    <div className="rounded-xl border border-dashed border-line bg-white/60 px-4 py-10 text-center">
      <span className="mx-auto mb-3 flex h-11 w-11 items-center justify-center rounded-full bg-sand text-ink-soft" aria-hidden>
        {icon ?? (
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <path d="M22 12h-6l-2 3h-4l-2-3H2" />
            <path d="M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z" />
          </svg>
        )}
      </span>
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
    <Card className="min-w-0 p-4">
      <p className="text-xs font-semibold tracking-wide text-ink-soft uppercase">{label}</p>
      <p className="mt-1.5 text-[clamp(1.05rem,2.2vw,1.5rem)] leading-tight font-bold tracking-tight whitespace-nowrap text-ink tabular-nums">{value}</p>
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
  if (pages <= 1) {
    return (
      <p className="mt-4 text-sm text-ink-soft">
        {total} item{total === 1 ? "" : "s"}
      </p>
    );
  }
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

/** Shared star rating (seller + admin review screens use the same renderer). */
export function Stars({ rating }: { rating: number | undefined }) {
  if (rating === undefined) return <span className="text-ink-soft">—</span>;
  const full = Math.round(rating);
  return (
    <span aria-label={`${rating} out of 5 stars`} className="whitespace-nowrap text-terra">
      {"★".repeat(Math.max(0, Math.min(5, full)))}{" "}
      <span className="text-ink-soft">{"☆".repeat(Math.max(0, 5 - full))}</span>
      <span className="ml-1 text-xs font-medium text-ink-soft">{rating}/5</span>
    </span>
  );
}

/**
 * Image with API-relative URL absolutizing and a graceful fallback tile
 * (initials or image glyph) when the asset is missing or fails to load —
 * never a broken-image icon.
 */
export function MediaImg({
  src,
  alt = "",
  className,
  fallbackLabel,
}: {
  src: string | null | undefined;
  alt?: string;
  className?: string;
  fallbackLabel?: string;
}) {
  const [failed, setFailed] = useState(false);
  const url = absMediaUrl(src);
  if (!url || failed) {
    const initial = (fallbackLabel?.trim().charAt(0) || "?").toUpperCase();
    return (
      <span
        className={cn("inline-flex items-center justify-center bg-sand font-semibold text-ink-soft select-none", className)}
        role="img"
        aria-label={alt || undefined}
      >
        {fallbackLabel ? initial : (
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
            <rect width="18" height="18" x="3" y="3" rx="2" ry="2" />
            <circle cx="9" cy="9" r="2" />
            <path d="m21 15-3.1-3.1a2 2 0 0 0-2.8 0L6 21" />
          </svg>
        )}
      </span>
    );
  }
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img src={url} alt={alt} loading="lazy" onError={() => setFailed(true)} className={className} />
  );
}

/** Confirmation dialog for destructive / consequential actions. Escape or
 *  backdrop click cancels; focus lands on Cancel (the safe default). */
export function ConfirmDialog({
  open,
  title,
  description,
  confirmLabel = "Confirm",
  danger = false,
  busy = false,
  onConfirm,
  onCancel,
}: {
  open: boolean;
  title: string;
  description?: ReactNode;
  confirmLabel?: string;
  danger?: boolean;
  busy?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  const cancelRef = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    if (!open) return;
    cancelRef.current?.focus();
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape" && !busy) onCancel();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, busy, onCancel]);

  if (!open) return null;
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-ink/45 p-4"
      onClick={() => {
        if (!busy) onCancel();
      }}
    >
      <div
        role="alertdialog"
        aria-modal="true"
        aria-labelledby="confirm-title"
        className="w-full max-w-md rounded-2xl border border-line bg-white p-5 shadow-xl"
        onClick={(e) => e.stopPropagation()}
      >
        <h2 id="confirm-title" className="text-base font-bold text-ink">
          {title}
        </h2>
        {description ? <div className="mt-2 text-sm text-ink-soft">{description}</div> : null}
        <div className="mt-5 flex flex-wrap justify-end gap-2">
          <button ref={cancelRef} type="button" className={btnGhost} disabled={busy} onClick={onCancel}>
            Cancel
          </button>
          <button
            type="button"
            className={danger ? btnDangerSolid : btnPrimary}
            disabled={busy}
            onClick={onConfirm}
          >
            {busy ? <Spinner label="Working…" /> : confirmLabel}
          </button>
        </div>
      </div>
    </div>
  );
}

/** VORIO logo lockup — geometric V-mark (forest + terracotta) per brand showcase. */
export function Wordmark({ size = "md", light = false }: { size?: "md" | "lg" | "sm"; light?: boolean }) {
  const mark = size === "lg" ? 34 : size === "sm" ? 24 : 28;
  const text = size === "lg" ? "text-[32px]" : size === "sm" ? "text-xl" : "text-[26px]";
  return (
    <span className="inline-flex items-center gap-2">
      <svg width={mark} height={mark * 0.76} viewBox="0 0 34 26" aria-hidden="true">
        <path d="M3 3h8.2L17 16.8 22.8 3H31L19.9 24h-5.8L3 3z" fill={light ? "#FFFFFF" : "#17493B"} />
        <path d="M22.8 3H31l-4.5 10.6-5.7-6.8z" fill="#C9724A" />
      </svg>
      <span className={cn("font-sans leading-none font-extrabold tracking-tight", light ? "text-white" : "text-forest", text)}>
        VORIO<span className="text-terra">.</span>
      </span>
    </span>
  );
}
