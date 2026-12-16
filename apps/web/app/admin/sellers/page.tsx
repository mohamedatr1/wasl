"use client";

import { Suspense, useEffect, useState } from "react";
import { useSearchParams } from "next/navigation";
import { api, qs, toPage, ApiError } from "@/lib/api";
import { formatMoneyMinor, idOf, localized, pickNum, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import Link from "next/link";
import {
  Card,
  ConfirmDialog,
  Drawer,
  EmptyState,
  ErrorBanner,
  MediaImg,
  PageHeader,
  Pagination,
  Spinner,
  StatusBadge,
  TableSkeleton,
  btnPrimary,
  btnSmall,
  inputCls,
  labelCls,
  tableCls,
  tableScrollCls,
} from "@/components/ui";

function storeName(s: AnyRecord): string {
  return pickStr(s, ["store_name"]) || localized(s, "name") || localized(s, "title") || "—";
}

function sellerStatus(s: AnyRecord): string {
  return pickStr(s, ["status", "approval_status", "state"]) || "pending";
}

function AdminSellersInner() {
  const searchParams = useSearchParams();
  const [page, setPage] = useState(1);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [pending, setPending] = useState<{ seller: AnyRecord; action: "approve" | "suspend" } | null>(null);
  const [selected, setSelected] = useState<AnyRecord | null>(null);
  const [editForm, setEditForm] = useState({ store_name: "", wilaya: "", logo_url: "", cover_url: "", description_en: "" });
  const [editBusy, setEditBusy] = useState(false);
  const [editMsg, setEditMsg] = useState<string | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(async () => {
    try {
      return toPage<AnyRecord>(await api.get<unknown>(`/admin/sellers${qs({ page, limit })}`), page, limit);
    } catch (e) {
      // Some deployments expose sellers only through the users list.
      if (e instanceof ApiError && (e.status === 404 || e.status === 405)) {
        return toPage<AnyRecord>(
          await api.get<unknown>(`/admin/users${qs({ page, limit, role: "seller" })}`),
          page,
          limit,
        );
      }
      throw e;
    }
  }, [page]);

  // Deep link from product detail: /admin/sellers?open={sellerId}
  const openId = searchParams.get("open");
  useEffect(() => {
    if (!openId || !data) return;
    const found = data.items.find((s) => idOf(s) === openId);
    if (found) setSelected(found);
  }, [openId, data]);

  const selectedId = selected ? idOf(selected) : "";

  useEffect(() => {
    if (!selected) return;
    setEditMsg(null);
    setEditForm({
      store_name: storeName(selected),
      wilaya: pickStr(selected, ["wilaya"]) || "",
      logo_url: pickStr(selected, ["logo_url"]) || "",
      cover_url: pickStr(selected, ["cover_url"]) || "",
      description_en: localized(selected, "description") || "",
    });
  }, [selected]);
  const sellerProducts = useAsync(async () => {
    if (!selectedId) return [] as AnyRecord[];
    const matches: AnyRecord[] = [];
    for (let page = 1; page <= 5; page++) {
      const payload = await api.get<unknown>(`/admin/products?page=${page}&limit=100`).catch(() => null);
      if (!payload) break;
      const items = toPage<AnyRecord>(payload, page, 100).items;
      for (const p of items) {
        const s = (p.seller ?? {}) as AnyRecord;
        if (String(s.id ?? "") === selectedId || String(p.seller_id ?? "") === selectedId) matches.push(p);
      }
      if (matches.length > 0 || items.length < 100) break;
    }
    return matches.slice(0, 6);
  }, [selectedId]);

  async function confirmAction() {
    if (!pending) return;
    const { seller, action } = pending;
    const id = idOf(seller);
    setBusyId(id);
    setActionError(null);
    try {
      if (action === "approve") {
        await api.post(`/admin/sellers/${id}/approve`, {});
      } else {
        await api.post(`/admin/sellers/${id}/suspend`, {});
      }
      setPending(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Seller action failed"));
      setPending(null);
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div>
      <PageHeader
        title="Sellers"
        description="Approve new sellers before they can trade, and suspend sellers that breach platform rules."
      />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={4} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Sellers unavailable" />
        ) : (data?.items ?? []).length === 0 ? (
          <EmptyState title="No sellers found" description="Seller accounts will appear here once users register as sellers." />
        ) : (
          <div className={tableScrollCls}>
            <table className={`${tableCls} md:min-w-[640px]`}>
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">Store</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="hidden pb-2 pr-3 font-semibold md:table-cell">Wilaya</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {(data?.items ?? []).map((s, i) => {
                  const id = idOf(s) || String(i);
                  const status = sellerStatus(s);
                  const suspended = /suspend|inactive|banned/.test(status);
                  const approved = status === "approved";
                  const name = storeName(s);
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <button
                          type="button"
                          onClick={() => setSelected(s)}
                          className="flex items-center gap-3 text-left hover:text-forest"
                          aria-label={`View details for ${name}`}
                        >
                          <MediaImg
                            src={pickStr(s, ["logo_url"]) || undefined}
                            alt={name}
                            fallbackLabel={name}
                            className="h-9 w-9 shrink-0 rounded-full border border-line object-cover text-xs"
                          />
                          <span className="min-w-0">
                            <span className="block font-medium text-ink">{name}</span>
                            <span className="block text-xs text-ink-soft">{pickStr(s, ["slug"]) || pickStr(s, ["email"]) || ""}</span>
                          </span>
                        </button>
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                      <td className="hidden py-2.5 pr-3 text-ink-soft md:table-cell">{pickStr(s, ["wilaya"]) || "—"}</td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex justify-end gap-1.5">
                          {!approved ? (
                            <button
                              type="button"
                              className={btnSmall}
                              disabled={busyId === id}
                              onClick={() => setPending({ seller: s, action: "approve" })}
                            >
                              {busyId === id ? <Spinner label="" /> : suspended ? "Reactivate" : "Approve"}
                            </button>
                          ) : (
                            <button
                              type="button"
                              className="inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50"
                              disabled={busyId === id}
                              onClick={() => setPending({ seller: s, action: "suspend" })}
                            >
                              {busyId === id ? <Spinner label="" /> : "Suspend"}
                            </button>
                          )}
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

      {data && !error ? <Pagination page={data.page} total={data.total} limit={data.limit} onPage={setPage} /> : null}

      <ConfirmDialog
        open={pending !== null}
        title={pending?.action === "approve" ? "Approve this seller?" : "Suspend this seller?"}
        description={
          pending ? (
            <>
              {pending.action === "approve" ? "Approve" : "Suspend"}{" "}
              <span className="font-semibold text-ink">“{storeName(pending.seller)}”</span>
              {pending.action === "approve"
                ? ". They will be able to publish products and trade on WASL."
                : ". They will no longer be able to publish products or trade until reactivated."}
            </>
          ) : null
        }
        confirmLabel={pending?.action === "approve" ? "Approve seller" : "Suspend seller"}
        danger={pending?.action === "suspend"}
        busy={busyId !== null}
        onConfirm={() => void confirmAction()}
        onCancel={() => setPending(null)}
      />

      <Drawer
        open={selected !== null}
        title={selected ? storeName(selected) : "Seller"}
        subtitle={selected ? pickStr(selected, ["slug"]) || undefined : undefined}
        onClose={() => setSelected(null)}
      >
        {selected ? (
          <div className="space-y-5">
            <section>
              <div className="flex items-center gap-3">
                <MediaImg
                  src={pickStr(selected, ["logo_url"]) || undefined}
                  alt={storeName(selected)}
                  fallbackLabel={storeName(selected)}
                  className="h-14 w-14 shrink-0 rounded-full border border-line object-cover text-base"
                />
                <div className="min-w-0">
                  <p className="truncate font-semibold text-ink">{storeName(selected)}</p>
                  <p className="truncate text-xs text-ink-soft">{pickStr(selected, ["slug"])}</p>
                </div>
                <span className="ml-auto"><StatusBadge status={sellerStatus(selected)} /></span>
              </div>
              <dl className="mt-4 space-y-1.5 text-sm">
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Wilaya</dt>
                  <dd className="font-medium text-ink">{pickStr(selected, ["wilaya"]) || "—"}</dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt className="text-ink-soft">Status</dt>
                  <dd className="capitalize text-ink">{sellerStatus(selected).replace(/_/g, " ")}</dd>
                </div>
              </dl>
            </section>

            <section className="border-t border-line pt-4">
              <h3 className="text-sm font-bold text-ink">Manage seller</h3>
              <div className="mt-3 flex flex-wrap gap-1.5">
                {sellerStatus(selected) !== "approved" ? (
                  <button type="button" className={btnSmall} disabled={busyId === selectedId} onClick={() => setPending({ seller: selected, action: "approve" })}>
                    {busyId === selectedId ? <Spinner label="" /> : sellerStatus(selected) === "suspended" ? "Reactivate" : "Approve"}
                  </button>
                ) : (
                  <button
                    type="button"
                    className="inline-flex items-center justify-center gap-1.5 rounded-md border border-danger/40 bg-white px-2.5 py-1.5 text-xs font-semibold text-danger transition hover:bg-danger-soft disabled:cursor-not-allowed disabled:opacity-50"
                    disabled={busyId === selectedId}
                    onClick={() => setPending({ seller: selected, action: "suspend" })}
                  >
                    {busyId === selectedId ? <Spinner label="" /> : "Suspend"}
                  </button>
                )}
              </div>
            </section>

            <section className="border-t border-line pt-4">
              <h3 className="text-sm font-bold text-ink">Edit store profile</h3>
              <p className="mt-0.5 text-xs text-ink-soft">Name, location, logo, cover and description shown to customers.</p>
              <div className="mt-3 space-y-3">
                <div>
                  <label htmlFor="seller-edit-name" className={labelCls}>Store name</label>
                  <input id="seller-edit-name" value={editForm.store_name} onChange={(e) => setEditForm((f) => ({ ...f, store_name: e.target.value }))} className={inputCls} />
                </div>
                <div>
                  <label htmlFor="seller-edit-wilaya" className={labelCls}>Wilaya</label>
                  <input id="seller-edit-wilaya" value={editForm.wilaya} onChange={(e) => setEditForm((f) => ({ ...f, wilaya: e.target.value }))} className={inputCls} />
                </div>
                <div>
                  <label htmlFor="seller-edit-logo" className={labelCls}>Logo URL</label>
                  <input id="seller-edit-logo" value={editForm.logo_url} onChange={(e) => setEditForm((f) => ({ ...f, logo_url: e.target.value }))} className={inputCls} placeholder="https://…/logo.png" />
                </div>
                <div>
                  <label htmlFor="seller-edit-cover" className={labelCls}>Cover URL</label>
                  <input id="seller-edit-cover" value={editForm.cover_url} onChange={(e) => setEditForm((f) => ({ ...f, cover_url: e.target.value }))} className={inputCls} placeholder="https://…/cover.jpg" />
                </div>
                <div>
                  <label htmlFor="seller-edit-desc" className={labelCls}>Description (English)</label>
                  <textarea id="seller-edit-desc" rows={3} value={editForm.description_en} onChange={(e) => setEditForm((f) => ({ ...f, description_en: e.target.value }))} className={`${inputCls} autogrow`} />
                </div>
                <div className="flex items-center gap-3">
                  <button type="button" className={btnPrimary} disabled={editBusy || !selectedId} onClick={async () => {
                    setEditBusy(true);
                    setEditMsg(null);
                    try {
                      const prevDesc = (selected?.description && typeof selected.description === "object") ? (selected.description as AnyRecord) : {};
                      await api.patch(`/admin/sellers/${selectedId}`, {
                        store_name: editForm.store_name,
                        wilaya: editForm.wilaya,
                        logo_url: editForm.logo_url || null,
                        cover_url: editForm.cover_url || null,
                        description: { ...prevDesc, en: editForm.description_en },
                      });
                      setEditMsg("Saved.");
                      reload();
                    } catch (e) {
                      setEditMsg(e instanceof ApiError ? e.message : "Save failed");
                    } finally {
                      setEditBusy(false);
                    }
                  }}>
                    {editBusy ? "Saving…" : "Save store profile"}
                  </button>
                  {editMsg ? <span className="text-sm text-ink-soft" role="status">{editMsg}</span> : null}
                </div>
              </div>
            </section>

            <section className="border-t border-line pt-4">
              <h3 className="text-sm font-bold text-ink">Latest products</h3>
              <p className="mt-0.5 text-xs text-ink-soft">From the latest catalog page.</p>
              {sellerProducts.loading ? (
                <div className="mt-3 space-y-2" aria-busy="true">
                  <div className="skeleton h-10 w-full" />
                  <div className="skeleton h-10 w-full" />
                </div>
              ) : (sellerProducts.data ?? []).length === 0 ? (
                <p className="mt-3 text-sm text-ink-soft">No products found for this store on the latest catalog page.</p>
              ) : (
                <ul className="mt-3 space-y-2">
                  {(sellerProducts.data ?? []).map((p, i) => {
                    const pid = idOf(p) || String(i);
                    const media = Array.isArray(p.media) ? (p.media as AnyRecord[]) : [];
                    const thumb = media.length ? pickStr(media[0], ["url", "image_url", "src"]) : pickStr(p, ["image_url", "thumbnail_url"]);
                    const t = localized(p, "title") || localized(p, "name") || "Untitled product";
                    const price =
                      (Array.isArray(p.variants) ? (p.variants as AnyRecord[]) : [])
                        .map((v) => pickNum(v, ["price_minor"]))
                        .filter((n): n is number => n !== undefined)[0] ?? pickNum(p, ["price_minor"]);
                    return (
                      <li key={pid}>
                        <Link href={`/admin/products/${pid}`} onClick={() => setSelected(null)} className="flex items-center gap-3 hover:text-forest">
                          <MediaImg src={thumb || undefined} alt={t} fallbackLabel={t} className="h-10 w-10 shrink-0 rounded-lg border border-line object-cover text-xs" />
                          <span className="min-w-0 flex-1">
                            <span className="block truncate text-sm font-medium text-ink">{t}</span>
                            <span className="block text-xs text-ink-soft">{pickStr(p, ["sku"]) || "—"}</span>
                          </span>
                          <span className="text-sm font-medium text-ink tabular-nums">{formatMoneyMinor(price)}</span>
                        </Link>
                      </li>
                    );
                  })}
                </ul>
              )}
            </section>
          </div>
        ) : null}
      </Drawer>
    </div>
  );
}

export default function AdminSellersPage() {
  return (
    <Suspense
      fallback={
        <div className="space-y-3" aria-busy="true">
          <div className="skeleton h-10 w-64" />
          <div className="skeleton h-64 w-full" />
        </div>
      }
    >
      <AdminSellersInner />
    </Suspense>
  );
}
