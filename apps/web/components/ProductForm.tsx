"use client";

import { useMemo, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { api, firstSuccess, toPage, ApiError } from "@/lib/api";
import {
  asRecord,
  daToMinor,
  idOf,
  localizedAll,
  minorToDaString,
  pickNum,
  pickStr,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { Card, ErrorBanner, Spinner, btnGhost, btnPrimary, btnSmall, inputCls, labelCls } from "./ui";

interface VariantRow {
  sku: string;
  attributesText: string;
  priceDa: string;
  stock: string;
}

const STATUS_OPTIONS = ["draft", "pending_review", "published", "suspended", "archived"];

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
      sku: pickStr(rec, ["sku"]),
      attributesText,
      priceDa: minorToDaString(pickNum(rec, ["price_minor", "price"])),
      stock: String(pickNum(rec, ["stock_quantity", "stock", "inventory_quantity", "quantity"]) ?? 0),
    };
  });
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
    status: pickStr(row, ["status", "publish_status"]) || "draft",
  });
  const [imageText, setImageText] = useState(productImages(row).join("\n"));
  const [variants, setVariants] = useState<VariantRow[]>(() =>
    initial ? productVariants(row) : [{ sku: "", attributesText: "", priceDa: "", stock: "0" }],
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
    return {
      categories: cats ? toPage<AnyRecord>(cats, 1, 100).items : [],
      brands: brands ? toPage<AnyRecord>(brands, 1, 100).items : [],
    };
  }, []);

  const imageUrls = useMemo(
    () => imageText.split(/\r?\n/).map((s) => s.trim()).filter(Boolean),
    [imageText],
  );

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
      setError(new ApiError("English title is required (title_en).", { code: "validation_error" }));
      return;
    }
    const cleanVariants = variants.filter((v) => v.priceDa.trim() !== "" || v.sku.trim() !== "" || v.attributesText.trim() !== "");
    if (cleanVariants.length === 0) {
      setError(new ApiError("Add at least one variant with a price.", { code: "validation_error" }));
      return;
    }
    const media = imageUrls.map((url) => ({ url }));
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
      sku: values.sku || undefined,
      status: values.status,
      publish_status: values.status,
      is_active: values.status === "published",
      images: media,
      media,
      image_urls: imageUrls,
      variants: cleanVariants.map((v) => ({
        ...(v.sku.trim() ? { sku: v.sku.trim() } : {}),
        attributes: parseAttributes(v.attributesText),
        price_minor: daToMinor(v.priceDa || "0"),
        stock: Number(v.stock || 0),
        stock_quantity: Number(v.stock || 0),
        inventory_quantity: Number(v.stock || 0),
      })),
    };
    if (values.category_id) payload.category_id = values.category_id;
    if (values.brand_id) payload.brand_id = values.brand_id;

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
            value={values[key]}
            onChange={(e) => set(key, e.target.value)}
            className={inputCls}
          />
        ) : (
          <input id={key} value={values[key]} onChange={(e) => set(key, e.target.value)} className={inputCls} />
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
              <select
                id="category_id"
                value={values.category_id}
                onChange={(e) => set("category_id", e.target.value)}
                className={inputCls}
              >
                <option value="">Select a category…</option>
                {catalog.data.categories.map((c) => (
                  <option key={idOf(c)} value={idOf(c)}>
                    {pickStr(c, ["name_en", "name", "title_en", "title"]) || idOf(c)}
                  </option>
                ))}
              </select>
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
                  ? "From the live catalog."
                  : "Catalog lists were unavailable — enter the category ID directly."}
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
                className={inputCls}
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
              {catalog.data?.brands.length ? "From the live catalog." : "Catalog lists were unavailable — enter the brand ID directly, or leave empty."}
            </p>
          </div>
          <div>
            <label htmlFor="sku" className={labelCls}>
              Product SKU
            </label>
            <input id="sku" value={values.sku} onChange={(e) => set("sku", e.target.value)} className={inputCls} placeholder="e.g. VOR-1001" />
          </div>
          <div>
            <label htmlFor="status" className={labelCls}>
              Publish status
            </label>
            <select id="status" value={values.status} onChange={(e) => set("status", e.target.value)} className={inputCls}>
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
        <h2 className="text-sm font-bold tracking-wide text-ink uppercase">Photos (media by URL)</h2>
        <p className="mt-1 mb-3 text-sm text-ink-soft">
          Paste one image URL per line. The API has no binary upload endpoint in this contract, so photos are
          attached by URL — use permanent, publicly reachable image links.
        </p>
        <label htmlFor="images" className={labelCls}>
          Image URLs
        </label>
        <textarea
          id="images"
          rows={4}
          value={imageText}
          onChange={(e) => setImageText(e.target.value)}
          className={inputCls}
          placeholder={"https://…/photo-1.jpg\nhttps://…/photo-2.jpg"}
        />
        {imageUrls.length > 0 ? (
          <div className="mt-3 flex flex-wrap gap-2" aria-label="Image previews">
            {imageUrls.map((url, i) => (
              // eslint-disable-next-line @next/next/no-img-element
              <img key={i} src={url} alt={`Product photo ${i + 1}`} className="h-20 w-28 rounded-lg border border-line object-cover" loading="lazy" />
            ))}
          </div>
        ) : null}
      </Card>

      <Card className="p-5">
        <div className="mb-1 flex items-center justify-between gap-3">
          <h2 className="text-sm font-bold tracking-wide text-ink uppercase">Variants &amp; inventory</h2>
          <button
            type="button"
            className={btnSmall}
            onClick={() => setVariants((v) => [...v, { sku: "", attributesText: "", priceDa: "", stock: "0" }])}
          >
            + Add variant
          </button>
        </div>
        <p className="mb-3 text-sm text-ink-soft">
          Attributes as <code className="rounded bg-sand px-1">Color=Red; Size=M</code>. Prices are entered in DA
          and sent as <code className="rounded bg-sand px-1">price_minor</code>.
        </p>
        <div className="thin-scroll overflow-x-auto">
          <table className="w-full min-w-[640px] text-left text-sm">
            <thead>
              <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                <th scope="col" className="pb-2 pr-2 font-semibold">Variant SKU</th>
                <th scope="col" className="pb-2 pr-2 font-semibold">Attributes</th>
                <th scope="col" className="pb-2 pr-2 font-semibold">Price (DA)</th>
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
                    <input aria-label={`Variant ${i + 1} attributes`} value={v.attributesText} onChange={(e) => updateVariant(i, { attributesText: e.target.value })} className={inputCls} placeholder="Color=Red; Size=M" />
                  </td>
                  <td className="py-2 pr-2">
                    <input aria-label={`Variant ${i + 1} price in DA`} type="number" min="0" step="any" value={v.priceDa} onChange={(e) => updateVariant(i, { priceDa: e.target.value })} className={inputCls} placeholder="0.00" />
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

      <div className="flex flex-wrap gap-2">
        <button type="submit" disabled={saving} className={btnPrimary}>
          {saving ? <Spinner label="Saving…" /> : mode === "create" ? "Create product" : "Save changes"}
        </button>
        <button type="button" disabled={saving} className={btnGhost} onClick={() => router.back()}>
          Cancel
        </button>
      </div>
    </form>
  );
}
