"use client";

import Link from "next/link";
import { useState } from "react";
import { useParams } from "next/navigation";
import { ArrowLeft, ShieldCheck, Star as StarIcon } from "lucide-react";
import { api, firstSuccess, ApiError } from "@/lib/api";
import {
  formatMoneyMinor,
  idOf,
  productPricePair,
  isRecord,
  localized,
  localizedAll,
  pickNum,
  pickStr,
  prettifyKey,
  type AnyRecord,
} from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Badge,
  Card,
  ConfirmDialog,
  ErrorBanner,
  MediaImg,
  PageHeader,
  PriceCell,
  Spinner,
  Stars,
  StatusBadge,
  btnGhost,
  btnPrimary,
  btnSmall,
  tableCls,
  tableScrollCls,
} from "@/components/ui";
import { cn } from "@/components/cn";

type ModAction = "approve" | "reject" | "suspend";

function mediaUrls(p: AnyRecord): string[] {
  const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
  const urls = media.map((m) => pickStr(m, ["url", "image_url", "src"])).filter(Boolean);
  if (urls.length) return urls;
  const single = pickStr(p, ["image_url", "thumbnail_url"]);
  return single ? [single] : [];
}

export default function AdminProductDetailPage() {
  const params = useParams();
  const productId = String(params.id ?? "");
  const [selectedImage, setSelectedImage] = useState(0);
  const [pending, setPending] = useState<ModAction | null>(null);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);

  const { data, loading, error, reload } = useAsync(async () => {
    try {
      return (await api.get<unknown>(`/products/${productId}`)) as AnyRecord;
    } catch (firstError) {
      // Public catalog only returns published products; drafts/moderation items
      // are found by scanning the admin catalog pages.
      for (let page = 1; page <= 10; page++) {
        const payload = await api.get<unknown>(`/admin/products?page=${page}&limit=100`).catch(() => null);
        if (!payload) break;
        const items = ((payload as AnyRecord).items as AnyRecord[] | undefined) ?? [];
        const found = items.find((p) => idOf(p) === productId);
        if (found) return found;
        if (items.length < 100) break;
      }
      throw firstError;
    }
  }, [productId]);

  const product: AnyRecord = data ?? {};
  const title = localized(product, "title") || localized(product, "name") || "Product";
  const status = pickStr(product, ["status", "publish_status"]);
  const seller: AnyRecord = isRecord(product.seller) ? product.seller : {};
  const category: AnyRecord = isRecord(product.category) ? product.category : {};
  const brand: AnyRecord = isRecord(product.brand) ? product.brand : {};
  const images = mediaUrls(product);
  const variants: AnyRecord[] = Array.isArray(product.variants) ? (product.variants as AnyRecord[]) : [];
  const desc = localizedAll(product, "description");
  const prices = variants
    .map((v) => pickNum(v, ["price_minor"]))
    .filter((n): n is number => n !== undefined && n !== null);
  const priceFrom = prices.length ? Math.min(...prices) : pickNum(product, ["price_minor"]);

  async function confirmModerate() {
    if (!pending) return;
    setBusy(true);
    setActionError(null);
    setNotice(null);
    try {
      const mappedStatus = pending === "approve" ? "published" : pending === "reject" ? "draft" : "suspended";
      await firstSuccess([
        () => api.patch(`/admin/products/${productId}`, { status: mappedStatus, is_active: pending === "approve" }),
        () => api.post(`/admin/products/${productId}/${pending}`, {}),
      ]);
      setNotice(
        pending === "approve"
          ? "Product approved and published."
          : pending === "reject"
            ? "Product rejected and returned to draft."
            : "Product suspended.",
      );
      setPending(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Moderation action failed"));
      setPending(null);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <PageHeader
        title={loading ? "Loading product…" : title}
        description={
          loading
            ? undefined
            : `${pickStr(seller, ["store_name"]) || "—"} · ${pickStr(product, ["sku"]) || "No SKU"}`
        }
        actions={
          <Link href="/admin/products" className={btnGhost}>
            <ArrowLeft size={15} aria-hidden /> Back to moderation
          </Link>
        }
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}
      {notice ? (
        <p role="status" className="mb-4 rounded-lg bg-forest-soft px-3 py-2 text-sm font-medium text-forest-deep">
          {notice}
        </p>
      ) : null}

      {loading ? (
        <div className="grid gap-5 lg:grid-cols-3" aria-busy="true">
          <div className="skeleton h-80 w-full lg:col-span-2" />
          <div className="space-y-5">
            <div className="skeleton h-40 w-full" />
            <div className="skeleton h-40 w-full" />
          </div>
        </div>
      ) : error ? (
        <Card className="p-5">
          <ErrorBanner error={error} onRetry={reload} title="Product unavailable" />
          <p className="mt-3 text-sm text-ink-soft">This product couldn't be loaded. It may have been removed.</p>
        </Card>
      ) : (
        <div className="grid items-start gap-5 lg:grid-cols-3">
          <div className="space-y-5 lg:col-span-2">
            <Card className="overflow-hidden">
              <MediaImg
                src={images[selectedImage]}
                alt={title}
                fallbackLabel={title}
                className="h-64 w-full bg-sand object-cover text-lg sm:h-80"
              />
              {images.length > 1 ? (
                <div className="flex gap-2 overflow-x-auto p-3">
                  {images.map((url, i) => (
                    <button
                      key={`${url}-${i}`}
                      type="button"
                      onClick={() => setSelectedImage(i)}
                      aria-label={`View photo ${i + 1}`}
                      aria-pressed={selectedImage === i}
                      className={cn(
                        "shrink-0 overflow-hidden rounded-lg border-2 transition",
                        selectedImage === i ? "border-forest" : "border-transparent hover:border-line",
                      )}
                    >
                      <MediaImg src={url} alt="" className="h-16 w-20 object-cover" />
                    </button>
                  ))}
                </div>
              ) : null}
            </Card>

            <Card className="overflow-hidden">
              <div className="border-b border-line px-4 py-3">
                <h3 className="text-sm font-bold text-ink">Variants</h3>
              </div>
              {variants.length === 0 ? (
                <p className="px-4 py-6 text-sm text-ink-soft">No variants recorded for this product.</p>
              ) : (
                <div className={tableScrollCls}>
                  <table className={`${tableCls} md:min-w-[560px]`}>
                    <thead>
                      <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                        <th scope="col" className="px-4 py-2 font-semibold">SKU</th>
                        <th scope="col" className="px-4 py-2 font-semibold">Options</th>
                        <th scope="col" className="px-4 py-2 text-right font-semibold">Price</th>
                        <th scope="col" className="px-4 py-2 text-right font-semibold">Stock</th>
                      </tr>
                    </thead>
                    <tbody>
                      {variants.map((v, i) => {
                        const attrs = v.attributes;
                        const attrText =
                          attrs && typeof attrs === "object" && !Array.isArray(attrs)
                            ? Object.entries(attrs as AnyRecord)
                                .map(([k, val]) => `${prettifyKey(k)}: ${String(val)}`)
                                .join(" · ")
                            : pickStr(v, ["name"]) || "—";
                        return (
                          <tr key={idOf(v) || i} className="border-b border-line/60 last:border-0">
                            <td className="px-4 py-2.5 text-ink">
                              {pickStr(v, ["sku"]) || "—"}
                              {v.is_default === true ? (
                                <span className="ml-2"><Badge tone="terra">Default</Badge></span>
                              ) : null}
                            </td>
                            <td className="px-4 py-2.5 text-ink-soft">{attrText || "—"}</td>
                            <td className="px-4 py-2.5 text-right whitespace-nowrap">
                              <PriceCell price={pickNum(v, ["price_minor"])} compare={pickNum(v, ["compare_at_minor"])} />
                            </td>
                            <td className="px-4 py-2.5 text-right text-ink tabular-nums">
                              {pickNum(v, ["stock_quantity", "stock"]) ?? "—"}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )}
            </Card>

            <Card className="p-4">
              <h3 className="text-sm font-bold text-ink">Description</h3>
              {desc.en || desc.fr || desc.ar ? (
                <div className="mt-3 space-y-4 text-sm leading-relaxed text-ink">
                  {desc.en ? (
                    <div>
                      <p className="mb-1 text-xs font-semibold tracking-wide text-ink-soft uppercase">English</p>
                      <p>{desc.en}</p>
                    </div>
                  ) : null}
                  {desc.fr ? (
                    <div>
                      <p className="mb-1 text-xs font-semibold tracking-wide text-ink-soft uppercase">Français</p>
                      <p>{desc.fr}</p>
                    </div>
                  ) : null}
                  {desc.ar ? (
                    <div dir="auto">
                      <p className="mb-1 text-xs font-semibold tracking-wide text-ink-soft uppercase">العربية</p>
                      <p>{desc.ar}</p>
                    </div>
                  ) : null}
                </div>
              ) : (
                <p className="mt-2 text-sm text-ink-soft">No description provided.</p>
              )}
            </Card>
          </div>

          <div className="space-y-5">
            <Card className="p-4">
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <p className="truncate text-sm text-ink-soft">{pickStr(product, ["sku"]) || "—"}</p>
                  <p className="mt-1 text-2xl font-bold tracking-tight text-ink">
                    <PriceCell {...productPricePair(product)} />
                  </p>
                  <p className="text-xs text-ink-soft">Price from{prices.length > 1 ? ` · ${prices.length} variants` : ""}</p>
                </div>
                <StatusBadge status={status} />
              </div>
              <dl className="mt-4 space-y-1.5 border-t border-line pt-3 text-sm">
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Category</dt>
                  <dd className="text-right font-medium text-ink">
                    {localized(category, "names") || pickStr(category, ["slug"]) || "—"}
                  </dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Brand</dt>
                  <dd className="text-right font-medium text-ink">{pickStr(brand, ["name", "slug"]) || "—"}</dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Condition</dt>
                  <dd className="text-right font-medium text-ink capitalize">
                    {pickStr(product, ["condition"]).replace(/_/g, " ") || "—"}
                  </dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Rating</dt>
                  <dd className="text-right">
                    {(pickNum(product, ["rating_count"]) ?? 0) > 0 ? (
                      <Stars rating={pickNum(product, ["rating"])} />
                    ) : (
                      <span className="text-xs text-ink-soft">No ratings yet</span>
                    )}
                  </dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Units sold</dt>
                  <dd className="font-medium text-ink tabular-nums">{pickNum(product, ["sales_count"]) ?? 0}</dd>
                </div>
                {product.is_featured === true ? (
                  <div className="flex justify-between gap-3">
                    <dt className="text-ink-soft">Featured</dt>
                    <dd><Badge tone="terra">Featured</Badge></dd>
                  </div>
                ) : null}
              </dl>
            </Card>

            <Card className="p-4">
              <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
                <StarIcon size={15} className="text-forest" aria-hidden /> Seller
              </h3>
              <div className="mt-3 flex items-center gap-3">
                <MediaImg
                  src={pickStr(seller, ["logo_url"]) || undefined}
                  alt={pickStr(seller, ["store_name"])}
                  fallbackLabel={pickStr(seller, ["store_name"]) || "Seller"}
                  className="h-11 w-11 shrink-0 rounded-full border border-line object-cover text-sm"
                />
                <div className="min-w-0">
                  <p className="truncate font-semibold text-ink">{pickStr(seller, ["store_name"]) || "—"}</p>
                  <p className="truncate text-xs text-ink-soft">{pickStr(seller, ["slug"])}</p>
                </div>
                <span className="ml-auto"><StatusBadge status={pickStr(seller, ["status"])} /></span>
              </div>
              <Link
                href={pickStr(seller, ["id"]) ? `/admin/sellers?open=${pickStr(seller, ["id"])}` : "/admin/sellers"}
                className="mt-3 inline-block text-sm font-semibold text-forest hover:text-terra-dark"
              >
                View seller →
              </Link>
            </Card>

            <Card className="border-forest/25 p-4">
              <h3 className="flex items-center gap-2 text-sm font-bold text-ink">
                <ShieldCheck size={16} className="text-forest" aria-hidden /> Moderation
              </h3>
              <p className="mt-1.5 text-sm text-ink-soft">
                Currently{" "}
                <span className="font-semibold text-ink capitalize">{status.replace(/_/g, " ") || "draft"}</span>.
                {status === "published"
                  ? " Rejecting returns it to draft for the seller to revise."
                  : status === "suspended"
                    ? " Approving will publish it again."
                    : " Approving publishes it to shoppers."}
              </p>
              <div className="mt-3 flex flex-wrap gap-1.5">
                {status !== "published" ? (
                  <button type="button" className={btnPrimary} disabled={busy} onClick={() => setPending("approve")}>
                    {busy ? <Spinner label="" /> : "Approve & publish"}
                  </button>
                ) : null}
                {status !== "draft" ? (
                  <button
                    type="button"
                    className="inline-flex items-center justify-center gap-1.5 rounded-md border border-terra/50 bg-white px-2.5 py-1.5 text-xs font-semibold text-terra-dark transition hover:bg-terra-soft disabled:cursor-not-allowed disabled:opacity-50"
                    disabled={busy}
                    onClick={() => setPending("reject")}
                  >
                    Reject to draft
                  </button>
                ) : null}
                {status !== "suspended" ? (
                  <button type="button" className={btnSmall} disabled={busy} onClick={() => setPending("suspend")}>
                    Suspend
                  </button>
                ) : null}
              </div>
            </Card>
          </div>
        </div>
      )}

      <ConfirmDialog
        open={pending !== null}
        title={
          pending === "approve"
            ? "Approve this product?"
            : pending === "reject"
              ? "Reject this product?"
              : "Suspend this product?"
        }
        description={
          pending === "approve"
            ? `“${title}” will be published and visible to shoppers.`
            : pending === "reject"
              ? `“${title}” will move back to draft so the seller can revise and resubmit it.`
              : `“${title}” will be removed from sale until a moderator reactivates it.`
        }
        confirmLabel={pending === "approve" ? "Approve & publish" : pending === "reject" ? "Reject to draft" : "Suspend product"}
        danger={pending !== "approve"}
        busy={busy}
        onConfirm={() => void confirmModerate()}
        onCancel={() => setPending(null)}
      />
    </div>
  );
}
