"use client";

import { useMemo, useState, type FormEvent } from "react";
import { api, qs, toPage, ApiError } from "@/lib/api";
import {
  daToMinor,
  formatDate,
  formatMoneyMinor,
  idOf,
  isRecord,
  localizedAll,
  minorToDaString,
  pickNum,
  pickStr,
  truncate,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Badge,
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Pagination,
  Spinner,
  StatusBadge,
  TableSkeleton,
  btnGhost,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
} from "./ui";

export interface FieldDef {
  key: string;
  label: string;
  type?: "text" | "number" | "money" | "textarea" | "url" | "select" | "checkbox" | "datetime";
  options?: string[];
  required?: boolean;
  placeholder?: string;
  help?: string;
}

export interface ColumnDef {
  key: string;
  label: string;
  format?: "money" | "date" | "bool" | "status" | "image";
}

function cellValue(row: AnyRecord, col: ColumnDef) {
  const v = row[col.key];
  switch (col.format) {
    case "money":
      return formatMoneyMinor(pickNum(row, [col.key]));
    case "date":
      return formatDate(v);
    case "bool":
      return v === true ? <Badge tone="green">Yes</Badge> : <span className="text-ink-soft">No</span>;
    case "status":
      return <StatusBadge status={typeof v === "string" ? v : ""} />;
    case "image": {
      const url = typeof v === "string" ? v : pickStr(row, ["image_url", "url", "icon_url"]);
      return url ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={url} alt="" className="h-9 w-14 rounded-md border border-line object-cover" loading="lazy" />
      ) : (
        <span className="text-ink-soft">—</span>
      );
    }
    default: {
      if (typeof v === "number") return new Intl.NumberFormat("fr-DZ").format(v);
      if (typeof v === "boolean") return v ? "Yes" : "No";
      if (v === undefined || v === null || v === "") return "—";
      if (Array.isArray(v)) return `${v.length} item${v.length === 1 ? "" : "s"}`;
      if (isRecord(v)) {
        const inner = v.en ?? v.name ?? v.title;
        return typeof inner === "string" ? truncate(inner, 90) : "—";
      }
      return truncate(String(v), 90);
    }
  }
}

/** Build create/update payload; money fields are entered in DA and sent as *_minor. */
function buildPayload(fields: FieldDef[], values: Record<string, string>): AnyRecord {
  const payload: AnyRecord = {};
  for (const f of fields) {
    const raw = values[f.key] ?? "";
    if (f.type === "money") payload[f.key] = daToMinor(raw || "0");
    else if (f.type === "number") payload[f.key] = raw === "" ? undefined : Number(raw);
    else if (f.type === "checkbox") payload[f.key] = raw === "true";
    else if (raw !== "" || f.required) payload[f.key] = raw;
  }
  // Mirror localized groups: name_en/name_fr/name_ar -> name:{en,fr,ar}
  const groups = new Map<string, Record<string, string>>();
  for (const f of fields) {
    const m = f.key.match(/^(.+)_(en|fr|ar)$/);
    if (m) {
      const [, base, lang] = m;
      if (!groups.has(base)) groups.set(base, {});
      groups.get(base)![lang] = values[f.key] ?? "";
    }
  }
  groups.forEach((langs, base) => {
    if (Object.values(langs).some(Boolean)) {
      payload[base] = { ...langs };
      // Tolerate pluralized schema keys (e.g. categories expose `names`).
      payload[`${base}s`] = { ...langs };
    }
  });
  // product_ids is entered as comma-separated IDs but sent as an array.
  if (typeof payload.product_ids === "string") {
    payload.product_ids = (payload.product_ids as string).split(",").map((s) => s.trim()).filter(Boolean);
  }
  return payload;
}

function prefill(fields: FieldDef[], row: AnyRecord | null): Record<string, string> {
  const out: Record<string, string> = {};
  for (const f of fields) {
    if (!row) {
      out[f.key] = f.type === "checkbox" ? "true" : "";
      continue;
    }
    if (f.type === "money") out[f.key] = minorToDaString(pickNum(row, [f.key])) ?? "";
    else if (f.type === "checkbox") out[f.key] = row[f.key] === false ? "false" : "true";
    else if (f.key === "product_ids" && Array.isArray(row[f.key])) out[f.key] = (row[f.key] as unknown[]).join(", ");
    else {
      const loc = f.key.match(/^(.+)_(en|fr|ar)$/);
      if (loc) {
        out[f.key] = localizedAll(row, loc[1])[loc[2] as "en" | "fr" | "ar"];
      } else {
        const v = row[f.key];
        out[f.key] = v === undefined || v === null ? "" : String(v);
      }
    }
  }
  return out;
}

/**
 * Generic admin CRUD table driven by a real REST endpoint:
 * GET {endpoint}?page&limit, POST, PATCH {endpoint}/{id}, DELETE {endpoint}/{id}.
 */
export function AdminCrud({
  title,
  description,
  endpoint,
  listEndpoint,
  fields,
  columns,
  createLabel = "New item",
  allowCreate = true,
  allowEdit = true,
  allowDelete = true,
}: {
  title: string;
  description?: string;
  endpoint: string;
  /** GET list path when it differs from the mutation base (e.g. public /brands). */
  listEndpoint?: string;
  fields: FieldDef[];
  columns: ColumnDef[];
  createLabel?: string;
  allowCreate?: boolean;
  allowEdit?: boolean;
  allowDelete?: boolean;
}) {
  const [page, setPage] = useState(1);
  const limit = 20;
  const [search, setSearch] = useState("");
  const [editing, setEditing] = useState<AnyRecord | "new" | null>(null);
  const [values, setValues] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState<ApiError | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);

  const listPath = listEndpoint ?? endpoint;
  const { data, loading, error, reload } = useAsync(
    async () => toPage<AnyRecord>(await api.get<unknown>(`${listPath}${qs({ page, limit })}`), page, limit),
    [listPath, page],
  );

  const rows = useMemo(() => {
    const items = data?.items ?? [];
    const q = search.trim().toLowerCase();
    const filtered = q ? items.filter((r) => JSON.stringify(r).toLowerCase().includes(q)) : items;
    // Some list endpoints ignore page/limit and return everything; slice
    // client-side only in that case so pagination still works.
    if (filtered.length > limit) return filtered.slice((page - 1) * limit, page * limit);
    return filtered;
  }, [data, search, page]);

  function openCreate() {
    setEditing("new");
    setValues(prefill(fields, null));
    setSaveError(null);
  }
  function openEdit(row: AnyRecord) {
    setEditing(row);
    setValues(prefill(fields, row));
    setSaveError(null);
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!editing) return;
    setSaving(true);
    setSaveError(null);
    try {
      const payload = buildPayload(fields, values);
      if (editing === "new") {
        await api.post(endpoint, payload);
      } else {
        await api.patch(`${endpoint}/${idOf(editing)}`, payload);
      }
      setEditing(null);
      reload();
    } catch (err) {
      setSaveError(err instanceof ApiError ? err : new ApiError("Save failed"));
    } finally {
      setSaving(false);
    }
  }

  async function onDelete(row: AnyRecord) {
    const label = pickStr(row, ["name", "title", "code", "email", "slug"]) || idOf(row);
    if (!window.confirm(`Delete “${label}”? This cannot be undone.`)) return;
    setActionError(null);
    try {
      await api.delete(`${endpoint}/${idOf(row)}`);
      reload();
    } catch (err) {
      setActionError(err instanceof ApiError ? err : new ApiError("Delete failed"));
    }
  }

  const isEditing = editing !== null;

  return (
    <div>
      <PageHeader
        title={title}
        description={description}
        actions={
          allowCreate ? (
            <button type="button" className={btnPrimary} onClick={openCreate}>
              {createLabel}
            </button>
          ) : undefined
        }
      />

      {actionError ? (
        <div className="mb-4">
          <ErrorBanner error={actionError} onRetry={reload} />
        </div>
      ) : null}

      {isEditing ? (
        <Card className="mb-5 p-5">
          <h2 className="mb-4 text-base font-bold text-ink">
            {editing === "new" ? createLabel : "Edit item"}
          </h2>
          {saveError ? (
            <div className="mb-4">
              <ErrorBanner error={saveError} />
            </div>
          ) : null}
          <form onSubmit={onSubmit}>
            <div className="grid gap-4 sm:grid-cols-2">
              {fields.map((f) => (
                <div key={f.key} className={f.type === "textarea" ? "sm:col-span-2" : ""}>
                  <label htmlFor={`f-${f.key}`} className={labelCls}>
                    {f.label}
                    {f.required ? " *" : ""}
                  </label>
                  {f.type === "textarea" ? (
                    <textarea
                      id={`f-${f.key}`}
                      required={f.required}
                      rows={3}
                      value={values[f.key] ?? ""}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={inputCls}
                      placeholder={f.placeholder}
                    />
                  ) : f.type === "select" ? (
                    <select
                      id={`f-${f.key}`}
                      required={f.required}
                      value={values[f.key] ?? ""}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={inputCls}
                    >
                      <option value="">Select…</option>
                      {(f.options ?? []).map((o) => (
                        <option key={o} value={o}>
                          {o.replace(/_/g, " ")}
                        </option>
                      ))}
                    </select>
                  ) : f.type === "checkbox" ? (
                    <select
                      id={`f-${f.key}`}
                      value={values[f.key] ?? "true"}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={inputCls}
                    >
                      <option value="true">Yes / Active</option>
                      <option value="false">No / Inactive</option>
                    </select>
                  ) : (
                    <input
                      id={`f-${f.key}`}
                      type={f.type === "number" || f.type === "money" ? "number" : f.type === "datetime" ? "datetime-local" : f.type === "url" ? "url" : "text"}
                      step={f.type === "number" || f.type === "money" ? "any" : undefined}
                      required={f.required}
                      value={values[f.key] ?? ""}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={inputCls}
                      placeholder={f.placeholder}
                    />
                  )}
                  {f.help ? <p className="mt-1 text-xs text-ink-soft">{f.help}</p> : null}
                  {f.type === "money" ? (
                    <p className="mt-1 text-xs text-ink-soft">Enter an amount in DA; it is sent as minor units.</p>
                  ) : null}
                </div>
              ))}
            </div>
            <div className="mt-5 flex gap-2">
              <button type="submit" disabled={saving} className={btnPrimary}>
                {saving ? <Spinner label="Saving…" /> : "Save"}
              </button>
              <button type="button" disabled={saving} className={btnGhost} onClick={() => setEditing(null)}>
                Cancel
              </button>
            </div>
          </form>
        </Card>
      ) : null}

      <Card className="p-4">
        <div className="mb-3 max-w-sm">
          <label htmlFor="crud-search" className={labelCls}>
            Search this page
          </label>
          <input
            id="crud-search"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className={inputCls}
            placeholder="Filter loaded rows…"
          />
        </div>

        {loading ? (
          <TableSkeleton />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} />
        ) : rows.length === 0 ? (
          <EmptyState
            title={search ? "No matching rows" : "Nothing here yet"}
            description={
              search
                ? "No rows on this page match your search."
                : "Records created through this screen will appear here."
            }
            action={
              allowCreate ? (
                <button type="button" className={btnPrimary} onClick={openCreate}>
                  {createLabel}
                </button>
              ) : undefined
            }
          />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[640px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  {columns.map((c) => (
                    <th key={c.key} scope="col" className="px-3 py-2 font-semibold whitespace-nowrap">
                      {c.label}
                    </th>
                  ))}
                  {(allowEdit || allowDelete) && (
                    <th scope="col" className="px-3 py-2 text-right font-semibold whitespace-nowrap">
                      Actions
                    </th>
                  )}
                </tr>
              </thead>
              <tbody>
                {rows.map((row, i) => (
                  <tr key={idOf(row) || i} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                    {columns.map((c) => (
                      <td key={c.key} className="px-3 py-2.5 whitespace-nowrap text-ink">
                        {cellValue(row, c)}
                      </td>
                    ))}
                    {(allowEdit || allowDelete) && (
                      <td className="px-3 py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          {allowEdit ? (
                            <button type="button" className={btnSmall} onClick={() => openEdit(row)}>
                              Edit
                            </button>
                          ) : null}
                          {allowDelete ? (
                            <button
                              type="button"
                              className={`${btnSmall} hover:border-danger hover:text-danger`}
                              onClick={() => void onDelete(row)}
                            >
                              Delete
                            </button>
                          ) : null}
                        </span>
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Card>

      {data && !error ? (
        <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} />
      ) : null}
    </div>
  );
}
