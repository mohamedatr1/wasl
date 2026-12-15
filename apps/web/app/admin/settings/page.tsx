"use client";

import { useEffect, useMemo, useState, type FormEvent } from "react";
import { api, ApiError, firstSuccess } from "@/lib/api";
import { asRecord, daToMinor, groupDaInput, isRecord, minorToDaString, prettifyKey, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Spinner,
  btnGhost,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
  selectCls,
} from "@/components/ui";

const SETTINGS_PATH = "/admin/settings";
const FEE_KEY = "default_delivery_fee_minor";

const GROUPS: { title: string; hint: string; keys: string[] }[] = [
  {
    title: "General",
    hint: "How VORIO presents itself to shoppers.",
    keys: ["platform_name", "tagline", "currency", "support_email"],
  },
  {
    title: "Payments & delivery defaults",
    hint: "Used when a more specific setting doesn't apply.",
    keys: ["sandbox_payments_enabled", "default_delivery_fee_minor", "default_delivery_message"],
  },
];

const LABELS: Record<string, string> = {
  platform_name: "Platform name",
  tagline: "Tagline",
  currency: "Currency",
  support_email: "Support email",
  sandbox_payments_enabled: "Accept sandbox (test) payments",
};

function unwrap(payload: unknown): AnyRecord {
  const rec = asRecord(payload);
  if (isRecord(rec.settings)) return rec.settings;
  if (isRecord(rec.data)) return rec.data;
  return rec;
}

export default function AdminSettingsPage() {
  const { data, loading, error, reload } = useAsync(async () => {
    const payload = await firstSuccess([
      async () => api.get<unknown>(SETTINGS_PATH),
      async () => api.get<unknown>("/admin/platform-settings"),
    ]);
    return unwrap(payload);
  }, []);

  const [values, setValues] = useState<Record<string, string>>({});
  const [newKey, setNewKey] = useState("");
  const [newValue, setNewValue] = useState("");
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState<ApiError | null>(null);
  const [saved, setSaved] = useState(false);

  useEffect(() => {
    if (!data) return;
    const out: Record<string, string> = {};
    Object.entries(data).forEach(([k, v]) => {
      if (k === FEE_KEY && typeof v === "number") {
        out[k] = minorToDaString(v);
      } else {
        out[k] = typeof v === "object" ? JSON.stringify(v) : String(v ?? "");
      }
    });
    setValues(out);
  }, [data]);

  const entries = useMemo(() => Object.entries(values), [values]);

  function coerce(key: string, raw: string, original: unknown): unknown {
    if (key === FEE_KEY) return daToMinor(raw || "0");
    if (typeof original === "boolean") return raw === "true";
    if (typeof original === "number") return raw === "" ? null : Number(raw);
    if (typeof original === "object" && original !== null) {
      try {
        return JSON.parse(raw) as unknown;
      } catch {
        return raw;
      }
    }
    return raw;
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!data) return;
    setSaving(true);
    setSaveError(null);
    setSaved(false);
    const payload: AnyRecord = {};
    entries.forEach(([k, raw]) => {
      payload[k] = coerce(k, raw, data[k]);
    });
    try {
      await firstSuccess([
        () => api.put(SETTINGS_PATH, payload),
        () => api.patch(SETTINGS_PATH, payload),
      ]);
      setSaved(true);
      reload();
    } catch (err) {
      setSaveError(err instanceof ApiError ? err : new ApiError("Save failed"));
    } finally {
      setSaving(false);
    }
  }

  function addKey() {
    const k = newKey.trim();
    if (!k || values[k] !== undefined) return;
    setValues((v) => ({ ...v, [k]: newValue }));
    setNewKey("");
    setNewValue("");
  }

  const grouped = GROUPS.map((g) => ({
    ...g,
    items: g.keys.filter((k) => k in values).map((k) => [k, values[k]] as [string, string]),
  })).filter((g) => g.items.length > 0);
  const groupedKeys = new Set(GROUPS.flatMap((g) => g.keys));
  const otherItems = entries.filter(([k]) => !groupedKeys.has(k));

  function renderField(key: string, raw: string) {
    const original = data?.[key];
    const obj = typeof original === "object" && original !== null;
    const label = LABELS[key] ?? prettifyKey(key);
    return (
      <div key={key} className={obj ? "md:col-span-2" : ""}>
        <label htmlFor={`setting-${key}`} className={labelCls}>
          {label}
        </label>
        {key === "default_delivery_message" ? (
          <textarea
            id={`setting-${key}`}
            rows={2}
            value={raw}
            onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
            className={`${inputCls} autogrow`}
          />
        ) : key === FEE_KEY ? (
          <>
            <input
              id={`setting-${key}`}
              type="text"
              inputMode="decimal"
              value={raw}
              onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
              onBlur={(e) => setValues((v) => ({ ...v, [key]: groupDaInput(e.target.value) }))}
              className={inputCls}
              placeholder="500"
            />
            <p className="mt-1 text-xs text-ink-soft">In dinars (DA). Used when a wilaya has no fee of its own.</p>
          </>
        ) : typeof original === "boolean" ? (
          <select
            id={`setting-${key}`}
            value={raw}
            onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
            className={selectCls}
          >
            <option value="true">Enabled</option>
            <option value="false">Disabled</option>
          </select>
        ) : obj ? (
          <textarea
            id={`setting-${key}`}
            rows={3}
            value={raw}
            onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
            className={`${inputCls} autogrow`}
          />
        ) : (
          <input
            id={`setting-${key}`}
            type={typeof original === "number" ? "number" : key === "support_email" ? "email" : "text"}
            step={typeof original === "number" ? "any" : undefined}
            value={raw}
            onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
            className={inputCls}
          />
        )}
      </div>
    );
  }

  return (
    <div>
      <PageHeader
        title="Platform settings"
        description="Marketplace-wide configuration. Changes take effect for the whole platform."
      />

      {loading ? (
        <div className="space-y-3" aria-busy="true">
          <div className="skeleton h-32 w-full" />
          <div className="skeleton h-32 w-full" />
        </div>
      ) : error ? (
        <ErrorBanner error={error} onRetry={reload} title="Settings unavailable" />
      ) : entries.length === 0 ? (
        <EmptyState title="No settings yet" description="Platform settings will appear here once they are configured." />
      ) : (
        <form onSubmit={onSubmit} className="space-y-5">
          {saveError ? <ErrorBanner error={saveError} title="Could not save settings" /> : null}
          {saved ? (
            <p role="status" className="rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
              Settings saved.
            </p>
          ) : null}

          {grouped.map((g) => (
            <Card key={g.title} className="p-5">
              <h2 className="text-sm font-bold tracking-wide text-ink uppercase">{g.title}</h2>
              <p className="mt-0.5 mb-4 text-sm text-ink-soft">{g.hint}</p>
              <div className="grid gap-4 md:grid-cols-2">{g.items.map(([k, raw]) => renderField(k, raw))}</div>
            </Card>
          ))}

          {otherItems.length > 0 ? (
            <Card className="p-5">
              <h2 className="mb-4 text-sm font-bold tracking-wide text-ink uppercase">Other settings</h2>
              <div className="grid gap-4 md:grid-cols-2">
                {otherItems.map(([k, raw]) => renderField(k, raw))}
              </div>
            </Card>
          ) : null}

          <details className="rounded-xl border border-line bg-white/60 p-5">
            <summary className="cursor-pointer text-sm font-semibold text-ink">
              Advanced — add a new setting
            </summary>
            <div className="mt-4 flex flex-wrap items-end gap-2">
              <div className="min-w-[180px]">
                <label htmlFor="new-key" className={labelCls}>Key</label>
                <input id="new-key" value={newKey} onChange={(e) => setNewKey(e.target.value)} className={inputCls} placeholder="e.g. commission_percent" />
              </div>
              <div className="min-w-[180px] flex-1">
                <label htmlFor="new-value" className={labelCls}>Value</label>
                <input id="new-value" value={newValue} onChange={(e) => setNewValue(e.target.value)} className={inputCls} placeholder="15" />
              </div>
              <button type="button" className={btnSmall} onClick={addKey} disabled={!newKey.trim()}>
                Add setting
              </button>
            </div>
            <p className="mt-2 text-xs text-ink-soft">New settings are saved as text unless the key already exists above.</p>
          </details>

          <div className="sticky bottom-3 z-10 flex flex-wrap gap-2 rounded-xl border border-line bg-white/95 p-3 shadow-[0_2px_10px_rgba(38,34,29,0.08)] backdrop-blur">
            <button type="submit" disabled={saving} className={btnPrimary}>
              {saving ? <Spinner label="Saving…" /> : "Save settings"}
            </button>
            <button type="button" className={btnGhost} disabled={saving} onClick={() => reload()}>
              Discard changes
            </button>
          </div>
        </form>
      )}
    </div>
  );
}
