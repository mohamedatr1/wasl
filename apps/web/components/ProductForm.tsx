"use client";

import { useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import { ChevronDown } from "lucide-react";
import { CategoryIcon } from "./CategoryIcon";
import { useRouter } from "next/navigation";
import { api, firstSuccess, toPage, ApiError } from "@/lib/api";
import {
  asRecord,
  daToMinor,
  groupDaInput,
  idOf,
  localizedAll,
  minorToDaString,
  pickNum,
  pickStr,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Card, ErrorBanner, MediaImg, Spinner, btnGhost, btnPrimary, btnSmall, inputCls, labelCls, selectCls } from "./ui";
import { ImageUploadButton } from "./ImageUploadButton";

interface VariantRow {
  /** Backend variant id for existing variants (patch matches by id). */
  id?: string;
  sku: string;
  attributesText: string;
  priceDa: string;
  compareDa: string;
  stock: string;
}

/** Statuses accepted by the backend product schemas. */
const STATUS_OPTIONS = ["draft", "published", "moderation", "suspended"];

function normalizeProductStatus(raw: string): string {
  if (STATUS_OPTIONS.includes(raw)) return raw;
  if (raw === "pending_review") return "moderation";
  if (raw === "archived") return "suspended";
  return "draft";
}

function productImages(row: AnyRecord): string[] {
  const candidates: unknown[] = [row.images, row.media, row.image_urls, row.imageUrls];
  for (const c of candidates) {
    if (Array.isArray(c)) {
      const urls = c
        .map((x) => (typeof x === "string" ? x : isRecordLike(x) ? pickStr(x, ["url", "src", "image_url"]) : ""))
        .filter(Boolean);
      if (urls.length) return urls;
    }
  }
  const single = pickStr(row, ["image_url", "image", "thumbnail_url"]);
  return single ? [single] : [];
}

function isRecordLike(v: unknown): v is AnyRecord {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

interface PhotoRow {
  url: string;
  alt_text: string;
  variant_id: string;
  is_primary: boolean;
}

/** Parse existing media records (variant_id / is_primary / alt_text) with string fallback. */
function productPhotos(row: AnyRecord): PhotoRow[] {
  const raw = Array.isArray(row.media) ? (row.media as unknown[]) : [];
  const out: PhotoRow[] = [];
  raw.forEach((m) => {
    if (typeof m === "string") {
      if (m) out.push({ url: m, alt_text: "", variant_id: "", is_primary: false });
    } else if (isRecordLike(m)) {
      const url = pickStr(m, ["url", "src", "image_url"]);
      if (!url) return;
      const vid = m.variant_id;
      out.push({
        url,
        alt_text: pickStr(m, ["alt_text"]),
        variant_id: vid !== null && vid !== undefined ? String(vid) : "",
        is_primary: m.is_primary === true,
      });
    }
  });
  if (out.length) {
    if (!out.some((o) => o.is_primary)) out[0].is_primary = true;
    return out;
  }
  return productImages(row).map((url, i) => ({ url, alt_text: "", variant_id: "", is_primary: i === 0 }));
}

function productVariants(row: AnyRecord): VariantRow[] {
  const arr = Array.isArray(row.variants) ? (row.variants as unknown[]) : [];
  if (arr.length === 0) {
    // Fall back to product-level price/stock fields if the API flattens them.
    const price = pickNum(row, ["price_minor", "price", "base_price_minor"]);
    return [
      {
        sku: pickStr(row, ["sku"]),
        attributesText: "",
        priceDa: price !== undefined ? minorToDaString(price) : "",
        compareDa: "",
        stock: String(pickNum(row, ["stock_quantity", "stock", "inventory_quantity", "quantity"]) ?? ""),
      },
    ];
  }
  return arr.map((v) => {
    const rec = asRecord(v);
    const attrs = rec.attributes;
    const attributesText = isRecordLike(attrs)
      ? Object.entries(attrs).map(([k, val]) => `${k}=${String(val)}`).join("; ")
      : typeof attrs === "string"
        ? attrs
        : pickStr(rec, ["options_text", "attributes_text"]);
    return {
      id: pickStr(rec, ["id"]) || undefined,
      sku: pickStr(rec, ["sku"]),
      attributesText,
      priceDa: minorToDaString(pickNum(rec, ["price_minor", "price"])),
      compareDa: minorToDaString(pickNum(rec, ["compare_at_minor"])) ?? "",
      stock: String(pickNum(rec, ["stock_quantity", "stock", "inventory_quantity", "quantity"]) ?? 0),
    };
  });
}

interface CategoryOption {
  id: string;
  label: string;
  slug: string;
  icon?: string;
}

/** Public catalog categories arrive as a tree (roots with children); flatten
 *  so child categories (where most products sit) are selectable and preselect. */
function flattenCategories(items: AnyRecord[]): CategoryOption[] {
  const out: CategoryOption[] = [];
  const walk = (list: AnyRecord[], parents: string[]) => {
    for (const c of list) {
      const id = idOf(c);
      const names = isRecordLike(c.names) ? (c.names as AnyRecord) : {};
      const own =
        (typeof names.en === "string" && names.en) ||
        pickStr(c, ["name_en", "name", "title_en", "title"]) ||
        id;
      if (id) {
        out.push({
          id,
          label: [...parents, own].join(" / "),
          slug: pickStr(c, ["slug"]),
          icon: pickStr(c, ["icon"]) || undefined,
        });
      }
      const kids = Array.isArray(c.children) ? (c.children as AnyRecord[]) : [];
      if (kids.length) walk(kids, [...parents, own]);
    }
  };
  walk(items, []);
  return out;
}

/** Category picker with per-category icons (native selects can't render icons). */
function CategoryDropdown({
  options,
  value,
  onChange,
}: {
  options: CategoryOption[];
  value: string;
  onChange: (id: string) => void;
}) {
  const [open, setOpen] = useState(false);
  const wrapRef = useRef<HTMLDivElement>(null);
  const selected = options.find((o) => o.id === value);

  useEffect(() => {
    if (!open) return;
    const onDown = (e: MouseEvent) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target as Node)) setOpen(false);
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setOpen(false);
    };
    document.addEventListener("mousedown", onDown);
    document.addEventListener("keydown", onKey);
    return () => {
      document.removeEventListener("mousedown", onDown);
      document.removeEventListener("keydown", onKey);
    };
  }, [open]);

  return (
    <div ref={wrapRef} className="relative">
      <button
        type="button"
        aria-haspopup="listbox"
        aria-expanded={open}
        onClick={() => setOpen((v) => !v)}
        className="flex w-full items-center gap-2 rounded-lg border border-line bg-white px-3 py-2 text-left text-sm text-ink transition focus:border-forest focus:ring-2 focus:ring-forest/20 focus:outline-none"
      >
        {selected ? (
          <>
            <CategoryIcon slug={selected.slug} iconName={selected.icon} size={17} className="text-forest" />
            <span className="min-w-0 flex-1 truncate">{selected.label}</span>
          </>
        ) : (
          <span className="flex-1 text-ink-soft">Select a category…</span>
        )}
        <ChevronDown size={15} className="shrink-0 text-ink-soft" aria-hidden />
      </button>
      {open ? (
        <ul
          role="listbox"
          aria-label="Categories"
          className="absolute top-full right-0 left-0 z-30 mt-1 max-h-64 overflow-y-auto rounded-xl border border-line bg-white py-1 shadow-xl"
        >
          {options.map((o) => (
            <li key={o.id}>
              <button
                type="button"
                role="option"
                aria-selected={o.id === value}
                onClick={() => {
                  onChange(o.id);
                  setOpen(false);
                }}
                className={`flex w-full items-center gap-2.5 px-3 py-2 text-left text-sm transition hover:bg-cream ${
                  o.id === value ? "bg-sand font-semibold text-ink" : "text-ink"
                }`}
              >
                <CategoryIcon slug={o.slug} iconName={o.icon} size={16} className="text-forest" />
                <span className="truncate">{o.label}</span>
              </button>
            </li>
          ))}
        </ul>
      ) : null}
    </div>
  );
}

function parseAttributes(text: string): AnyRecord {
  const out: AnyRecord = {};
  text.split(/[;\n]/).forEach((part) => {
    const idx = part.indexOf("=");
    if (idx > 0) out[part.slice(0, idx).trim()] = part.slice(idx + 1).trim();
  });
  return out;
}

export function ProductForm({
  mode,
  initial,
}: {
  mode: "create" | "edit";
  initial?: AnyRecord | null;
}) {
  const router = useRouter();
  const row = initial ?? {};
  const title = localizedAll(row, "title");
  const altTitle = localizedAll(row, "name");
  const description = localizedAll(row, "description");
  const [values, setValues] = useState({
    title_en: title.en || altTitle.en,
    title_fr: title.fr || altTitle.fr,
    title_ar: title.ar || altTitle.ar,
    description_en: description.en,
    description_fr: description.fr,
    description_ar: description.ar,
    category_id: pickStr(row, ["category_id", "categoryId"]) || (isRecordLike(row.category) ? idOf(row.category) : ""),
    brand_id: pickStr(row, ["brand_id", "brandId"]) || (isRecordLike(row.brand) ? idOf(row.brand) : ""),
    sku: pickStr(row, ["sku"]),
    status: normalizeProductStatus(pickStr(row, ["status", "publish_status"])),
  });
  const [photoRows, setPhotoRows] = useState<PhotoRow[]>(() => productPhotos(row));
  function updatePhotoRows(next: PhotoRow[]) {
    setPhotoRows(next);
  }
  function updatePhoto(i: number, patch: Partial<PhotoRow>) {
    updatePhotoRows(photoRows.map((r, idx) => (idx === i ? { ...r, ...patch } : r)));
  }
  function addPhoto(url = "") {
    updatePhotoRows([...photoRows, { url, alt_text: "", variant_id: "", is_primary: photoRows.length === 0 }]);
  }
  function makeCover(i: number) {
    updatePhotoRows(photoRows.map((r, idx) => ({ ...r, is_primary: idx === i })));
  }
  const [variants, setVariants] = useState<VariantRow[]>(() =>
    initial ? productVariants(row) : [{ sku: "", attributesText: "", priceDa: "", compareDa: "", stock: "0" }],
  );
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);

  // Category / brand options from the public catalog if available; manual ID entry remains as fallback.
  const catalog = useAsync(async () => {
    const [cats, brands] = await Promise.all([
      firstSuccess([
        () => api.get<unknown>("/categories"),
        () => api.get<unknown>("/catalog/categories"),
        () => api.get<unknown>("/admin/categories"),
      ]).catch(() => null),
      firstSuccess([
        () => api.get<unknown>("/brands"),
        () => api.get<unknown>("/catalog/brands"),
        () => api.get<unknown>("/admin/brands"),
      ]).catch(() => null),
    ]);
    const flatCats = cats ? flattenCategories(toPage<AnyRecord>(cats, 1, 100).items) : [];
    // Guarantee the product's current category is always an option, even if
    // the catalog page returned does not include it.
    const currentCatId = pickStr(row, ["category_id", "categoryId"]) || (isRecordLike(row.category) ? idOf(row.category) : "");
    if (currentCatId && !flatCats.some((c) => c.id === currentCatId)) {
      const cat = isRecordLike(row.category) ? row.category : {};
      const catNames = isRecordLike(cat.names) ? (cat.names as AnyRecord) : {};
      const label =
        (typeof catNames.en === "string" && (catNames.en as string)) ||
        pickStr(cat, ["name_en", "name", "title_en", "title", "slug"]) ||
        `Category ${currentCatId}`;
      flatCats.unshift({ id: currentCatId, label, slug: pickStr(cat, ["slug"]), icon: pickStr(cat, ["icon"]) || undefined });
    }
    return {
      categories: flatCats,
      brands: brands ? toPage<AnyRecord>(brands, 1, 100).items : [],
    };
  }, []);

  const variantOptions = variants
    .map((v, idx) => ({
      id: v.id || "",
      label: v.attributesText.trim() || v.sku.trim() || `Variant ${idx + 1}`,
    }))
    .filter((o) => o.id);

  function set(key: keyof typeof values, v: string) {
    setValues((prev) => ({ ...prev, [key]: v }));
  }

  function updateVariant(i: number, patch: Partial<VariantRow>) {
    setVariants((prev) => prev.map((v, idx) => (idx === i ? { ...v, ...patch } : v)));
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    if (!values.title_en.trim()) {
      setError(new ApiError("Give the product an English title.", { code: "validation_error" }));
      return;
    }
    const cleanVariants = variants.filter((v) => v.priceDa.trim() !== "" || v.sku.trim() !== "" || v.attributesText.trim() !== "");
    if (cleanVariants.length === 0) {
      setError(new ApiError("Add at least one variant with a price.", { code: "validation_error" }));
      return;
    }
    const cleanedPhotos = photoRows
      .filter((r) => r.url.trim() !== "")
      .map((r, i) => ({
        url: r.url.trim(),
        alt_text: r.alt_text.trim() || undefined,
        variant_id: r.variant_id ? Number(r.variant_id) : undefined,
        is_primary: r.is_primary,
        sort_order: i,
      }));
    const coverIdx = cleanedPhotos.findIndex((r) => r.is_primary);
    cleanedPhotos.forEach((r, i) => {
      r.is_primary = coverIdx >= 0 ? i === coverIdx : i === 0;
    });
    const media = cleanedPhotos;
    const imageUrls = cleanedPhotos.map((r) => r.url);
    // Backend requires a product SKU and a SKU per variant. Existing variants
    // keep theirs; blanks are auto-generated as <productsku>-V<n>.
    const productSku = values.sku.trim() || `PRD-${Date.now().toString(36).toUpperCase()}`;
    const payload: AnyRecord = {
      title: { en: values.title_en, fr: values.title_fr, ar: values.title_ar },
      title_en: values.title_en,
      title_fr: values.title_fr,
      title_ar: values.title_ar,
      name: values.title_en,
      name_en: values.title_en,
      description: { en: values.description_en, fr: values.description_fr, ar: values.description_ar },
      description_en: values.description_en,
      description_fr: values.description_fr,
      description_ar: values.description_ar,
      sku: productSku,
      status: values.status,
      publish_status: values.status,
      is_active: values.status === "published",
      images: media,
      media,
      image_urls: imageUrls,
      variants: cleanVariants.map((v, i) => {
        const vid = v.id ? Number(v.id) : NaN;
        return {
          // Existing variants MUST carry their id or the backend treats the
          // row as a create and collides on SKU (409).
          ...(Number.isFinite(vid) ? { id: vid } : {}),
          sku: v.sku.trim() || `${productSku}-V${i + 1}`,
          attributes: parseAttributes(v.attributesText),
          price_minor: daToMinor(v.priceDa || "0"),
          ...(v.compareDa.trim() !== "" ? { compare_at_minor: daToMinor(v.compareDa) } : {}),
          stock: Number(v.stock || 0),
          stock_quantity: Number(v.stock || 0),
          inventory_quantity: Number(v.stock || 0),
        };
      }),
    };
    const catNum = Number(values.category_id);
    if (values.category_id && Number.isFinite(catNum)) payload.category_id = catNum;
    else if (values.category_id) payload.category_id = values.category_id;
    const brandNum = Number(values.brand_id);
    if (values.brand_id && Number.isFinite(brandNum)) payload.brand_id = brandNum;
    else if (values.brand_id) payload.brand_id = values.brand_id;

    setSaving(true);
    try {
      if (mode === "create") {
        await api.post("/seller/products", payload);
      } else {
        await api.patch(`/seller/products/${idOf(row)}`, payload);
      }
      router.push("/seller/products");
    } catch (err) {
      setError(err instanceof ApiError ? err : new ApiError("Save failed"));
      setSaving(false);
    }
  }

  const localizedField = (base: "title" | "description", lang: "en" | "fr" | "ar", textarea = false) => {
    const key = `${base}_${lang}` as keyof typeof values;
    return (
      <div>
        <label htmlFor={key} className={labelCls}>
          {base === "title" ? "Title" : "Description"}{" "}
          <span className="normal-case">({lang === "en" ? "English" : lang === "fr" ? "Français" : "العربية"})</span>
          {base === "title" && lang === "en" ? " *" : ""}
        </label>
        {textarea ? (
          <textarea
            id={key}
            rows={3}
            dir={lang === "ar" ? "auto" : undefined}
            value={values[key]}
            onChange={(e) => set(key, e.target.value)}
            className={`${inputCls} autogrow`}
          />
        ) : (
          <input
            id={key}
            dir={lang === "ar" ? "auto" : undefined}
            value={values[key]}
            onChange={(e) => set(key, e.target.value)}
            className={inputCls}
          />
        )}
      </div>
    );
  };

  return (
    <form onSubmit={onSubmit} className="space-y-5">
      {error ? <ErrorBanner error={error} title="Could not save this product" /> : null}

      <Card className="p-5">
        <h2 className="mb-4 text-sm font-bold tracking-wide text-ink uppercase">Localized content</h2>
        <div className="grid gap-4 md:grid-cols-3">
          {localizedField("title", "en")}
          {localizedField("title", "fr")}
          {localizedField("title", "ar")}
        </div>
        <div className="mt-4 grid gap-4 md:grid-cols-3">
          {localizedField("description", "en", true)}
          {localizedField("description", "fr", true)}
          {localizedField("description", "ar", true)}
        </div>
      </Card>

      <Card className="p-5">
        <h2 className="mb-4 text-sm font-bold tracking-wide text-ink uppercase">Classification</h2>
        <div className="grid gap-4 md:grid-cols-2">
          <div>
            <label htmlFor="category_id" className={labelCls}>
              Category
            </label>
            {catalog.data && catalog.data.categories.length > 0 ? (
              <CategoryDropdown
                options={catalog.data.categories}
                value={values.category_id}
                onChange={(id) => set("category_id", id)}
              />
            ) : (
              <input
                id="category_id"
                value={values.category_id}
                onChange={(e) => set("category_id", e.target.value)}
                className={inputCls}
                placeholder="Category ID"
              />
            )}
            <p className="mt-1 text-xs text-ink-soft">
              {catalog.loading
                ? "Loading categories…"
                : catalog.data?.categories.length
                  ? "Categories shoppers browse on the storefront."
                  : "Categories couldn't be loaded — enter the category ID directly."}
            </p>
          </div>
          <div>
            <label htmlFor="brand_id" className={labelCls}>
              Brand
            </label>
            {catalog.data && catalog.data.brands.length > 0 ? (
              <select
                id="brand_id"
                value={values.brand_id}
                onChange={(e) => set("brand_id", e.target.value)}
                className={selectCls}
              >
                <option value="">Select a brand…</option>
                {catalog.data.brands.map((b) => (
                  <option key={idOf(b)} value={idOf(b)}>
                    {pickStr(b, ["name_en", "name", "title_en", "title"]) || idOf(b)}
                  </option>
                ))}
              </select>
            ) : (
              <input
                id="brand_id"
                value={values.brand_id}
                onChange={(e) => set("brand_id", e.target.value)}
                className={inputCls}
                placeholder="Brand ID (optional)"
              />
            )}
            <p className="mt-1 text-xs text-ink-soft">
              {catalog.data?.brands.length ? "Brands shoppers recognize on the storefront." : "Brands couldn't be loaded — enter the brand ID directly, or leave empty."}
            </p>
          </div>
          <div>
            <label htmlFor="sku" className={labelCls}>
              Product SKU
            </label>
            <input id="sku" value={values.sku} onChange={(e) => set("sku", e.target.value)} className={inputCls} placeholder="e.g. WAS-1001" />
          </div>
          <div>
            <label htmlFor="status" className={labelCls}>
              Publish status
            </label>
            <select id="status" value={values.status} onChange={(e) => set("status", e.target.value)} className={selectCls}>
              {STATUS_OPTIONS.map((s) => (
                <option key={s} value={s}>
                  {s.replace(/_/g, " ")}
                </option>
              ))}
            </select>
          </div>
        </div>
      </Card>

      <Card className="p-5">
        <h2 className="text-sm font-bold tracking-wide text-ink uppercase">Photos</h2>
        <p className="mt-1 mb-3 text-sm text-ink-soft">
          Upload photos from your device or paste image links. Drag order with Up/Down; the photo marked{" "}
          <span className="font-semibold text-ink">Cover</span> is the primary image. You can attach a photo to a specific
          variant so buyers see it when they pick that variant.
        </p>
        <div className="space-y-3">
          {photoRows.map((photo, i) => (
            <div key={i} className="rounded-xl border border-line bg-white p-3">
              <div className="flex flex-wrap items-start gap-3">
                <MediaImg
                  src={photo.url}
                  alt={photo.alt_text || `Product photo ${i + 1}`}
                  fallbackLabel={values.title_en || "Photo"}
                  className="h-16 w-20 shrink-0 rounded-lg border border-line object-cover text-xs"
                />
                <div className="min-w-[220px] flex-1 space-y-2">
                  <div className="flex flex-wrap items-center gap-2">
                    <input
                      value={photo.url}
                      aria-label={`Photo ${i + 1} link`}
                      onChange={(e) => updatePhoto(i, { url: e.target.value })}
                      className={inputCls}
                      placeholder="https://…/photo.jpg"
                    />
                    <ImageUploadButton
                      kind="product"
                      label="Upload"
                      onUploaded={(res) => updatePhoto(i, { url: res.url })}
                    />
                  </div>
                  <div className="flex flex-wrap items-center gap-2">
                    <input
                      value={photo.alt_text}
                      aria-label={`Photo ${i + 1} alt text`}
                      onChange={(e) => updatePhoto(i, { alt_text: e.target.value })}
                      className={`${inputCls} min-w-[160px] flex-1`}
                      placeholder="Alt text (describes the photo)"
                    />
                    <select
                      aria-label={`Photo ${i + 1} variant`}
                      value={photo.variant_id}
                      onChange={(e) => updatePhoto(i, { variant_id: e.target.value })}
                      className={`${selectCls} w-auto min-w-[150px]`}
                      disabled={variantOptions.length === 0}
                      title={variantOptions.length === 0 ? "Save the product first to attach photos to newly created variants" : undefined}
                    >
                      <option value="">All variants</option>
                      {variantOptions.map((o) => (
                        <option key={o.id} value={o.id}>
                          {o.label}
                        </option>
                      ))}
                    </select>
                  </div>
                </div>
                <div className="flex flex-wrap items-center gap-1.5">
                  {photo.is_primary ? (
                    <span className="shrink-0 rounded-full bg-forest-soft px-2 py-1 text-[10px] font-bold tracking-wide text-forest uppercase">
                      Cover
                    </span>
                  ) : (
                    <button
                      type="button"
                      className={btnSmall}
                      aria-label={`Make photo ${i + 1} the cover`}
                      onClick={() => makeCover(i)}
                    >
                      Make cover
                    </button>
                  )}
                  <button
                    type="button"
                    className={btnSmall}
                    disabled={i === 0}
                    aria-label="Move photo up"
                    onClick={() => {
                      const next = [...photoRows];
                      const t = next[i - 1];
                      next[i - 1] = next[i];
                      next[i] = t;
                      updatePhotoRows(next);
                    }}
                  >
                    Up
                  </button>
                  <button
                    type="button"
                    className={btnSmall}
                    disabled={i === photoRows.length - 1}
                    aria-label="Move photo down"
                    onClick={() => {
                      const next = [...photoRows];
                      const t = next[i + 1];
                      next[i + 1] = next[i];
                      next[i] = t;
                      updatePhotoRows(next);
                    }}
                  >
                    Down
                  </button>
                  <button
                    type="button"
                    className={`${btnSmall} hover:border-danger hover:text-danger`}
                    aria-label={`Remove photo ${i + 1}`}
                    onClick={() => {
                      const next = photoRows.filter((_, j) => j !== i);
                      if (next.length && !next.some((r) => r.is_primary)) next[0].is_primary = true;
                      updatePhotoRows(next);
                    }}
                  >
                    Remove
                  </button>
                </div>
              </div>
            </div>
          ))}
          <div className="flex flex-wrap items-center gap-2">
            <button type="button" className={btnGhost} onClick={() => addPhoto("")}>
              + Add photo
            </button>
            <ImageUploadButton
              kind="product"
              label="Upload photo"
              className={btnGhost}
              onUploaded={(res) => addPhoto(res.url)}
            />
          </div>
          <p className="text-xs text-ink-soft">
            JPEG, PNG, WebP or GIF up to 5 MB. Uploaded photos are stored by the API and appear immediately in the
            storefront gallery.
          </p>
        </div>
      </Card>

      <Card className="p-5">
        <div className="mb-1 flex items-center justify-between gap-3">
          <h2 className="text-sm font-bold tracking-wide text-ink uppercase">Variants &amp; inventory</h2>
          <button
            type="button"
            className={btnSmall}
            onClick={() => setVariants((v) => [...v, { sku: "", attributesText: "", priceDa: "", compareDa: "", stock: "0" }])}
          >
            + Add variant
          </button>
        </div>
        <p className="mb-3 text-sm text-ink-soft">
          Describe each variant's options, e.g. <code className="rounded bg-sand px-1">Color=Red; Size=M</code>.
          Prices are in dinars (DA). An optional compare-at price shows as a struck-through sale price. New variants
          left without a SKU are given one automatically from the product SKU (e.g.{" "}
          <code className="rounded bg-sand px-1">…-V1</code>).
        </p>
        <div className="thin-scroll table-scroll overflow-x-auto">
          <table className="dtable w-full min-w-[780px] text-left text-sm">
            <thead>
              <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                <th scope="col" className="pb-2 pr-2 font-semibold">Variant SKU</th>
                <th scope="col" className="pb-2 pr-2 font-semibold">Attributes</th>
                <th scope="col" className="pb-2 pr-2 font-semibold">Price (DA)</th>
                <th scope="col" className="pb-2 pr-2 font-semibold">Compare-at (DA)</th>
                <th scope="col" className="pb-2 pr-2 font-semibold">Stock</th>
                <th scope="col" className="pb-2 font-semibold"><span className="sr-only">Remove</span></th>
              </tr>
            </thead>
            <tbody>
              {variants.map((v, i) => (
                <tr key={i} className="border-b border-line/60 last:border-0">
                  <td className="py-2 pr-2">
                    <input aria-label={`Variant ${i + 1} SKU`} value={v.sku} onChange={(e) => updateVariant(i, { sku: e.target.value })} className={inputCls} placeholder="SKU-RED-M" />
                  </td>
                  <td className="py-2 pr-2">
                    <input aria-label={`Variant ${i + 1} attributes`} title={v.attributesText} value={v.attributesText} onChange={(e) => updateVariant(i, { attributesText: e.target.value })} className={inputCls} placeholder="Color=Red; Size=M" />
                  </td>
                  <td className="py-2 pr-2">
                    <input
                      aria-label={`Variant ${i + 1} price in DA`}
                      type="text"
                      inputMode="decimal"
                      value={v.priceDa}
                      onChange={(e) => updateVariant(i, { priceDa: e.target.value })}
                      onBlur={(e) => updateVariant(i, { priceDa: groupDaInput(e.target.value) })}
                      className={inputCls}
                      placeholder="0"
                    />
                  </td>
                  <td className="py-2 pr-2">
                    <input
                      aria-label={`Variant ${i + 1} compare-at price in DA`}
                      type="text"
                      inputMode="decimal"
                      value={v.compareDa}
                      onChange={(e) => updateVariant(i, { compareDa: e.target.value })}
                      onBlur={(e) => updateVariant(i, { compareDa: groupDaInput(e.target.value) })}
                      className={inputCls}
                      placeholder="Optional"
                    />
                  </td>
                  <td className="py-2 pr-2">
                    <input aria-label={`Variant ${i + 1} stock`} type="number" min="0" step="1" value={v.stock} onChange={(e) => updateVariant(i, { stock: e.target.value })} className={inputCls} />
                  </td>
                  <td className="py-2">
                    <button
                      type="button"
                      className={`${btnSmall} hover:border-danger hover:text-danger`}
                      disabled={variants.length <= 1}
                      onClick={() => setVariants((prev) => prev.filter((_, idx) => idx !== i))}
                      aria-label={`Remove variant ${i + 1}`}
                    >
                      Remove
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Card>

      <div className="sticky bottom-3 z-10 flex flex-wrap items-center gap-2 rounded-xl border border-line bg-white/95 p-3 shadow-[0_2px_10px_rgba(38,34,29,0.08)] backdrop-blur">
        <button type="submit" disabled={saving} className={btnPrimary}>
          {saving ? <Spinner label="Saving…" /> : mode === "create" ? "Create product" : "Save changes"}
        </button>
        <button type="button" disabled={saving} className={btnGhost} onClick={() => router.back()}>
          Cancel
        </button>
        <span className="ml-auto hidden text-xs text-ink-soft sm:inline">Drafts stay private until you publish.</span>
      </div>
    </form>
  );
}
