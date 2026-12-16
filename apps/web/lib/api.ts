import { asRecord, isRecord, type AnyRecord } from "./format";

/**
 * Typed client for the WASL backend (/api/v1).
 *
 * Auth model: the short-lived access token is held in memory only — never in
 * localStorage/sessionStorage. The long-lived refresh token lives in the
 * backend-issued httpOnly `wasl_refresh` cookie (Path=/api/v1/auth,
 * SameSite=Lax); JS cannot read it. All calls use credentials:"include" so
 * the cookie is sent to /auth/refresh and /auth/logout. A refresh token
 * returned in a response body (legacy shape) is deliberately ignored.
 */
export const API_BASE_URL =
  process.env.NEXT_PUBLIC_API_BASE_URL ?? "http://localhost:8000/api/v1";

let accessTokenInMemory: string | null = null;

export function getAccessToken(): string | null {
  return accessTokenInMemory;
}
export function setAccessToken(token: string | null) {
  accessTokenInMemory = token;
}
export function clearAccessToken() {
  accessTokenInMemory = null;
}

/** Dispatched on window when a 401 cannot be recovered by refreshing. */
export const SESSION_EXPIRED_EVENT = "wasl:session-expired";

function notifySessionExpired() {
  if (typeof window !== "undefined") {
    window.dispatchEvent(new Event(SESSION_EXPIRED_EVENT));
  }
}

let refreshInFlight: Promise<boolean> | null = null;

/**
 * Silent refresh: POST /auth/refresh with the httpOnly cookie. The body is
 * an empty JSON object (the endpoint requires a JSON body; the cookie is
 * the credential). Single-flight so concurrent 401s share one refresh. On
 * success the new access token is kept in memory; on any failure the
 * session is cleared.
 */
export function refreshAccessToken(): Promise<boolean> {
  if (!refreshInFlight) {
    refreshInFlight = (async () => {
      try {
        const res = await fetch(`${API_BASE_URL}/auth/refresh`, {
          method: "POST",
          credentials: "include",
          headers: { Accept: "application/json", "Content-Type": "application/json" },
          body: "{}",
        });
        if (!res.ok) {
          clearAccessToken();
          return false;
        }
        const body = (await res.json().catch(() => ({}))) as unknown;
        const tokens = normalizeTokens(body);
        if (!tokens.access) {
          clearAccessToken();
          return false;
        }
        setAccessToken(tokens.access);
        return true;
      } catch {
        clearAccessToken();
        return false;
      } finally {
        refreshInFlight = null;
      }
    })();
  }
  return refreshInFlight;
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

export interface TokenPair {
  access: string | null;
  user: AnyRecord | null;
}

/**
 * Accept {access_token,user?}, {accessToken,...} or nested {tokens:{...}}.
 * A refresh_token in the body is intentionally NOT returned or persisted —
 * the httpOnly cookie is the only refresh credential.
 */
export function normalizeTokens(payload: unknown): TokenPair {
  const rec = asRecord(payload);
  const nested = isRecord(rec.tokens) ? rec.tokens : rec;
  const access =
    (nested.access_token as string | undefined) ??
    (nested.accessToken as string | undefined) ??
    (rec.token as string | undefined) ??
    null;
  const user = isRecord(rec.user) ? rec.user : null;
  return { access, user };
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
      credentials: "include",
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
    if (await refreshAccessToken()) {
      return request<T>(path, { method, body, skipRefresh: true });
    }
    clearAccessToken();
    notifySessionExpired();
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

/**
 * Upload an image file (multipart/form-data) to POST /uploads/image.
 * Auth uses the in-memory access token; on 401 it refreshes once and retries.
 */
export async function uploadImage(
  file: File,
  kind = "product",
): Promise<{ url: string; path: string; size: number; content_type: string }> {
  const doUpload = async (): Promise<Response> => {
    const fd = new FormData();
    fd.append("file", file);
    fd.append("kind", kind);
    const headers: Record<string, string> = { Accept: "application/json" };
    const token = getAccessToken();
    if (token) headers.Authorization = `Bearer ${token}`;
    return fetch(`${API_BASE_URL}/uploads/image`, {
      method: "POST",
      headers,
      credentials: "include",
      body: fd,
    });
  };
  let res: Response;
  try {
    res = await doUpload();
    if (res.status === 401 && (await refreshAccessToken())) {
      res = await doUpload();
    }
  } catch {
    throw new ApiError(`API unreachable — no response from ${API_BASE_URL}.`, {
      unreachable: true,
      code: "unreachable",
    });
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
  return parsed as { url: string; path: string; size: number; content_type: string };
}

/** SSE endpoint for buyer/seller messaging events (message, typing, read). */
export function conversationStreamUrl(): string | null {
  const token = getAccessToken();
  if (!token) return null;
  return `${API_BASE_URL}/conversations/stream?token=${encodeURIComponent(token)}`;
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
  /** Revoke the server session and clear the refresh cookie (no body). */
  logout: () => request<unknown>("/auth/logout", { method: "POST", skipRefresh: true }),
  uploadImage,
};

/**
 * Only these failures justify trying the next equivalent spelling: the route
 * or resource does not exist here (404/405, a not-found error code, or a
 * locally wrapped "not found" error). Everything else — 403, 409/422
 * validation, 5xx, network-unreachable — propagates immediately so real
 * errors surface in the UI instead of being masked by a fallback attempt.
 */
function isFallthroughError(err: unknown): boolean {
  if (err instanceof ApiError) {
    return (
      err.status === 404 ||
      err.status === 405 ||
      /not.?found|no_such/i.test(err.code)
    );
  }
  return err instanceof Error && /not found/i.test(err.message);
}

function toApiError(err: unknown): ApiError {
  if (err instanceof ApiError) return err;
  if (err instanceof Error && /not found/i.test(err.message)) {
    return new ApiError(err.message, { status: 404, code: "not_found" });
  }
  return new ApiError(err instanceof Error ? err.message : "Request failed", { code: "error" });
}

/** Try several equivalent endpoint spellings in order; see fallthrough policy above. */
export async function firstSuccess<T>(attempts: Array<() => Promise<T>>): Promise<T> {
  let lastErr: unknown = null;
  for (const fn of attempts) {
    try {
      return await fn();
    } catch (e) {
      lastErr = e;
      if (!isFallthroughError(e)) throw toApiError(e);
    }
  }
  throw toApiError(lastErr);
}

export function qs(params: Record<string, string | number | undefined | null>): string {
  const sp = new URLSearchParams();
  Object.entries(params).forEach(([k, v]) => {
    if (v !== undefined && v !== null && v !== "") sp.set(k, String(v));
  });
  const s = sp.toString();
  return s ? `?${s}` : "";
}
