"use client";

import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from "react";
import {
  api,
  clearAccessToken,
  normalizeTokens,
  refreshAccessToken,
  setAccessToken,
  SESSION_EXPIRED_EVENT,
  ApiError,
} from "./api";
import { asRecord, isRecord, type AnyRecord } from "./format";

export type Role = "customer" | "seller" | "admin" | "super_admin" | string;

export interface CurrentUser {
  id: string;
  email: string;
  name: string;
  role: string;
  raw: AnyRecord;
}

function extractRole(rec: AnyRecord): string {
  const candidates: unknown[] = [rec.role, rec.user_role, rec.user_type, rec.type];
  for (const c of candidates) {
    if (typeof c === "string" && c) return c.toLowerCase();
    if (isRecord(c)) {
      const v = c.name ?? c.code ?? c.slug;
      if (typeof v === "string") return v.toLowerCase();
    }
  }
  if (Array.isArray(rec.roles) && rec.roles.length > 0) {
    const first = rec.roles[0];
    if (typeof first === "string") return first.toLowerCase();
    if (isRecord(first)) {
      const v = first.name ?? first.code;
      if (typeof v === "string") return v.toLowerCase();
    }
  }
  if (rec.is_superuser === true || rec.is_admin === true) return "super_admin";
  if (rec.is_seller === true) return "seller";
  return "customer";
}

export function normalizeUser(rec: AnyRecord): CurrentUser {
  const name =
    (typeof rec.full_name === "string" && rec.full_name) ||
    (typeof rec.name === "string" && rec.name) ||
    (typeof rec.first_name === "string" ? `${rec.first_name} ${rec.last_name ?? ""}`.trim() : "") ||
    "";
  return {
    id: String(rec.id ?? rec._id ?? ""),
    email: typeof rec.email === "string" ? rec.email : "",
    name,
    role: extractRole(rec),
    raw: rec,
  };
}

interface AuthCtx {
  user: CurrentUser | null;
  loading: boolean;
  authError: ApiError | null;
  login: (email: string, password: string) => Promise<CurrentUser>;
  logout: () => Promise<void>;
  reloadMe: () => Promise<void>;
}

const Ctx = createContext<AuthCtx | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<CurrentUser | null>(null);
  const [loading, setLoading] = useState(true);
  const [authError, setAuthError] = useState<ApiError | null>(null);

  const reloadMe = useCallback(async () => {
    // No persisted token to check: silently exchange the httpOnly refresh
    // cookie for a fresh in-memory access token, then load the profile.
    // A failed/absent refresh simply means "not signed in" (guards redirect
    // to /login) — it is not an error state.
    const refreshed = await refreshAccessToken();
    if (!refreshed) {
      setUser(null);
      setAuthError(null);
      setLoading(false);
      return;
    }
    try {
      const me = await api.get<unknown>("/auth/me");
      const rec = asRecord(me);
      const inner = isRecord(rec.user) ? rec.user : rec;
      setUser(normalizeUser(inner));
      setAuthError(null);
    } catch (e) {
      const err = e instanceof ApiError ? e : new ApiError("Could not load your profile");
      if (err.status === 401) {
        clearAccessToken();
        setUser(null);
        setAuthError(null);
      } else {
        setAuthError(err);
      }
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void reloadMe();
  }, [reloadMe]);

  // Mid-session expiry: the API client dispatches this when a 401 could not
  // be recovered by refreshing. Clearing the user lets guards redirect.
  useEffect(() => {
    const onExpired = () => {
      setUser(null);
      setAuthError(null);
      setLoading(false);
    };
    window.addEventListener(SESSION_EXPIRED_EVENT, onExpired);
    return () => window.removeEventListener(SESSION_EXPIRED_EVENT, onExpired);
  }, []);

  const login = useCallback(
    async (email: string, password: string): Promise<CurrentUser> => {
      const res = await api.post<unknown>("/auth/login", { email, password });
      const tokens = normalizeTokens(res);
      if (!tokens.access) {
        throw new ApiError("Login response did not include an access token", { code: "invalid_response" });
      }
      // Access token in memory only; the refresh cookie was set by the
      // backend on this response and is never touched by JS.
      setAccessToken(tokens.access);
      // Prefer /auth/me as the source of truth for the role.
      try {
        const me = await api.get<unknown>("/auth/me");
        const rec = asRecord(me);
        const u = normalizeUser(isRecord(rec.user) ? rec.user : rec);
        setUser(u);
        setAuthError(null);
        return u;
      } catch {
        if (tokens.user) {
          const u = normalizeUser(tokens.user);
          setUser(u);
          return u;
        }
        throw new ApiError("Logged in, but /auth/me failed. Please try again.", { code: "me_failed" });
      }
    },
    [],
  );

  const logout = useCallback(async () => {
    try {
      // Revokes the server session and clears the refresh cookie.
      await api.logout();
    } catch {
      // Cookie may already be gone/expired — clearing local state regardless.
    }
    clearAccessToken();
    setUser(null);
    setAuthError(null);
  }, []);

  return (
    <Ctx.Provider value={{ user, loading, authError, login, logout, reloadMe }}>
      {children}
    </Ctx.Provider>
  );
}

export function useAuth(): AuthCtx {
  const ctx = useContext(Ctx);
  if (!ctx) throw new Error("useAuth must be used within AuthProvider");
  return ctx;
}

export function dashboardForRole(role: string): string | null {
  if (role === "seller") return "/seller";
  if (role === "admin" || role === "super_admin") return "/admin";
  return null;
}
