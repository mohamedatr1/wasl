"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useRef, type ReactNode } from "react";
import { useAuth } from "@/lib/auth";
import { Wordmark } from "./ui";
import { cn } from "./cn";

type IconName =
  | "grid"
  | "package"
  | "plus"
  | "list"
  | "chart"
  | "tag"
  | "star"
  | "wallet"
  | "sliders"
  | "users"
  | "store"
  | "shield"
  | "layers"
  | "hexagon"
  | "image"
  | "layout"
  | "truck"
  | "scroll";

function NavIcon({ name }: { name: IconName }) {
  const p: Record<IconName, ReactNode> = {
    grid: (
      <>
        <rect x="3" y="3" width="7" height="7" rx="1" />
        <rect x="14" y="3" width="7" height="7" rx="1" />
        <rect x="14" y="14" width="7" height="7" rx="1" />
        <rect x="3" y="14" width="7" height="7" rx="1" />
      </>
    ),
    package: (
      <>
        <path d="M21 8 12 3 3 8v8l9 5 9-5V8z" />
        <path d="m3 8 9 5 9-5" />
        <path d="M12 13v8" />
      </>
    ),
    plus: (
      <>
        <path d="M12 5v14" />
        <path d="M5 12h14" />
      </>
    ),
    list: (
      <>
        <path d="M8 6h13" />
        <path d="M8 12h13" />
        <path d="M8 18h13" />
        <path d="M3.5 6h.01" />
        <path d="M3.5 12h.01" />
        <path d="M3.5 18h.01" />
      </>
    ),
    chart: (
      <>
        <path d="M3 3v18h18" />
        <path d="m7 14 4-4 4 2 5-5" />
      </>
    ),
    tag: (
      <>
        <path d="M20.59 13.41 11 3H4v7l9.59 9.59a2 2 0 0 0 2.82 0l4.18-4.18a2 2 0 0 0 0-2.83z" />
        <circle cx="7.5" cy="7.5" r="1" />
      </>
    ),
    star: (
      <path d="m12 2 3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z" />
    ),
    wallet: (
      <>
        <rect x="2" y="6" width="20" height="12" rx="2" />
        <circle cx="12" cy="12" r="3" />
      </>
    ),
    sliders: (
      <>
        <path d="M4 21v-7" />
        <path d="M4 10V3" />
        <path d="M12 21v-9" />
        <path d="M12 8V3" />
        <path d="M20 21v-5" />
        <path d="M20 12V3" />
        <path d="M1 14h6" />
        <path d="M9 8h6" />
        <path d="M17 16h6" />
      </>
    ),
    users: (
      <>
        <path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2" />
        <circle cx="9" cy="7" r="4" />
        <path d="M23 21v-2a4 4 0 0 0-3-3.87" />
        <path d="M16 3.13a4 4 0 0 1 0 7.75" />
      </>
    ),
    store: (
      <>
        <path d="M3 9l1.7-5h14.6L21 9" />
        <path d="M3 9v11h18V9" />
        <path d="M3 9a3 3 0 0 0 6 0 3 3 0 0 0 6 0 3 3 0 0 0 6 0" />
        <path d="M9 20v-6h6v6" />
      </>
    ),
    shield: (
      <>
        <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z" />
        <path d="m9 12 2 2 4-4" />
      </>
    ),
    layers: (
      <>
        <path d="m12 2 10 5-10 5L2 7l10-5z" />
        <path d="m2 17 10 5 10-5" />
        <path d="m2 12 10 5 10-5" />
      </>
    ),
    hexagon: (
      <path d="M21 16v-8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z" />
    ),
    image: (
      <>
        <rect x="3" y="3" width="18" height="18" rx="2" />
        <circle cx="9" cy="9" r="2" />
        <path d="m21 15-3.1-3.1a2 2 0 0 0-2.8 0L6 21" />
      </>
    ),
    layout: (
      <>
        <rect x="3" y="3" width="18" height="18" rx="2" />
        <path d="M3 9h18" />
        <path d="M9 21V9" />
      </>
    ),
    truck: (
      <>
        <rect x="1" y="3" width="15" height="13" rx="1" />
        <path d="M16 8h4l3 3v5h-7V8z" />
        <circle cx="5.5" cy="18.5" r="2.5" />
        <circle cx="18.5" cy="18.5" r="2.5" />
      </>
    ),
    scroll: (
      <>
        <path d="M8 21h12a2 2 0 0 0 2-2v-2H10v2a2 2 0 1 1-4 0V5a2 2 0 1 0-4 0v3h4" />
        <path d="M19 17V5a2 2 0 0 0-2-2H4" />
      </>
    ),
  };
  return (
    <svg
      width="16"
      height="16"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      className="shrink-0"
    >
      {p[name]}
    </svg>
  );
}

interface NavItem {
  href: string;
  label: string;
  icon: IconName;
}

const sellerNav: NavItem[] = [
  { href: "/seller", label: "Overview", icon: "grid" },
  { href: "/seller/products", label: "Products", icon: "package" },
  { href: "/seller/products/new", label: "New product", icon: "plus" },
  { href: "/seller/orders", label: "Orders", icon: "list" },
  { href: "/seller/analytics", label: "Analytics", icon: "chart" },
  { href: "/seller/promotions", label: "Promotions", icon: "tag" },
  { href: "/seller/reviews", label: "Reviews", icon: "star" },
  { href: "/seller/payouts", label: "Payouts", icon: "wallet" },
  { href: "/seller/store", label: "Store settings", icon: "sliders" },
];

const adminNav: NavItem[] = [
  { href: "/admin", label: "Overview", icon: "grid" },
  { href: "/admin/analytics", label: "Analytics", icon: "chart" },
  { href: "/admin/users", label: "Users", icon: "users" },
  { href: "/admin/sellers", label: "Sellers", icon: "store" },
  { href: "/admin/products", label: "Product moderation", icon: "shield" },
  { href: "/admin/categories", label: "Categories", icon: "layers" },
  { href: "/admin/brands", label: "Brands", icon: "hexagon" },
  { href: "/admin/banners", label: "Banners", icon: "image" },
  { href: "/admin/collections", label: "Collections", icon: "layout" },
  { href: "/admin/promotions", label: "Promotions & campaigns", icon: "tag" },
  { href: "/admin/orders", label: "Orders & shipments", icon: "truck" },
  { href: "/admin/reviews", label: "Review moderation", icon: "star" },
  { href: "/admin/delivery", label: "Delivery zones & fees", icon: "truck" },
  { href: "/admin/settings", label: "Platform settings", icon: "sliders" },
  { href: "/admin/audit", label: "Audit log", icon: "scroll" },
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
  const mobileNavRef = useRef<HTMLElement>(null);

  // Keep the active mobile chip in view when navigating.
  useEffect(() => {
    const el = mobileNavRef.current?.querySelector<HTMLElement>('a[aria-current="page"]');
    el?.scrollIntoView({ block: "nearest", inline: "center" });
  }, [pathname]);

  const handleLogout = async () => {
    await logout();
    router.replace("/login");
  };

  return (
    <div className="min-h-screen lg:grid lg:grid-cols-[260px_1fr]">
      {/* Sidebar (desktop) */}
      <aside className="sticky top-0 hidden h-screen flex-col border-r border-line bg-white lg:flex">
        <div className="border-b border-line px-5 py-4">
          <Wordmark />
          <p className="mt-1.5 text-xs font-semibold tracking-wide text-ink-soft uppercase">{title}</p>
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
                    <NavIcon name={item.icon} />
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
        </div>
      </aside>

      {/* Mobile chrome */}
      <div className="lg:hidden">
        <header className="sticky top-0 z-20 border-b border-line bg-white">
          <div className="flex items-center justify-between px-4 py-3">
            <div>
              <Wordmark size="sm" />
              <p className="mt-1 text-[10px] font-semibold tracking-wide text-ink-soft uppercase">{title}</p>
            </div>
            <button
              type="button"
              onClick={handleLogout}
              className="rounded-lg border border-line px-3 py-1.5 text-xs font-semibold text-ink"
            >
              Sign out
            </button>
          </div>
          <nav ref={mobileNavRef} aria-label={title} className="thin-scroll chip-fade overflow-x-auto px-3 pb-3">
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
