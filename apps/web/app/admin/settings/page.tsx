"use client";

import { useEffect, useMemo, useState, type FormEvent } from "react";
import { api, ApiError, firstSuccess } from "@/lib/api";
import { asRecord, isRecord, prettifyKey, type AnyRecord } from "@/lib/format";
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
} from "@/components/ui";

const CANDIDATES = ["/admin/settings", "/admin/platform-settings"];

function unwrap(payload: unknown): AnyRecord {
  const rec = asRecord(payload);
  if (isRecord(rec.settings)) return rec.settings;
  if (isRecord(rec.data)) return rec.data;
  return rec;
}

export default function AdminSettingsPage() {
  const { data, loading, error, reload } = useAsync(async () => {
    const payload = await firstSuccess(CANDIDATES.map((path) => async () => {
      return api.get<unknown>(path);
    }));
    return unwrap(payload);
  }, []);

  // Track which candidate actually responded (the first that succeeds).
  const [endpoint, setEndpoint] = useState(CANDIDATES[0]);
  useEffect(() => {
    if (!data) return;
    let live = true;
    (async () => {
      for (const path of CANDIDATES) {
        try {
          await api.get<unknown>(path);
          if (live) setEndpoint(path);
          break;
        } catch {
          /* try next */
        }
      }
    })();
    return () => {
      live = false;
    };
  }, [data]);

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
      out[k] = typeof v === "object" ? JSON.stringify(v) : String(v ?? "");
    });
    setValues(out);
  }, [data]);

  const entries = useMemo(() => Object.entries(values), [values]);

  function coerce(raw: string, original: unknown): unknown {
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
      payload[k] = coerce(raw, data[k]);
    });
    try {
      await firstSuccess([
        () => api.put(endpoint, payload),
        () => api.patch(endpoint, payload),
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

  return (
    <div>
      <PageHeader
        title="Platform settings"
        description="Global marketplace configuration returned by the settings API. Changes apply platform-wide."
      />

      {loading ? (
        <div className="space-y-3" aria-busy="true">
          <div className="skeleton h-32 w-full" />
          <div className="skeleton h-32 w-full" />
        </div>
      ) : error ? (
        <div className="space-y-3">
          <ErrorBanner error={error} onRetry={reload} title="Settings unavailable" />
          <p className="text-sm text-ink-soft">
            Tried {CANDIDATES.join(" and ")}. No settings endpoint responded, so nothing is editable here rather
            than inventing configuration locally.
          </p>
        </div>
      ) : entries.length === 0 ? (
        <EmptyState title="No settings returned" description="The settings endpoint responded without any configuration keys." />
      ) : (
        <form onSubmit={onSubmit} className="space-y-5">
          {saveError ? <ErrorBanner error={saveError} title="Could not save settings" /> : null}
          {saved ? (
            <p role="status" className="rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
              Platform settings saved.
            </p>
          ) : null}

          <Card className="p-5">
            <div className="grid gap-4 md:grid-cols-2">
              {entries.map(([key, raw]) => {
                const original = data?.[key];
                const obj = typeof original === "object" && original !== null;
                return (
                  <div key={key} className={obj ? "md:col-span-2" : ""}>
                    <label htmlFor={`setting-${key}`} className={labelCls}>
                      {prettifyKey(key)}
                      <span className="ml-1 font-normal normal-case">({key})</span>
                    </label>
                    {typeof original === "boolean" ? (
                      <select
                        id={`setting-${key}`}
                        value={raw}
                        onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
                        className={inputCls}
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
                        className={inputCls}
                      />
                    ) : (
                      <input
                        id={`setting-${key}`}
                        type={typeof original === "number" ? "number" : "text"}
                        step={typeof original === "number" ? "any" : undefined}
                        value={raw}
                        onChange={(e) => setValues((v) => ({ ...v, [key]: e.target.value }))}
                        className={inputCls}
                      />
                    )}
                  </div>
                );
              })}
            </div>
          </Card>

          <Card className="p-5">
            <h2 className="mb-3 text-sm font-bold text-ink">Add a setting</h2>
            <div className="flex flex-wrap items-end gap-2">
              <div className="min-w-[180px]">
                <label htmlFor="new-key" className={labelCls}>Key</label>
                <input id="new-key" value={newKey} onChange={(e) => setNewKey(e.target.value)} className={inputCls} placeholder="commission_percent" />
              </div>
              <div className="min-w-[180px] flex-1">
                <label htmlFor="new-value" className={labelCls}>Value</label>
                <input id="new-value" value={newValue} onChange={(e) => setNewValue(e.target.value)} className={inputCls} placeholder="15" />
              </div>
              <button type="button" className={btnSmall} onClick={addKey} disabled={!newKey.trim()}>
                Add key
              </button>
            </div>
            <p className="mt-2 text-xs text-ink-soft">New keys are sent as strings on save unless they match an existing typed setting.</p>
          </Card>

          <div className="flex gap-2">
            <button type="submit" disabled={saving} className={btnPrimary}>
              {saving ? <Spinner label="Saving…" /> : "Save platform settings"}
            </button>
            <button type="button" className={btnGhost} disabled={saving} onClick={() => reload()}>
              Reload from API
            </button>
          </div>
          <p className="text-xs text-ink-soft">Saving to <code className="rounded bg-sand px-1">{endpoint}</code>.</p>
        </form>
      )}
    </div>
  );
}
