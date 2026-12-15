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

/** *_minor integer -> "1 234,56 DA" style string. */
export function formatMoneyMinor(minor: number | undefined | null): string {
  if (minor === undefined || minor === null || !Number.isFinite(minor)) return "—";
  const major = minor / 100;
  try {
    return new Intl.NumberFormat("fr-DZ", {
      style: "currency",
      currency: "DZD",
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    }).format(major);
  } catch {
    return `${major.toFixed(2)} DA`;
  }
}

export function daToMinor(da: string | number): number {
  const n = typeof da === "string" ? Number(da.replace(",", ".")) : da;
  if (!Number.isFinite(n)) return 0;
  return Math.round(n * 100);
}

export function minorToDaString(minor: number | undefined): string {
  if (minor === undefined || !Number.isFinite(minor)) return "";
  return String(minor / 100);
}

export function formatDate(value: unknown): string {
  if (typeof value !== "string" || !value) return "—";
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return value;
  return new Intl.DateTimeFormat("fr-DZ", { dateStyle: "medium", timeStyle: "short" }).format(d);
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
