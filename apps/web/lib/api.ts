import { asRecord, isRecord, type AnyRecord } from "./format";

/**
 * Typed client for the VORIO backend (/api/v1).
 *
 * Auth tradeoff (dev): access + refresh tokens are kept in localStorage.
 * TODO(security): move the refresh token to an httpOnly, Secure, SameSite
 * cookie set by the backend and keep only the short-lived access token in
 * memory. The backend refresh endpoint accepts { refresh_token }.
 */
export const API_BASE_URL =
  process.env.NEXT_PUBLIC_API_BASE_URL ?? "http://localhost:8000/api/v1";

const ACCESS_KEY = "vorio_access_token";
const REFRESH_KEY = "vorio_refresh_token";

export function getAccessToken(): string | null {
  if (typeof window === "undefined") return null;
  return window.localStorage.getItem(ACCESS_KEY);
}
export function getRefreshToken(): string | null {
  if (typeof window === "undefined") return null;
  return window.localStorage.getItem(REFRESH_KEY);
}
export function setTokens(access: string | null, refresh: string | null) {
  if (typeof window === "undefined") return;
  if (access) window.localStorage.setItem(ACCESS_KEY, access);
  else window.localStorage.removeItem(ACCESS_KEY);
  if (refresh) window.localStorage.setItem(REFRESH_KEY, refresh);
  else if (refresh === null) window.localStorage.removeItem(REFRESH_KEY);
}
export function clearTokens() {
  setTokens(null, null);
}

export class ApiError extends Error {
  status: number;
  code: string;
  unreachable: boolean;
  constructor(message: string, opts: { status?: number; code?: string; unreachable?: boolean } = {}) {
    super(message);
    this.name = "ApiError";
    this.status = opts.status ?? 0;
    this.code = opts.code ?? "error";
    this.unreachable = opts.unreachable ?? false;
  }
}

export interface Page<T = AnyRecord> {
  items: T[];
  total: number;
  page: number;
  limit: number;
}

/** Normalize the paginated contract {items,total,page,limit} (tolerant of arrays / wrapper keys). */
export function toPage<T = AnyRecord>(payload: unknown, page = 1, limit = 20): Page<T> {
  if (Array.isArray(payload)) {
    return { items: payload as T[], total: payload.length, page, limit };
  }
  const rec = asRecord(payload);
  const arrKey = ["items", "data", "results", "rows"].find((k) => Array.isArray(rec[k]));
  const items = (arrKey ? (rec[arrKey] as T[]) : []) ?? [];
  const totalRaw = rec.total ?? rec.count;
  const total = typeof totalRaw === "number" ? totalRaw : items.length;
  const p = typeof rec.page === "number" ? rec.page : page;
  const l = typeof rec.limit === "number" ? rec.limit : limit;
  return { items, total, page: p, limit: l };
}

function errorFromBody(body: unknown, status: number): ApiError {
  const rec = asRecord(body);
  const err = rec.error;
  if (isRecord(err)) {
    return new ApiError(String(err.message ?? "Request failed"), {
      status,
      code: String(err.code ?? "error"),
    });
  }
  if (typeof rec.message === "string") {
    return new ApiError(rec.message, { status, code: String(rec.code ?? "error") });
  }
  if (typeof rec.detail === "string") {
    return new ApiError(rec.detail, { status, code: "error" });
  }
  if (Array.isArray(rec.detail)) {
    const msg = rec.detail
      .map((d) => (isRecord(d) ? `${(d.loc as unknown[] | undefined)?.slice(-1)[0] ?? ""}: ${d.msg ?? ""}`.trim() : String(d)))
      .join("; ");
    return new ApiError(msg || "Validation failed", { status, code: "validation_error" });
  }
  return new ApiError(`Request failed (HTTP ${status})`, { status, code: "error" });
}

let refreshInFlight: Promise<boolean> | null = null;

async function tryRefresh(): Promise<boolean> {
  const refresh = getRefreshToken();
  if (!refresh) return false;
  if (!refreshInFlight) {
    refreshInFlight = (async () => {
      try {
        const res = await fetch(`${API_BASE_URL}/auth/refresh`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ refresh_token: refresh }),
        });
        if (!res.ok) return false;
        const body = (await res.json().catch(() => ({}))) as unknown;
        const tokens = normalizeTokens(body);
        if (!tokens.access) return false;
        setTokens(tokens.access, tokens.refresh);
        return true;
      } catch {
        return false;
      } finally {
        refreshInFlight = null;
      }
    })();
  }
  return refreshInFlight;
}

export interface TokenPair {
  access: string | null;
  refresh: string | null;
  user: AnyRecord | null;
}

/** Accept {access_token,refresh_token,user?}, {accessToken,...} or nested {tokens:{...}}. */
export function normalizeTokens(payload: unknown): TokenPair {
  const rec = asRecord(payload);
  const nested = isRecord(rec.tokens) ? rec.tokens : rec;
  const access =
    (nested.access_token as string | undefined) ??
    (nested.accessToken as string | undefined) ??
    (rec.token as string | undefined) ??
    null;
  const refresh =
    (nested.refresh_token as string | undefined) ?? (nested.refreshToken as string | undefined) ?? null;
  const user = isRecord(rec.user) ? rec.user : null;
  return { access, refresh, user };
}

interface RequestOpts {
  method?: string;
  body?: unknown;
  skipRefresh?: boolean;
}

export async function request<T = unknown>(path: string, opts: RequestOpts = {}): Promise<T> {
  const { method = "GET", body, skipRefresh = false } = opts;
  const url = path.startsWith("http") ? path : `${API_BASE_URL}${path.startsWith("/") ? "" : "/"}${path}`;
  const headers: Record<string, string> = { Accept: "application/json" };
  const token = getAccessToken();
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 20000);
  let res: Response;
  try {
    res = await fetch(url, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
      signal: controller.signal,
    });
  } catch {
    clearTimeout(timer);
    throw new ApiError(
      `API unreachable — no response from ${API_BASE_URL}. Start the backend and try again.`,
      { unreachable: true, code: "unreachable" },
    );
  }
  clearTimeout(timer);

  if (res.status === 401 && !skipRefresh && !path.includes("/auth/")) {
    if (await tryRefresh()) {
      return request<T>(path, { method, body, skipRefresh: true });
    }
    clearTokens();
  }

  const text = await res.text();
  let parsed: unknown = null;
  if (text) {
    try {
      parsed = JSON.parse(text) as unknown;
    } catch {
      parsed = null;
    }
  }
  if (!res.ok) throw errorFromBody(parsed, res.status);
  return parsed as T;
}

export const api = {
  get: <T = unknown>(path: string) => request<T>(path, { method: "GET" }),
  post: <T = unknown>(path: string, body?: unknown) =>
    request<T>(path, { method: "POST", body: body ?? {} }),
  patch: <T = unknown>(path: string, body?: unknown) =>
    request<T>(path, { method: "PATCH", body: body ?? {} }),
  put: <T = unknown>(path: string, body?: unknown) =>
    request<T>(path, { method: "PUT", body: body ?? {} }),
  delete: <T = unknown>(path: string) => request<T>(path, { method: "DELETE" }),
};

/** Try several equivalent endpoint spellings in order; throw the last error. */
export async function firstSuccess<T>(attempts: Array<() => Promise<T>>): Promise<T> {
  let lastErr: unknown = null;
  for (const fn of attempts) {
    try {
      return await fn();
    } catch (e) {
      lastErr = e;
    }
  }
  throw lastErr instanceof ApiError
    ? lastErr
    : new ApiError("Request failed", { code: "error" });
}

export function qs(params: Record<string, string | number | undefined | null>): string {
  const sp = new URLSearchParams();
  Object.entries(params).forEach(([k, v]) => {
    if (v !== undefined && v !== null && v !== "") sp.set(k, String(v));
  });
  const s = sp.toString();
  return s ? `?${s}` : "";
}
