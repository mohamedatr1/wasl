"use client";

import { useMemo, useState, type FormEvent } from "react";
import { api, toPage, ApiError } from "@/lib/api";
import {
  formatMoneyMinor,
  idOf,
  isRecord,
  localized,
  pickNum,
  pickStr,
  productPricePair,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Badge,
  Card,
  ConfirmDialog,
  Drawer,
  EmptyState,
  ErrorBanner,
  MediaImg,
  PageHeader,
  PriceCell,
  Spinner,
  TableSkeleton,
  btnDanger,
  btnGhost,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
  selectCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

interface FormValues {
  title_en: string;
  title_fr: string;
  title_ar: string;
  slug: string;
  description_en: string;
  description_fr: string;
  description_ar: string;
  image_url: string;
  sort_order: string;
  is_active: string;
}

const EMPTY_FORM: FormValues = {
  title_en: "",
  title_fr: "",
  title_ar: "",
  slug: "",
  description_en: "",
  description_fr: "",
  description_ar: "",
  image_url: "",
  sort_order: "0",
  is_active: "true",
};

function formFromRow(row: AnyRecord): FormValues {
  const title = isRecord(row.title) ? (row.title as AnyRecord) : {};
  const description = isRecord(row.description) ? (row.description as AnyRecord) : {};
  return {
    title_en: String(title.en ?? ""),
    title_fr: String(title.fr ?? ""),
    title_ar: String(title.ar ?? ""),
    slug: pickStr(row, ["slug"]),
    description_en: String(description.en ?? ""),
    description_fr: String(description.fr ?? ""),
    description_ar: String(description.ar ?? ""),
    image_url: pickStr(row, ["image_url"]),
    sort_order: String(pickNum(row, ["sort_order"]) ?? 0),
    is_active: row.is_active === false ? "false" : "true",
  };
}

export default function AdminCollectionsPage() {
  const [editing, setEditing] = useState<AnyRecord | "new" | null>(null);
  const [values, setValues] = useState<FormValues>(EMPTY_FORM);
  const [productIds, setProductIds] = useState<string[]>([]);
  const [productSearch, setProductSearch] = useState("");
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState<ApiError | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [pendingDelete, setPendingDelete] = useState<AnyRecord | null>(null);
  const [deleting, setDeleting] = useState(false);

  const { data, loading, error, reload } = useAsync(async () => {
    const payload = await api.get<unknown>("/admin/collections");
    return toPage<AnyRecord>(payload, 1, 100).items;
  }, []);

  const products = useAsync(async () => {
    if (editing === null) return [] as AnyRecord[];
    const payload = await api.get<unknown>("/admin/products?page=1&limit=100").catch(() => null);
    return payload ? toPage<AnyRecord>(payload, 1, 100).items : [];
  }, [editing !== null]);

  const rows = data ?? [];
  const catalog = useMemo(() => {
    const q = productSearch.trim().toLowerCase();
    const all = products.data ?? [];
    if (!q) return all;
    return all.filter((p) =>
      `${localized(p, "title") || localized(p, "name")} ${pickStr(p, ["sku"])}`.toLowerCase().includes(q),
    );
  }, [products.data, productSearch]);

  function openCreate() {
    setEditing("new");
    setValues(EMPTY_FORM);
    setProductIds([]);
    setProductSearch("");
    setSaveError(null);
  }

  function openEdit(row: AnyRecord) {
    setEditing(row);
    setValues(formFromRow(row));
    setProductIds(
      Array.isArray(row.product_ids) ? (row.product_ids as unknown[]).map((v) => String(v)) : [],
    );
    setProductSearch("");
    setSaveError(null);
  }

  function set(key: keyof FormValues, v: string) {
    setValues((prev) => ({ ...prev, [key]: v }));
  }

  function toggleProduct(pid: string) {
    setProductIds((prev) => (prev.includes(pid) ? prev.filter((x) => x !== pid) : [...prev, pid]));
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!editing) return;
    setSaving(true);
    setSaveError(null);
    const payload: AnyRecord = {
      slug: values.slug.trim(),
      title: { en: values.title_en.trim(), fr: values.title_fr.trim(), ar: values.title_ar.trim() },
      description: {
        en: values.description_en.trim(),
        fr: values.description_fr.trim(),
        ar: values.description_ar.trim(),
      },
      image_url: values.image_url.trim() || undefined,
      is_active: values.is_active === "true",
      sort_order: Number(values.sort_order || 0),
      product_ids: productIds.map((x) => Number(x)).filter((n) => Number.isFinite(n)),
    };
    try {
      if (editing === "new") {
        await api.post("/admin/collections", payload);
      } else {
        await api.patch(`/admin/collections/${idOf(editing)}`, payload);
      }
      setEditing(null);
      reload();
    } catch (err) {
      setSaveError(err instanceof ApiError ? err : new ApiError("Save failed"));
    } finally {
      setSaving(false);
    }
  }

  async function confirmDelete() {
    if (!pendingDelete) return;
    setDeleting(true);
    setActionError(null);
    try {
      await api.delete(`/admin/collections/${idOf(pendingDelete)}`);
      setPendingDelete(null);
      reload();
    } catch (err) {
      setActionError(err instanceof ApiError ? err : new ApiError("Delete failed"));
      setPendingDelete(null);
    } finally {
      setDeleting(false);
    }
  }

  const field = (id: keyof FormValues, label: string, opts: { textarea?: boolean; placeholder?: string; dirAuto?: boolean } = {}) => (
    <div>
      <label htmlFor={`col-${id}`} className={labelCls}>{label}</label>
      {opts.textarea ? (
        <textarea
          id={`col-${id}`}
          rows={3}
          dir={opts.dirAuto ? "auto" : undefined}
          value={values[id]}
          onChange={(e) => set(id, e.target.value)}
          className={`${inputCls} autogrow`}
          placeholder={opts.placeholder}
        />
      ) : (
        <input
          id={`col-${id}`}
          dir={opts.dirAuto ? "auto" : undefined}
          value={values[id]}
          onChange={(e) => set(id, e.target.value)}
          className={inputCls}
          placeholder={opts.placeholder}
        />
      )}
    </div>
  );

  return (
    <div>
      <PageHeader
        title="Featured collections"
        description="Curated collections surfaced on the storefront, including featured placements."
        actions={
          <button type="button" className={btnPrimary} onClick={openCreate}>
            New collection
          </button>
        }
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={5} cols={5} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Collections unavailable" />
        ) : rows.length === 0 ? (
          <EmptyState
            title="No collections yet"
            description="Create a curated collection to feature products on the storefront."
            action={
              <button type="button" className={btnPrimary} onClick={openCreate}>
                New collection
              </button>
            }
          />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[720px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="px-3 py-2 font-semibold">Cover</th>
                  <th scope="col" className="px-3 py-2 font-semibold">Collection</th>
                  <th scope="col" className="hidden px-3 py-2 font-semibold md:table-cell">Slug</th>
                  <th scope="col" className="px-3 py-2 font-semibold">Products</th>
                  <th scope="col" className="hidden px-3 py-2 font-semibold md:table-cell">Order</th>
                  <th scope="col" className="px-3 py-2 font-semibold">Active</th>
                  <th scope="col" className="px-3 py-2 text-right font-semibold">Actions</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((c, i) => {
                  const id = idOf(c) || String(i);
                  const title = localized(c, "title") || localized(c, "name") || pickStr(c, ["title_en"]) || "Collection";
                  const count = Array.isArray(c.product_ids) ? (c.product_ids as unknown[]).length : 0;
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="px-3 py-2.5">
                        <MediaImg src={pickStr(c, ["image_url"]) || undefined} alt={title} fallbackLabel={title} className="h-9 w-14 rounded-md border border-line object-cover text-xs" />
                      </td>
                      <td className="px-3 py-2.5 font-medium text-ink">{title}</td>
                      <td className="hidden px-3 py-2.5 text-ink-soft md:table-cell">{pickStr(c, ["slug"]) || "—"}</td>
                      <td className="px-3 py-2.5 text-ink tabular-nums">{count} item{count === 1 ? "" : "s"}</td>
                      <td className="hidden px-3 py-2.5 text-ink tabular-nums md:table-cell">{pickNum(c, ["sort_order"]) ?? "—"}</td>
                      <td className="px-3 py-2.5">
                        {c.is_active === false ? <Badge tone="gray">Inactive</Badge> : <Badge tone="green">Active</Badge>}
                      </td>
                      <td className="px-3 py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          <button type="button" className={btnSmall} onClick={() => openEdit(c)}>
                            Edit
                          </button>
                          <button type="button" className={btnDanger} disabled={deleting} onClick={() => setPendingDelete(c)}>
                            Delete
                          </button>
                        </span>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>

      <Drawer
        open={editing !== null}
        title={editing === "new" ? "New collection" : "Edit collection"}
        subtitle={editing !== "new" && editing ? pickStr(editing, ["slug"]) || undefined : "Featured on the storefront"}
        onClose={() => setEditing(null)}
      >
        <form onSubmit={onSubmit} className="space-y-4">
          {saveError ? <ErrorBanner error={saveError} /> : null}

          <div className="grid gap-4 sm:grid-cols-3">
            {field("title_en", "Title (EN)", { placeholder: "Summer essentials" })}
            {field("title_fr", "Title (FR)")}
            {field("title_ar", "Title (Arabic)", { dirAuto: true })}
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            {field("slug", "Slug", { placeholder: "summer-essentials" })}
            <div>
              <label htmlFor="col-active" className={labelCls}>Status</label>
              <select id="col-active" value={values.is_active} onChange={(e) => set("is_active", e.target.value)} className={selectCls}>
                <option value="true">Active</option>
                <option value="false">Inactive</option>
              </select>
            </div>
          </div>
          <div className="grid gap-4 sm:grid-cols-3">
            {field("description_en", "Description (EN)", { textarea: true })}
            {field("description_fr", "Description (FR)", { textarea: true })}
            {field("description_ar", "Description (Arabic)", { textarea: true, dirAuto: true })}
          </div>
          <div className="grid gap-4 sm:grid-cols-[1fr_140px]">
            {field("image_url", "Cover image link", { placeholder: "https://…/cover.jpg" })}
            {field("sort_order", "Sort order")}
          </div>
          {values.image_url.trim() ? (
            <MediaImg src={values.image_url} alt="Collection cover preview" fallbackLabel={values.title_en || "Cover"} className="h-28 w-full rounded-xl border border-line bg-sand object-cover text-sm" />
          ) : null}

          <div className="border-t border-line pt-4">
            <h3 className="text-sm font-bold text-ink">Products in this collection</h3>
            <p className="mt-0.5 text-xs text-ink-soft">
              {productIds.length} selected · tick products to include them, in the order shown.
            </p>
            <input
              aria-label="Search products"
              value={productSearch}
              onChange={(e) => setProductSearch(e.target.value)}
              className={`${inputCls} mt-3`}
              placeholder="Search the catalog by name or SKU…"
            />
            {products.loading ? (
              <div className="skeleton mt-3 h-40 w-full" aria-busy="true" />
            ) : catalog.length === 0 ? (
              <p className="mt-3 text-sm text-ink-soft">No products match your search.</p>
            ) : (
              <ul className="thin-scroll mt-3 max-h-72 space-y-1 overflow-y-auto rounded-xl border border-line p-2">
                {catalog.map((p) => {
                  const pid = idOf(p);
                  const checked = productIds.includes(pid);
                  const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
                  const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
                  const t = localized(p, "title") || localized(p, "name") || "Untitled product";
                  return (
                    <li key={pid}>
                      <label className="flex cursor-pointer items-center gap-3 rounded-lg px-2 py-1.5 transition hover:bg-cream">
                        <input
                          type="checkbox"
                          checked={checked}
                          onChange={() => toggleProduct(pid)}
                          className="h-4 w-4 shrink-0 accent-[#17493B]"
                        />
                        <MediaImg src={thumb || undefined} alt="" fallbackLabel={t} className="h-9 w-9 shrink-0 rounded-md border border-line object-cover text-xs" />
                        <span className="min-w-0 flex-1">
                          <span className="block truncate text-sm font-medium text-ink" title={t}>{t}</span>
                          <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || "—"}</span>
                        </span>
                        <PriceCell align="right" {...productPricePair(p)} />
                      </label>
                    </li>
                  );
                })}
              </ul>
            )}
          </div>

          <div className="flex flex-wrap gap-2 border-t border-line pt-4">
            <button type="submit" disabled={saving} className={btnPrimary}>
              {saving ? <Spinner label="Saving…" /> : editing === "new" ? "Create collection" : "Save changes"}
            </button>
            <button type="button" className={btnGhost} disabled={saving} onClick={() => setEditing(null)}>
              Cancel
            </button>
          </div>
        </form>
      </Drawer>

      <ConfirmDialog
        open={pendingDelete !== null}
        title={`Delete “${pendingDelete ? localized(pendingDelete, "title") || pickStr(pendingDelete, ["slug"]) || "collection" : ""}”?`}
        description="The collection will be removed from the storefront. This cannot be undone."
        confirmLabel="Delete collection"
        danger
        busy={deleting}
        onConfirm={() => void confirmDelete()}
        onCancel={() => setPendingDelete(null)}
      />
    </div>
  );
}
