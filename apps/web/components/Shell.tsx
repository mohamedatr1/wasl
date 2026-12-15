"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import type { ReactNode } from "react";
import { useAuth } from "@/lib/auth";
import { API_BASE_URL } from "@/lib/api";
import { cn } from "./cn";

interface NavItem {
  href: string;
  label: string;
  icon: string;
}

const sellerNav: NavItem[] = [
  { href: "/seller", label: "Overview", icon: "▦" },
  { href: "/seller/products", label: "Products", icon: "▤" },
  { href: "/seller/products/new", label: "New product", icon: "＋" },
  { href: "/seller/orders", label: "Orders", icon: "▥" },
  { href: "/seller/analytics", label: "Analytics", icon: "↗" },
  { href: "/seller/promotions", label: "Promotions", icon: "%" },
  { href: "/seller/reviews", label: "Reviews", icon: "☆" },
  { href: "/seller/payouts", label: "Payouts", icon: "◈" },
  { href: "/seller/store", label: "Store settings", icon: "⚙" },
];

const adminNav: NavItem[] = [
  { href: "/admin", label: "Overview", icon: "▦" },
  { href: "/admin/analytics", label: "Analytics", icon: "↗" },
  { href: "/admin/users", label: "Users", icon: "◉" },
  { href: "/admin/sellers", label: "Sellers", icon: "▤" },
  { href: "/admin/products", label: "Product moderation", icon: "▥" },
  { href: "/admin/categories", label: "Categories", icon: "▧" },
  { href: "/admin/brands", label: "Brands", icon: "⬢" },
  { href: "/admin/banners", label: "Banners", icon: "▭" },
  { href: "/admin/collections", label: "Collections", icon: "▦" },
  { href: "/admin/promotions", label: "Promotions & campaigns", icon: "%" },
  { href: "/admin/orders", label: "Orders & shipments", icon: "▤" },
  { href: "/admin/reviews", label: "Review moderation", icon: "☆" },
  { href: "/admin/delivery", label: "Delivery zones & fees", icon: "◎" },
  { href: "/admin/settings", label: "Platform settings", icon: "⚙" },
  { href: "/admin/audit", label: "Audit log", icon: "☰" },
];

function isActive(pathname: string, href: string) {
  if (href === "/seller" || href === "/admin") return pathname === href;
  // "New product" lives under /seller/products/new — don't double-highlight Products.
  if (href === "/seller/products" && pathname === "/seller/products/new") return false;
  return pathname === href || pathname.startsWith(`${href}/`);
}

export function Shell({
  variant,
  children,
}: {
  variant: "seller" | "admin";
  children: ReactNode;
}) {
  const pathname = usePathname() ?? "";
  const router = useRouter();
  const { user, logout } = useAuth();
  const nav = variant === "seller" ? sellerNav : adminNav;
  const title = variant === "seller" ? "Seller Dashboard" : "Administration";

  const handleLogout = () => {
    logout();
    router.replace("/login");
  };

  return (
    <div className="min-h-screen lg:grid lg:grid-cols-[260px_1fr]">
      {/* Sidebar (desktop) */}
      <aside className="sticky top-0 hidden h-screen flex-col border-r border-line bg-white lg:flex">
        <div className="border-b border-line px-5 py-4">
          <p className="font-display text-[26px] leading-none font-bold tracking-tight text-forest">
            VORIO<span className="text-terra">.</span>
          </p>
          <p className="mt-1 text-xs font-semibold tracking-wide text-ink-soft uppercase">{title}</p>
        </div>
        <nav aria-label={title} className="thin-scroll flex-1 overflow-y-auto px-3 py-3">
          <ul className="space-y-0.5">
            {nav.map((item) => {
              const active = isActive(pathname, item.href);
              return (
                <li key={item.href}>
                  <Link
                    href={item.href}
                    aria-current={active ? "page" : undefined}
                    className={cn(
                      "flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm font-medium transition",
                      active
                        ? "bg-forest text-white shadow-sm"
                        : "text-ink hover:bg-sand hover:text-forest",
                    )}
                  >
                    <span aria-hidden className="w-4 text-center text-[13px]">
                      {item.icon}
                    </span>
                    {item.label}
                  </Link>
                </li>
              );
            })}
          </ul>
        </nav>
        <div className="border-t border-line px-4 py-3">
          {user ? (
            <div className="mb-2 min-w-0">
              <p className="truncate text-sm font-semibold text-ink">{user.name || user.email}</p>
              <p className="truncate text-xs text-ink-soft">
                {user.email} · <span className="capitalize">{user.role.replace(/_/g, " ")}</span>
              </p>
            </div>
          ) : null}
          <button
            type="button"
            onClick={handleLogout}
            className="w-full rounded-lg border border-line px-3 py-2 text-sm font-medium text-ink transition hover:border-terra hover:text-terra-dark"
          >
            Sign out
          </button>
          <p className="mt-2 truncate text-[10px] text-ink-soft/70" title={API_BASE_URL}>
            API: {API_BASE_URL}
          </p>
        </div>
      </aside>

      {/* Mobile chrome */}
      <div className="lg:hidden">
        <header className="sticky top-0 z-20 border-b border-line bg-white">
          <div className="flex items-center justify-between px-4 py-3">
            <div>
              <p className="font-display text-xl leading-none font-bold text-forest">
                VORIO<span className="text-terra">.</span>
              </p>
              <p className="mt-0.5 text-[10px] font-semibold tracking-wide text-ink-soft uppercase">{title}</p>
            </div>
            <button
              type="button"
              onClick={handleLogout}
              className="rounded-lg border border-line px-3 py-1.5 text-xs font-semibold text-ink"
            >
              Sign out
            </button>
          </div>
          <nav aria-label={title} className="thin-scroll overflow-x-auto px-3 pb-3">
            <ul className="flex gap-1.5 whitespace-nowrap">
              {nav.map((item) => {
                const active = isActive(pathname, item.href);
                return (
                  <li key={item.href}>
                    <Link
                      href={item.href}
                      aria-current={active ? "page" : undefined}
                      className={cn(
                        "inline-block rounded-full px-3 py-1.5 text-xs font-semibold transition",
                        active ? "bg-forest text-white" : "bg-sand text-ink hover:text-forest",
                      )}
                    >
                      {item.label}
                    </Link>
                  </li>
                );
              })}
            </ul>
          </nav>
        </header>
      </div>

      <main className="mx-auto w-full max-w-6xl px-4 py-6 sm:px-6 lg:px-8">{children}</main>
    </div>
  );
}
