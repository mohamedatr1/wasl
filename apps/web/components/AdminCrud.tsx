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
import { CategoryIcon } from "./CategoryIcon";
import {
  Badge,
  Card,
  ConfirmDialog,
  EmptyState,
  ErrorBanner,
  MediaImg,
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
  selectCls,
  tableCls,
  tableScrollCls,
} from "./ui";

export interface FieldDef {
  key: string;
  label: string;
  type?: "text" | "number" | "money" | "percent" | "textarea" | "url" | "select" | "checkbox" | "datetime";
  options?: string[];
  required?: boolean;
  placeholder?: string;
  help?: string;
}

export interface ColumnDef {
  key: string;
  label: string;
  format?: "money" | "moneyOrDash" | "date" | "bool" | "status" | "image" | "percent" | "days" | "categoryIcon";
  /** Hide below md (secondary columns stay reachable via horizontal scroll on print/detail). */
  hideOnMobile?: boolean;
}

function cellValue(row: AnyRecord, col: ColumnDef) {
  const v = row[col.key];
  switch (col.format) {
    case "categoryIcon":
      return (
        <span className="inline-flex h-9 w-9 items-center justify-center rounded-lg bg-sand text-forest" title={pickStr(row, ["slug"])}>
          <CategoryIcon slug={pickStr(row, ["slug"])} iconName={pickStr(row, ["icon"]) || undefined} size={18} />
        </span>
      );
    case "money":
      return formatMoneyMinor(pickNum(row, [col.key]));
    case "moneyOrDash": {
      const n = pickNum(row, [col.key]);
      return n === undefined || n === 0 ? <span className="text-ink-soft">—</span> : formatMoneyMinor(n);
    }
    case "percent": {
      const bps = pickNum(row, [col.key]);
      if (bps === undefined) return <span className="text-ink-soft">—</span>;
      const pct = bps / 100;
      return `${Number.isInteger(pct) ? pct : pct.toFixed(1)}%`;
    }
    case "days": {
      const min = pickNum(row, ["estimated_days_min"]);
      const max = pickNum(row, ["estimated_days_max"]);
      if (min === undefined && max === undefined) return <span className="text-ink-soft">—</span>;
      if (min !== undefined && max !== undefined && min !== max) return `${min}–${max} days`;
      return `${min ?? max} day${(min ?? max) === 1 ? "" : "s"}`;
    }
    case "date":
      return formatDate(v);
    case "bool":
      return v === true ? (
        <Badge tone="green">Active</Badge>
      ) : (
        <Badge tone="gray">Inactive</Badge>
      );
    case "status":
      return <StatusBadge status={typeof v === "string" ? v : ""} />;
    case "image": {
      const url = typeof v === "string" ? v : pickStr(row, ["image_url", "url", "icon_url", "logo_url"]);
      const label =
        pickStr(row, ["name", "title_en", "title", "code"]) ||
        (row.title && typeof row.title === "object" ? pickStr(row.title as AnyRecord, ["en"]) : "");
      return (
        <MediaImg
          src={url || undefined}
          alt={label}
          fallbackLabel={label}
          className="h-9 w-10 rounded-md border border-line object-cover text-xs"
        />
      );
    }
    default: {
      if (typeof v === "number") return new Intl.NumberFormat("fr-DZ").format(v);
      if (typeof v === "boolean") return v ? "Yes" : "No";
      if (v === undefined || v === null || v === "") return "—";
      if (Array.isArray(v)) return `${v.length} item${v.length === 1 ? "" : "s"}`;
      if (isRecord(v)) {
        const inner = v.en ?? v.name ?? v.title;
        return typeof inner === "string" ? (
          <span title={inner}>{truncate(inner, 90)}</span>
        ) : (
          "—"
        );
      }
      return <span title={String(v)}>{truncate(String(v), 90)}</span>;
    }
  }
}

/** Build create/update payload; money fields are entered in DA and sent as *_minor. */
function buildPayload(fields: FieldDef[], values: Record<string, string>): AnyRecord {
  const payload: AnyRecord = {};
  for (const f of fields) {
    const raw = values[f.key] ?? "";
    if (f.type === "money") payload[f.key] = daToMinor(raw || "0");
    else if (f.type === "percent") payload[f.key] = Math.round(Number(raw || 0) * 100);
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
    else if (f.type === "percent") {
      const bps = pickNum(row, [f.key]);
      out[f.key] = bps === undefined ? "" : String(bps / 100);
    }
    else if (f.type === "checkbox") out[f.key] = row[f.key] === false ? "false" : "true";
    else if (f.key === "product_ids" && Array.isArray(row[f.key])) out[f.key] = (row[f.key] as unknown[]).join(", ");
    else if (f.type === "datetime") {
      // Normalize ISO timestamps (with Z/offset) to the datetime-local value
      // format; otherwise the input renders blank and saving would send an
      // empty value, wiping the stored schedule.
      const v = row[f.key];
      out[f.key] = typeof v === "string" ? v.replace(" ", "T").slice(0, 16) : "";
    }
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
  const [pendingDelete, setPendingDelete] = useState<AnyRecord | null>(null);
  const [deleting, setDeleting] = useState(false);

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

  async function onDeleteConfirmed() {
    if (!pendingDelete) return;
    setDeleting(true);
    setActionError(null);
    try {
      await api.delete(`${endpoint}/${idOf(pendingDelete)}`);
      setPendingDelete(null);
      reload();
    } catch (err) {
      setActionError(err instanceof ApiError ? err : new ApiError("Delete failed"));
      setPendingDelete(null);
    } finally {
      setDeleting(false);
    }
  }

  const deleteLabel = pendingDelete
    ? pickStr(pendingDelete, ["name", "title", "code", "email", "slug"]) ||
      (pendingDelete.title && typeof pendingDelete.title === "object"
        ? pickStr(pendingDelete.title as AnyRecord, ["en"])
        : "") ||
      idOf(pendingDelete)
    : "";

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
                      dir={f.key.endsWith("_ar") ? "auto" : undefined}
                      value={values[f.key] ?? ""}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={`${inputCls} autogrow`}
                      placeholder={f.placeholder}
                    />
                  ) : f.type === "select" ? (
                    <select
                      id={`f-${f.key}`}
                      required={f.required}
                      value={values[f.key] ?? ""}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={selectCls}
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
                      className={selectCls}
                    >
                      <option value="true">Active</option>
                      <option value="false">Inactive</option>
                    </select>
                  ) : (
                    <input
                      id={`f-${f.key}`}
                      type={f.type === "number" || f.type === "money" || f.type === "percent" ? "number" : f.type === "datetime" ? "datetime-local" : f.type === "url" ? "url" : "text"}
                      step={f.type === "number" || f.type === "money" || f.type === "percent" ? "any" : undefined}
                      min={f.type === "percent" ? "0" : undefined}
                      max={f.type === "percent" ? "100" : undefined}
                      required={f.required}
                      value={values[f.key] ?? ""}
                      onChange={(e) => setValues((v) => ({ ...v, [f.key]: e.target.value }))}
                      className={inputCls}
                      placeholder={f.placeholder}
                    />
                  )}
                  {f.help ? <p className="mt-1 text-xs text-ink-soft">{f.help}</p> : null}
                  {f.type === "money" ? (
                    <p className="mt-1 text-xs text-ink-soft">Amount in dinars (DA).</p>
                  ) : null}
                  {f.type === "percent" ? (
                    <p className="mt-1 text-xs text-ink-soft">Percentage off, e.g. 15 for 15% off.</p>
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

      <div className="mb-3 max-w-sm">
        <label htmlFor="crud-search" className={labelCls}>
          Search
        </label>
        <input
          id="crud-search"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className={inputCls}
          placeholder="Filter the loaded results…"
        />
      </div>

      <Card className="p-4">
        {loading ? (
          <TableSkeleton />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} />
        ) : rows.length === 0 ? (
          <EmptyState
            title={search ? "No matching results" : "Nothing here yet"}
            description={
              search
                ? "No records match your search. Try a different term."
                : "New records you create will appear here."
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
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[640px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  {columns.map((c) => (
                    <th key={c.key} scope="col" className={`px-3 py-2 font-semibold whitespace-nowrap ${c.hideOnMobile ? "hidden md:table-cell" : ""}`}>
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
                      <td key={c.key} className={`px-3 py-2.5 whitespace-nowrap text-ink ${c.hideOnMobile ? "hidden md:table-cell" : ""}`}>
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
                              className="inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50"
                              disabled={deleting}
                              onClick={() => setPendingDelete(row)}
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

      <ConfirmDialog
        open={pendingDelete !== null}
        title={`Delete “${deleteLabel}”?`}
        description="This permanently removes the record. This cannot be undone."
        confirmLabel="Delete"
        danger
        busy={deleting}
        onConfirm={() => void onDeleteConfirmed()}
        onCancel={() => setPendingDelete(null)}
      />
    </div>
  );
}
