"use client";

import { useEffect, useState, type FormEvent } from "react";
import { api, ApiError, firstSuccess } from "@/lib/api";
import { asRecord, isRecord, localizedAll, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Card,
  ErrorBanner,
  MediaImg,
  PageHeader,
  Spinner,
  btnGhost,
  btnPrimary,
  inputCls,
  labelCls,
} from "@/components/ui";
import { ImageUploadButton } from "@/components/ImageUploadButton";

function unwrapStore(payload: unknown): AnyRecord {
  const rec = asRecord(payload);
  if (isRecord(rec.store)) return rec.store;
  if (isRecord(rec.profile)) return rec.profile;
  return rec;
}

export default function SellerStorePage() {
  const { data, loading, error, reload } = useAsync(async () => {
    // Contract: GET /seller/store. Fall back to /seller/profile and /seller/me spellings.
    const payload = await firstSuccess([
      () => api.get<unknown>("/seller/store"),
      () => api.get<unknown>("/seller/profile"),
      () => api.get<unknown>("/seller/me"),
      () => api.get<unknown>("/seller"),
    ]);
    return unwrapStore(payload);
  }, []);

  const [values, setValues] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState<ApiError | null>(null);
  const [saved, setSaved] = useState(false);
  const [loadedFor, setLoadedFor] = useState<string>("");

  useEffect(() => {
    if (!data) return;
    const key = JSON.stringify(data);
    if (loadedFor === key) return;
    setLoadedFor(key);
    const name = localizedAll(data, "name");
    const desc = localizedAll(data, "description");
    setValues({
      name_en: name.en || pickStr(data, ["store_name", "title_en"]),
      name_fr: name.fr,
      name_ar: name.ar,
      description_en: desc.en,
      description_fr: desc.fr,
      description_ar: desc.ar,
      slug: pickStr(data, ["slug"]),
      logo_url: pickStr(data, ["logo_url", "logo"]),
      cover_url: pickStr(data, ["cover_url", "banner_url", "cover_image_url"]),
      phone: pickStr(data, ["phone", "phone_number"]),
      email: pickStr(data, ["contact_email", "email"]),
      address: pickStr(data, ["address", "address_line"]),
      city: pickStr(data, ["city"]),
      country: pickStr(data, ["country"]) || "DZ",
      website: pickStr(data, ["website", "website_url"]),
    });
  }, [data, loadedFor]);

  function set(k: string, v: string) {
    setValues((prev) => ({ ...prev, [k]: v }));
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setSaving(true);
    setSaveError(null);
    setSaved(false);
    const payload: AnyRecord = {
      name: { en: values.name_en ?? "", fr: values.name_fr ?? "", ar: values.name_ar ?? "" },
      name_en: values.name_en,
      name_fr: values.name_fr,
      name_ar: values.name_ar,
      store_name: values.name_en,
      description: {
        en: values.description_en ?? "",
        fr: values.description_fr ?? "",
        ar: values.description_ar ?? "",
      },
      description_en: values.description_en,
      description_fr: values.description_fr,
      description_ar: values.description_ar,
      slug: values.slug || undefined,
      logo_url: values.logo_url || undefined,
      cover_url: values.cover_url || undefined,
      banner_url: values.cover_url || undefined,
      phone: values.phone || undefined,
      phone_number: values.phone || undefined,
      contact_email: values.email || undefined,
      email: values.email || undefined,
      address: values.address || undefined,
      city: values.city || undefined,
      country: values.country || undefined,
      website: values.website || undefined,
    };
    try {
      await firstSuccess([
        () => api.put("/seller/store", payload),
        () => api.patch("/seller/store", payload),
      ]);
      setSaved(true);
      reload();
    } catch (err) {
      setSaveError(err instanceof ApiError ? err : new ApiError("Save failed"));
    } finally {
      setSaving(false);
    }
  }

  const field = (id: string, label: string, opts: { textarea?: boolean; type?: string; placeholder?: string; hint?: string } = {}) => (
    <div>
      <label htmlFor={id} className={labelCls}>
        {label}
      </label>
      {opts.textarea ? (
        <textarea id={id} rows={3} dir={id.endsWith("_ar") ? "auto" : undefined} value={values[id] ?? ""} onChange={(e) => set(id, e.target.value)} className={`${inputCls} autogrow`} placeholder={opts.placeholder} />
      ) : (
        <input id={id} type={opts.type ?? "text"} dir={id.endsWith("_ar") ? "auto" : undefined} value={values[id] ?? ""} onChange={(e) => set(id, e.target.value)} className={inputCls} placeholder={opts.placeholder} />
      )}
      {opts.hint ? <p className="mt-1 text-xs text-ink-soft">{opts.hint}</p> : null}
    </div>
  );

  return (
    <div>
      <PageHeader
        title="Store settings"
        description="Your public store identity: localized name and description, logo and cover images, and contact details."
      />

      {loading ? (
        <div className="space-y-3" aria-busy="true">
          <div className="skeleton h-48 w-full" />
          <div className="skeleton h-48 w-full" />
        </div>
      ) : error ? (
        <ErrorBanner error={error} onRetry={reload} title="Store profile unavailable" />
      ) : (
        <form onSubmit={onSubmit} className="space-y-5">
          {saveError ? <ErrorBanner error={saveError} title="Could not save store settings" /> : null}
          {saved ? (
            <p role="status" className="rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
              Store settings saved.
            </p>
          ) : null}

          <Card className="p-5">
            <h2 className="mb-4 text-sm font-bold tracking-wide text-ink uppercase">Store identity</h2>
            <div className="grid gap-4 md:grid-cols-3">
              {field("name_en", "Store name (EN)")}
              {field("name_fr", "Store name (FR)")}
              {field("name_ar", "Store name (AR)")}
            </div>
            <div className="mt-4 grid gap-4 md:grid-cols-3">
              {field("description_en", "Description (EN)", { textarea: true })}
              {field("description_fr", "Description (FR)", { textarea: true })}
              {field("description_ar", "Description (AR)", { textarea: true })}
            </div>
            <div className="mt-4 max-w-md">
              {field("slug", "Store slug", { placeholder: "my-store", hint: "Used in your public store URL. Leave empty to keep the current slug." })}
            </div>
          </Card>

          <Card className="p-5">
            <h2 className="mb-1 text-sm font-bold tracking-wide text-ink uppercase">Branding</h2>
            <p className="mb-4 text-sm text-ink-soft">Upload a logo and cover image from your device, or paste their web addresses. Previews appear below.</p>
            <div className="grid gap-4 md:grid-cols-2">
              <div>
                {field("logo_url", "Logo image link", { type: "url", placeholder: "https://…/logo.png" })}
                <div className="mt-2">
                  <ImageUploadButton kind="store" label="Upload logo" onUploaded={(res) => set("logo_url", res.url)} />
                </div>
              </div>
              <div>
                {field("cover_url", "Cover image link", { type: "url", placeholder: "https://…/cover.jpg" })}
                <div className="mt-2">
                  <ImageUploadButton kind="store" label="Upload cover" onUploaded={(res) => set("cover_url", res.url)} />
                </div>
              </div>
            </div>
            {values.logo_url || values.cover_url ? (
              <div className="mt-4 flex flex-wrap items-end gap-3">
                {values.logo_url ? (
                  <span>
                    <MediaImg src={values.logo_url} alt="Store logo preview" fallbackLabel={values.name_en || "Logo"} className="h-16 w-16 rounded-lg border border-line bg-white object-contain text-sm" />
                    <span className="mt-1 block text-xs text-ink-soft">Logo</span>
                  </span>
                ) : null}
                {values.cover_url ? (
                  <span>
                    <MediaImg src={values.cover_url} alt="Store cover preview" fallbackLabel={values.name_en || "Cover"} className="h-16 w-44 rounded-lg border border-line object-cover text-sm" />
                    <span className="mt-1 block text-xs text-ink-soft">Cover</span>
                  </span>
                ) : null}
              </div>
            ) : null}
          </Card>

          <Card className="p-5">
            <h2 className="mb-4 text-sm font-bold tracking-wide text-ink uppercase">Contact &amp; location</h2>
            <div className="grid gap-4 md:grid-cols-2">
              {field("email", "Contact email", { type: "email" })}
              {field("phone", "Phone")}
              {field("address", "Address")}
              <div className="grid grid-cols-2 gap-3">
                {field("city", "City")}
                {field("country", "Country")}
              </div>
              {field("website", "Website", { type: "url", placeholder: "https://…" })}
            </div>
          </Card>

          <div className="sticky bottom-3 z-10 flex flex-wrap items-center gap-2 rounded-xl border border-line bg-white/95 p-3 shadow-[0_2px_10px_rgba(38,34,29,0.08)] backdrop-blur">
            <button type="submit" disabled={saving} className={btnPrimary}>
              {saving ? <Spinner label="Saving…" /> : "Save store settings"}
            </button>
            <button type="button" disabled={saving} className={btnGhost} onClick={() => reload()}>
              Discard changes
            </button>
          </div>
        </form>
      )}
    </div>
  );
}
