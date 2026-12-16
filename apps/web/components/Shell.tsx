"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useState, type ReactNode } from "react";
import {
  ChevronDown,
  Hexagon,
  Image as ImageIcon,
  Layers,
  LayoutDashboard,
  LayoutGrid,
  LogOut,
  Menu,
  MessageCircle,
  Package,
  PanelLeft,
  Plus,
  RotateCcw,
  ScrollText,
  Settings,
  ShieldCheck,
  ShoppingCart,
  Star,
  Store,
  Tag,
  TrendingUp,
  Truck,
  Users,
  Wallet,
  X,
  type LucideIcon,
} from "lucide-react";
import { useAuth } from "@/lib/auth";
import { Wordmark } from "./ui";
import { GlobalSearch } from "./GlobalSearch";
import { NotificationsBell } from "./NotificationsBell";
import { cn } from "./cn";

interface NavItem {
  href: string;
  label: string;
  icon: LucideIcon;
}

interface NavSection {
  label: string;
  items: NavItem[];
}

const sellerSections: NavSection[] = [
  {
    label: "Overview",
    items: [
      { href: "/seller", label: "Dashboard", icon: LayoutDashboard },
      { href: "/seller/analytics", label: "Analytics", icon: TrendingUp },
    ],
  },
  {
    label: "Catalog",
    items: [
      { href: "/seller/products", label: "Products", icon: Package },
      { href: "/seller/products/new", label: "New product", icon: Plus },
    ],
  },
  {
    label: "Sales",
    items: [
      { href: "/seller/orders", label: "Orders", icon: ShoppingCart },
      { href: "/seller/messages", label: "Messages", icon: MessageCircle },
      { href: "/seller/reviews", label: "Reviews", icon: Star },
    ],
  },
  {
    label: "Growth",
    items: [
      { href: "/seller/promotions", label: "Promotions", icon: Tag },
      { href: "/seller/payouts", label: "Payouts", icon: Wallet },
    ],
  },
  {
    label: "System",
    items: [{ href: "/seller/store", label: "Store settings", icon: Store }],
  },
];

const adminSections: NavSection[] = [
  {
    label: "Overview",
    items: [
      { href: "/admin", label: "Dashboard", icon: LayoutDashboard },
      { href: "/admin/analytics", label: "Analytics", icon: TrendingUp },
    ],
  },
  {
    label: "Catalog",
    items: [
      { href: "/admin/products", label: "Product moderation", icon: ShieldCheck },
      { href: "/admin/categories", label: "Categories", icon: Layers },
      { href: "/admin/brands", label: "Brands", icon: Hexagon },
      { href: "/admin/collections", label: "Collections", icon: LayoutGrid },
      { href: "/admin/banners", label: "Banners", icon: ImageIcon },
    ],
  },
  {
    label: "Sales",
    items: [
      { href: "/admin/orders", label: "Orders & shipments", icon: ShoppingCart },
      { href: "/admin/refunds", label: "Refunds & returns", icon: RotateCcw },
      { href: "/admin/payouts", label: "Payouts", icon: Wallet },
      { href: "/admin/messages", label: "Messages", icon: MessageCircle },
      { href: "/admin/reviews", label: "Review moderation", icon: Star },
    ],
  },
  {
    label: "Growth",
    items: [
      { href: "/admin/promotions", label: "Promotions & campaigns", icon: Tag },
      { href: "/admin/users", label: "Customers & users", icon: Users },
      { href: "/admin/sellers", label: "Sellers", icon: Store },
      { href: "/admin/delivery", label: "Delivery zones & fees", icon: Truck },
    ],
  },
  {
    label: "System",
    items: [
      { href: "/admin/settings", label: "Platform settings", icon: Settings },
      { href: "/admin/audit", label: "Audit log", icon: ScrollText },
    ],
  },
];

function isActive(pathname: string, href: string) {
  if (href === "/seller" || href === "/admin") return pathname === href;
  if (href === "/seller/products" && pathname === "/seller/products/new") return false;
  return pathname === href || pathname.startsWith(`${href}/`);
}

function initialsOf(name: string, email: string): string {
  const source = (name || email || "?").trim();
  const parts = source.split(/[\s@.]+/).filter(Boolean);
  if (parts.length >= 2) return `${parts[0][0]}${parts[1][0]}`.toUpperCase();
  return source.slice(0, 2).toUpperCase() || "?";
}

function NavContent({
  sections,
  pathname,
  collapsed,
  onNavigate,
}: {
  sections: NavSection[];
  pathname: string;
  collapsed: boolean;
  onNavigate?: () => void;
}) {
  return (
    <nav aria-label="Dashboard" className="thin-scroll min-h-0 flex-1 overflow-y-auto px-3 py-2.5">
      {sections.map((section) => (
        <div key={section.label} className="mb-2.5 last:mb-0">
          {!collapsed ? (
            <p className="px-3 pb-1 text-[11px] font-bold tracking-[0.12em] text-ink-soft uppercase">{section.label}</p>
          ) : (
            <div className="mx-3 mb-1.5 border-t border-line" aria-hidden />
          )}
          <ul className="space-y-0.5">
            {section.items.map((item) => {
              const active = isActive(pathname, item.href);
              const Icon = item.icon;
              return (
                <li key={item.href}>
                  <Link
                    href={item.href}
                    aria-current={active ? "page" : undefined}
                    title={collapsed ? item.label : undefined}
                    onClick={onNavigate}
                    className={cn(
                      "flex items-center gap-2.5 rounded-lg px-3 py-1.5 text-sm font-medium transition",
                      collapsed && "justify-center px-0",
                      active
                        ? "bg-forest text-white shadow-sm"
                        : "text-ink hover:bg-sand hover:text-forest",
                    )}
                  >
                    <Icon size={17} strokeWidth={1.9} className="shrink-0" aria-hidden />
                    {!collapsed ? <span className="truncate">{item.label}</span> : null}
                  </Link>
                </li>
              );
            })}
          </ul>
        </div>
      ))}
    </nav>
  );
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
  const sections = variant === "seller" ? sellerSections : adminSections;
  const title = variant === "seller" ? "Seller Dashboard" : "Administration";
  const [collapsed, setCollapsed] = useState(false);
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [userMenuOpen, setUserMenuOpen] = useState(false);

  useEffect(() => {
    try {
      if (window.localStorage.getItem("wasl-sidebar-collapsed") === "1") setCollapsed(true);
    } catch {
      /* storage unavailable */
    }
  }, []);

  useEffect(() => {
    if (!userMenuOpen) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setUserMenuOpen(false);
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [userMenuOpen]);

  function toggleCollapse() {
    setCollapsed((v) => {
      const next = !v;
      try {
        window.localStorage.setItem("wasl-sidebar-collapsed", next ? "1" : "0");
      } catch {
        /* ignore */
      }
      return next;
    });
  }

  function handleToggle() {
    if (window.matchMedia("(max-width: 1023px)").matches) {
      setDrawerOpen(true);
    } else {
      toggleCollapse();
    }
  }

  const handleLogout = async () => {
    await logout();
    router.replace("/login");
  };

  const displayName = user?.name || user?.email || "";
  const roleLabel = user ? user.role.replace(/_/g, " ") : "";
  const contextLabel = variant === "seller" ? displayName || "My store" : "WASL Admin";

  const sidebarBody = (isCollapsed: boolean, onNavigate?: () => void) => (
    <>
      <div className={cn("border-b border-line px-5 py-3.5", isCollapsed && "px-0")}>
        {isCollapsed ? (
          <div className="flex justify-center" title="WASL">
            <svg width="26" height="20" viewBox="0 0 34 26" aria-hidden="true">
              <path d="M3 3h8.2L17 16.8 22.8 3H31L19.9 24h-5.8L3 3z" fill="#17493B" />
              <path d="M22.8 3H31l-4.5 10.6-5.7-6.8z" fill="#C9724A" />
            </svg>
          </div>
        ) : (
          <>
            <Wordmark />
            <p className="mt-1.5 text-xs font-semibold tracking-wide text-ink-soft uppercase">{title}</p>
          </>
        )}
      </div>
      <NavContent sections={sections} pathname={pathname} collapsed={isCollapsed} onNavigate={onNavigate} />
      <div className="border-t border-line px-4 py-2.5">
        {user && !isCollapsed ? (
          <div className="mb-2 min-w-0">
            <p className="truncate text-sm font-semibold text-ink">{displayName}</p>
            <p className="truncate text-xs text-ink-soft">
              {user.email} · <span className="capitalize">{roleLabel}</span>
            </p>
          </div>
        ) : null}
        <button
          type="button"
          onClick={handleLogout}
          title={isCollapsed ? "Sign out" : undefined}
          className={cn(
            "flex w-full items-center justify-center gap-2 rounded-lg border border-line px-3 py-2 text-sm font-medium text-ink transition hover:border-terra hover:text-terra-dark",
            isCollapsed && "px-0",
          )}
        >
          <LogOut size={16} aria-hidden />
          {!isCollapsed ? "Sign out" : null}
        </button>
      </div>
    </>
  );

  return (
    <div className="min-h-screen bg-[#F5F1E8]">
      {/* Desktop sidebar */}
      <aside
        className={cn(
          "fixed inset-y-0 left-0 z-40 hidden flex-col border-r border-line bg-white transition-[width] duration-200 lg:flex",
          collapsed ? "w-[68px]" : "w-[260px]",
        )}
      >
        {sidebarBody(collapsed)}
      </aside>

      {/* Mobile drawer */}
      {drawerOpen ? (
        <div className="fixed inset-0 z-50 lg:hidden">
          <button type="button" aria-label="Close menu" className="absolute inset-0 bg-ink/45" onClick={() => setDrawerOpen(false)} />
          <aside className="drawer-in absolute top-0 left-0 flex h-full w-[270px] flex-col bg-white shadow-xl">
            <button
              type="button"
              aria-label="Close menu"
              onClick={() => setDrawerOpen(false)}
              className="absolute top-3 right-3 rounded-lg border border-line p-1.5 text-ink transition hover:border-terra hover:text-terra-dark"
            >
              <X size={16} />
            </button>
            {sidebarBody(false, () => setDrawerOpen(false))}
          </aside>
        </div>
      ) : null}

      <div className={cn("flex min-h-screen flex-col transition-[padding] duration-200", collapsed ? "lg:pl-[68px]" : "lg:pl-[260px]")}>
        {/* Top header */}
        <header className="sticky top-0 z-30 border-b border-line bg-white shadow-[0_1px_3px_rgba(38,34,29,0.04)]">
          <div className="flex h-14 items-center gap-2 px-3 sm:px-5">
            <button
              type="button"
              onClick={handleToggle}
              aria-label="Toggle sidebar"
              className="rounded-lg border border-line bg-white p-2 text-ink transition hover:border-forest/40 hover:text-forest"
            >
              <PanelLeft size={16} className="hidden lg:block" aria-hidden />
              <Menu size={16} className="lg:hidden" aria-hidden />
            </button>

            <GlobalSearch variant={variant} />

            <div className="ml-auto flex items-center gap-2 sm:gap-3">
              <span className="hidden text-right md:block">
                <span className="block max-w-[180px] truncate text-sm font-semibold text-ink">{contextLabel}</span>
                <span className="block text-[11px] text-ink-soft capitalize">{variant === "seller" ? "Seller account" : roleLabel || "Administration"}</span>
              </span>

              <NotificationsBell variant={variant} />

              {/* User menu */}
              <div className="relative">
                <button
                  type="button"
                  aria-label="Account menu"
                  aria-expanded={userMenuOpen}
                  onClick={() => setUserMenuOpen((v) => !v)}
                  className="flex items-center gap-2 rounded-lg p-1 transition hover:bg-cream"
                >
                  <span className="flex h-9 w-9 items-center justify-center rounded-full bg-forest text-xs font-bold text-white" aria-hidden>
                    {initialsOf(displayName, user?.email ?? "")}
                  </span>
                  <span className="hidden text-left xl:block">
                    <span className="block max-w-[140px] truncate text-sm font-semibold text-ink">{displayName}</span>
                    <span className="block text-[11px] text-ink-soft capitalize">{roleLabel}</span>
                  </span>
                  <ChevronDown size={15} className="hidden text-ink-soft xl:block" aria-hidden />
                </button>
                {userMenuOpen ? (
                  <>
                    <button type="button" aria-label="Close account menu" className="fixed inset-0 z-30 cursor-default" onClick={() => setUserMenuOpen(false)} />
                    <div className="absolute top-full right-0 z-40 mt-2 w-56 overflow-hidden rounded-xl border border-line bg-white py-1.5 shadow-xl">
                      <div className="border-b border-line px-4 py-2.5">
                        <p className="truncate text-sm font-semibold text-ink">{displayName}</p>
                        <p className="truncate text-xs text-ink-soft">{user?.email}</p>
                      </div>
                      <Link
                        href={variant === "seller" ? "/seller/store" : "/admin/settings"}
                        onClick={() => setUserMenuOpen(false)}
                        className="block px-4 py-2 text-sm text-ink transition hover:bg-cream"
                      >
                        Profile &amp; settings
                      </Link>
                      <button
                        type="button"
                        onClick={() => {
                          setUserMenuOpen(false);
                          void handleLogout();
                        }}
                        className="flex w-full items-center gap-2 px-4 py-2 text-left text-sm text-ink transition hover:bg-cream"
                      >
                        <LogOut size={15} aria-hidden /> Sign out
                      </button>
                    </div>
                  </>
                ) : null}
              </div>
            </div>
          </div>
        </header>

        <main className="mx-auto w-full max-w-[1440px] flex-1 px-4 py-6 sm:px-6 lg:px-8">{children}</main>
      </div>
    </div>
  );
}
