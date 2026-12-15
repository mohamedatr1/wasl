"use client";

import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { Package, Search, Store, User as UserIcon } from "lucide-react";
import { api, toPage } from "@/lib/api";
import { idOf, localized, pickStr, type AnyRecord } from "@/lib/format";

interface ResultItem {
  key: string;
  group: string;
  title: string;
  sub: string;
  href: string;
}

async function searchSeller(q: string): Promise<ResultItem[]> {
  const payload = await api.get<unknown>("/seller/products?page=1&limit=100");
  const items = toPage<AnyRecord>(payload, 1, 100).items;
  const needle = q.toLowerCase();
  return items
    .filter((p) => {
      const hay = `${localized(p, "title") || localized(p, "name")} ${pickStr(p, ["sku"])}`.toLowerCase();
      return hay.includes(needle);
    })
    .slice(0, 8)
    .map((p) => ({
      key: `p-${idOf(p)}`,
      group: "Products",
      title: localized(p, "title") || localized(p, "name") || "Untitled product",
      sub: pickStr(p, ["sku"]) || "Product",
      href: `/seller/products/${idOf(p)}/edit`,
    }));
}

async function searchAdmin(q: string): Promise<ResultItem[]> {
  const needle = q.toLowerCase();
  const [productsPayload, usersPayload] = await Promise.all([
    api.get<unknown>("/admin/products?page=1&limit=100").catch(() => null),
    api.get<unknown>("/admin/users?page=1&limit=100").catch(() => null),
  ]);
  const out: ResultItem[] = [];
  if (productsPayload) {
    const items = toPage<AnyRecord>(productsPayload, 1, 100).items;
    for (const p of items) {
      const title = localized(p, "title") || localized(p, "name") || "";
      const seller = (p.seller ?? {}) as AnyRecord;
      const hay = `${title} ${pickStr(p, ["sku"])} ${pickStr(seller, ["store_name"])}`.toLowerCase();
      if (!hay.includes(needle)) continue;
      out.push({
        key: `p-${idOf(p)}`,
        group: "Products",
        title: title || "Untitled product",
        sub: `${pickStr(p, ["sku"]) || "Product"}${pickStr(seller, ["store_name"]) ? ` · ${pickStr(seller, ["store_name"])}` : ""}`,
        href: `/admin/products/${idOf(p)}`,
      });
      if (out.length >= 6) break;
    }
  }
  if (usersPayload) {
    const items = toPage<AnyRecord>(usersPayload, 1, 100).items;
    let added = 0;
    for (const u of items) {
      const name = pickStr(u, ["full_name", "name"]) || "—";
      const email = pickStr(u, ["email"]);
      if (!`${name} ${email}`.toLowerCase().includes(needle)) continue;
      out.push({
        key: `u-${idOf(u)}`,
        group: "Users",
        title: name,
        sub: `${email} · ${pickStr(u, ["role"]).replace(/_/g, " ")}`,
        href: `/admin/users?open=${idOf(u)}`,
      });
      if (++added >= 5) break;
    }
  }
  return out;
}

export function GlobalSearch({ variant }: { variant: "seller" | "admin" }) {
  const router = useRouter();
  const [query, setQuery] = useState("");
  const [results, setResults] = useState<ResultItem[] | null>(null);
  const [open, setOpen] = useState(false);
  const [mobileOpen, setMobileOpen] = useState(false);
  const inputRef = useRef<HTMLInputElement>(null);
  const wrapRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const q = query.trim();
    if (q.length < 2) {
      setResults(null);
      return;
    }
    let live = true;
    const t = setTimeout(() => {
      const run = variant === "seller" ? searchSeller(q) : searchAdmin(q);
      run
        .then((r) => {
          if (live) {
            setResults(r);
            setOpen(true);
          }
        })
        .catch(() => {
          if (live) setResults([]);
        });
    }, 250);
    return () => {
      live = false;
      clearTimeout(t);
    };
  }, [query, variant]);

  useEffect(() => {
    const onDown = (e: MouseEvent) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target as Node)) setOpen(false);
    };
    document.addEventListener("mousedown", onDown);
    return () => document.removeEventListener("mousedown", onDown);
  }, []);

  function go(href: string) {
    setOpen(false);
    setMobileOpen(false);
    setQuery("");
    router.push(href);
  }

  const panel = open && query.trim().length >= 2 && results !== null && (
    <div className="absolute top-full right-0 left-0 z-40 mt-2 max-h-96 overflow-y-auto rounded-xl border border-line bg-white shadow-xl sm:left-auto sm:w-96">
      {results.length === 0 ? (
        <p className="px-4 py-3 text-sm text-ink-soft">No results for “{query.trim()}”.</p>
      ) : (
        <ul className="py-1.5">
          {[...new Set(results.map((r) => r.group))].map((group) => (
            <li key={group}>
              <p className="px-4 pt-2 pb-1 text-[11px] font-bold tracking-wide text-ink-soft uppercase">{group}</p>
              <ul>
                {results
                  .filter((r) => r.group === group)
                  .map((r) => (
                    <li key={r.key}>
                      <button
                        type="button"
                        className="flex w-full items-center gap-3 px-4 py-2 text-left transition hover:bg-cream"
                        onClick={() => go(r.href)}
                      >
                        <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-sand text-forest" aria-hidden>
                          {group === "Users" ? <UserIcon size={15} /> : group === "Sellers" ? <Store size={15} /> : <Package size={15} />}
                        </span>
                        <span className="min-w-0">
                          <span className="block truncate text-sm font-medium text-ink">{r.title}</span>
                          <span className="block truncate text-xs text-ink-soft">{r.sub}</span>
                        </span>
                      </button>
                    </li>
                  ))}
              </ul>
            </li>
          ))}
        </ul>
      )}
    </div>
  );

  const input = (
    <input
      ref={inputRef}
      type="search"
      value={query}
      onChange={(e) => setQuery(e.target.value)}
      onFocus={() => results !== null && setOpen(true)}
      onKeyDown={(e) => {
        if (e.key === "Enter" && results && results.length > 0) go(results[0].href);
        if (e.key === "Escape") setOpen(false);
      }}
      placeholder="Search products, users…"
      aria-label="Search"
      className="w-full rounded-lg border border-line bg-cream/60 py-2 pr-3 pl-9 text-sm text-ink placeholder:text-ink-soft focus:border-forest focus:bg-white focus:ring-2 focus:ring-forest/20 focus:outline-none"
    />
  );

  return (
    <>
      {/* Desktop / tablet inline search */}
      <div ref={wrapRef} className="relative hidden w-56 sm:block lg:w-80">
        <Search size={16} className="pointer-events-none absolute top-1/2 left-3 -translate-y-1/2 text-ink-soft" aria-hidden />
        {input}
        {panel}
      </div>

      {/* Mobile: icon toggles a full-width search row */}
      <div className="relative sm:hidden">
        <button
          type="button"
          aria-label="Search"
          onClick={() => {
            setMobileOpen((v) => !v);
            setTimeout(() => inputRef.current?.focus(), 50);
          }}
          className="rounded-lg border border-line bg-white p-2 text-ink transition hover:border-forest/40 hover:text-forest"
        >
          <Search size={16} />
        </button>
        {mobileOpen ? (
          <div className="absolute top-full right-0 left-auto z-40 mt-2 w-[calc(100vw-2rem)] max-w-xs">
            <div className="relative">
              <Search size={16} className="pointer-events-none absolute top-1/2 left-3 -translate-y-1/2 text-ink-soft" aria-hidden />
              {input}
            </div>
            {panel}
          </div>
        ) : null}
      </div>
    </>
  );
}
