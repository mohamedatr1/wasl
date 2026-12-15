export type AnyRecord = Record<string, unknown>;

export function isRecord(v: unknown): v is AnyRecord {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

export function asRecord(v: unknown): AnyRecord {
  return isRecord(v) ? v : {};
}

export function idOf(row: AnyRecord): string {
  const v = row.id ?? row._id ?? row.uuid;
  return v === undefined || v === null ? "" : String(v);
}

/** First non-empty string/number among keys, stringified. */
export function pickStr(row: AnyRecord, keys: string[]): string {
  for (const k of keys) {
    const v = row[k];
    if (typeof v === "string" && v.trim() !== "") return v;
    if (typeof v === "number") return String(v);
  }
  return "";
}

export function pickNum(row: AnyRecord, keys: string[]): number | undefined {
  for (const k of keys) {
    const v = row[k];
    if (typeof v === "number" && Number.isFinite(v)) return v;
    if (typeof v === "string" && v.trim() !== "" && Number.isFinite(Number(v))) return Number(v);
  }
  return undefined;
}

/** Localized value: supports nested {en,fr,ar} (also under plural key, e.g. `names`), flat *_en fields, or a plain string. */
export function localized(row: AnyRecord, base: string, lang: "en" | "fr" | "ar" = "en"): string {
  for (const key of [base, `${base}s`]) {
    const direct = row[key];
    if (typeof direct === "string" && direct.trim() !== "") return direct;
    if (isRecord(direct)) {
      const inner = direct[lang] ?? direct.en ?? direct.fr;
      if (typeof inner === "string") return inner;
    }
  }
  const flat = row[`${base}_${lang}`] ?? row[`${base}_en`];
  if (typeof flat === "string") return flat;
  return "";
}

export function localizedAll(row: AnyRecord, base: string): Record<"en" | "fr" | "ar", string> {
  const out = { en: "", fr: "", ar: "" } as Record<"en" | "fr" | "ar", string>;
  (["en", "fr", "ar"] as const).forEach((lang) => {
    const flat = row[`${base}_${lang}`];
    const direct = row[base];
    const plural = row[`${base}s`];
    if (typeof flat === "string" && flat !== "") out[lang] = flat;
    else if (isRecord(direct) && typeof direct[lang] === "string") out[lang] = direct[lang] as string;
    else if (isRecord(plural) && typeof plural[lang] === "string") out[lang] = plural[lang] as string;
    else if (lang === "en" && typeof direct === "string") out[lang] = direct;
  });
  return out;
}

/**
 * *_minor integer -> dinar string, e.g. "81 300 DA" (whole dinars) or
 * "1 234,50 DA" when centimes are present. Single formatter for the whole
 * dashboard — never hand-format money in pages.
 */
export function formatMoneyMinor(minor: number | undefined | null): string {
  if (minor === undefined || minor === null || !Number.isFinite(minor)) return "—";
  const major = minor / 100;
  const whole = Number.isInteger(major);
  try {
    return new Intl.NumberFormat("fr-DZ", {
      style: "currency",
      currency: "DZD",
      minimumFractionDigits: whole ? 0 : 2,
      maximumFractionDigits: whole ? 0 : 2,
    }).format(major);
  } catch {
    return whole ? `${major} DA` : `${major.toFixed(2).replace(".", ",")} DA`;
  }
}

/** DA amount (major units) -> grouped input display, e.g. "81 300" / "1 234,5". */
export function groupDaInput(value: string): string {
  const cleaned = value.replace(/[\s\u202f\u00a0]/g, "").replace(",", ".");
  if (cleaned === "" || cleaned === "-" || cleaned === ".") return value.trim();
  const n = Number(cleaned);
  if (!Number.isFinite(n)) return value;
  const decimals = cleaned.includes(".") ? cleaned.split(".")[1].length : 0;
  try {
    return new Intl.NumberFormat("fr-DZ", {
      minimumFractionDigits: decimals,
      maximumFractionDigits: Math.max(decimals, 2),
    }).format(n);
  } catch {
    return value;
  }
}

export function daToMinor(da: string | number): number {
  const n =
    typeof da === "string"
      ? Number(da.replace(/[\s\u202f\u00a0]/g, "").replace(",", "."))
      : da;
  if (!Number.isFinite(n)) return 0;
  return Math.round(n * 100);
}

/** Origin serving relative media paths (e.g. /assets/...), derived from the API base URL. */
export function apiOrigin(): string {
  const base = process.env.NEXT_PUBLIC_API_BASE_URL ?? "http://localhost:8000/api/v1";
  try {
    return new URL(base).origin;
  } catch {
    return "http://localhost:8000";
  }
}

/** Absolutize a possibly-relative media URL against the API origin. */
export function absMediaUrl(url: string | null | undefined): string {
  if (!url) return "";
  const u = url.trim();
  if (u === "" || /^(https?:|data:|blob:)/i.test(u)) return u;
  if (u.startsWith("//")) return `https:${u}`;
  return `${apiOrigin()}${u.startsWith("/") ? "" : "/"}${u}`;
}

export function minorToDaString(minor: number | undefined): string {
  if (minor === undefined || !Number.isFinite(minor)) return "";
  return String(minor / 100);
}

export function formatDate(value: unknown): string {
  if (typeof value !== "string" || !value) return "—";
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return value;
  // Explicit 24h clock — locale "short" time renders AM markers in some ICU builds.
  return new Intl.DateTimeFormat("fr-DZ", {
    day: "numeric",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  }).format(d);
}

export function prettifyKey(key: string): string {
  return key
    .replace(/_minor$/, "")
    .replace(/_/g, " ")
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

export function truncate(s: string, n = 80): string {
  return s.length > n ? `${s.slice(0, n - 1)}…` : s;
}

/** Discount percent for a price/compare-at pair (compare_at_minor), or null when no sale. */
export function discountPercent(priceMinor: number | undefined, compareMinor: number | undefined): number | null {
  if (priceMinor === undefined || compareMinor === undefined) return null;
  if (!Number.isFinite(priceMinor) || !Number.isFinite(compareMinor)) return null;
  if (compareMinor <= priceMinor || compareMinor <= 0) return null;
  return Math.round((1 - priceMinor / compareMinor) * 100);
}

/** Lowest active variant price + that variant's compare-at (sale) price. */
export function productPricePair(p: AnyRecord): { price?: number; compare?: number } {
  const variants = Array.isArray(p.variants) ? (p.variants as AnyRecord[]) : [];
  let best: { price: number; compare?: number } | null = null;
  for (const v of variants) {
    if (v.is_active === false) continue;
    const price = pickNum(v, ["price_minor", "price"]);
    if (price === undefined) continue;
    if (!best || price < best.price) {
      best = { price, compare: pickNum(v, ["compare_at_minor"]) };
    }
  }
  if (best) return { price: best.price, compare: best.compare };
  return { price: pickNum(p, ["price_minor", "base_price_minor", "price"]) };
}
