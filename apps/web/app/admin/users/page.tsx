"use client";

import { useMemo, useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, idOf, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import {
  Badge,
  Card,
  EmptyState,
  ErrorBanner,
  PageHeader,
  Pagination,
  Spinner,
  StatusBadge,
  TableSkeleton,
  btnSmall,
  inputCls,
  labelCls,
} from "@/components/ui";

const ROLES = ["customer", "seller", "admin", "super_admin"];

function userName(u: AnyRecord): string {
  const fromParts = [u.first_name, u.last_name].filter((v) => typeof v === "string").join(" ").trim();
  return pickStr(u, ["full_name", "name"]) || fromParts || "—";
}

function userStatus(u: AnyRecord): string {
  if (typeof u.is_active === "boolean") return u.is_active ? "active" : "suspended";
  return pickStr(u, ["status", "state"]) || "active";
}

export default function AdminUsersPage() {
  const [page, setPage] = useState(1);
  const [role, setRole] = useState("");
  const [search, setSearch] = useState("");
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const limit = 20;

  const { data, loading, error, reload } = useAsync(
    async () =>
      toPage<AnyRecord>(
        await api.get<unknown>(`/admin/users${qs({ page, limit, role: role || undefined })}`),
        page,
        limit,
      ),
    [page, role],
  );

  const items = useMemo(() => {
    const all = data?.items ?? [];
    if (!search.trim()) return all;
    const q = search.toLowerCase();
    return all.filter((u) => `${userName(u)} ${pickStr(u, ["email"])}`.toLowerCase().includes(q));
  }, [data, search]);

  async function setStatus(user: AnyRecord, next: "active" | "suspended") {
    const id = idOf(user);
    if (!window.confirm(`${next === "suspended" ? "Suspend" : "Reactivate"} ${pickStr(user, ["email"]) || userName(user)}?`)) return;
    setBusyId(id);
    setActionError(null);
    try {
      await firstSuccess([
        () => api.patch(`/admin/users/${id}/status`, { status: next, is_active: next === "active" }),
        () => api.patch(`/admin/users/${id}`, { status: next, is_active: next === "active" }),
      ]);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Status update failed"));
    } finally {
      setBusyId(null);
    }
  }

  async function changeRole(user: AnyRecord, nextRole: string) {
    const id = idOf(user);
    if (!nextRole || nextRole === pickStr(user, ["role"])) return;
    if (!window.confirm(`Change this user's role to “${nextRole}”?`)) return;
    setBusyId(id);
    setActionError(null);
    try {
      await api.patch(`/admin/users/${id}`, { role: nextRole });
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Role change failed"));
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div>
      <PageHeader title="Users" description="All marketplace accounts. Suspend/reactivate accounts or adjust roles." />

      {actionError ? (
        <div className="mb-4"><ErrorBanner error={actionError} onRetry={reload} /></div>
      ) : null}

      <div className="mb-4 flex flex-wrap items-end gap-3">
        <div className="min-w-[220px] flex-1">
          <label htmlFor="user-search" className={labelCls}>Search this page</label>
          <input id="user-search" value={search} onChange={(e) => setSearch(e.target.value)} className={inputCls} placeholder="Name or email…" />
        </div>
        <div>
          <label htmlFor="user-role" className={labelCls}>Role</label>
          <select id="user-role" value={role} onChange={(e) => { setRole(e.target.value); setPage(1); }} className={inputCls}>
            <option value="">All roles</option>
            {ROLES.map((r) => <option key={r} value={r}>{r.replace(/_/g, " ")}</option>)}
          </select>
        </div>
      </div>

      <Card className="p-4">
        {loading ? (
          <TableSkeleton rows={6} cols={5} />
        ) : error ? (
          <ErrorBanner error={error} onRetry={reload} title="Users unavailable" />
        ) : items.length === 0 ? (
          <EmptyState title="No users found" description="No accounts match the current filters." />
        ) : (
          <div className="thin-scroll overflow-x-auto">
            <table className="w-full min-w-[760px] text-left text-sm">
              <thead>
                <tr className="border-b border-line text-xs tracking-wide text-ink-soft uppercase">
                  <th scope="col" className="pb-2 pr-3 font-semibold">User</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Role</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Status</th>
                  <th scope="col" className="pb-2 pr-3 font-semibold">Joined</th>
                  <th scope="col" className="pb-2 font-semibold text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {items.map((u, i) => {
                  const id = idOf(u) || String(i);
                  const status = userStatus(u);
                  const suspended = /suspend|inactive|banned|disabled/.test(status);
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <span className="font-medium text-ink">{userName(u)}</span>
                        <span className="block text-xs text-ink-soft">{pickStr(u, ["email"]) || id}</span>
                      </td>
                      <td className="py-2.5 pr-3">
                        <Badge tone={pickStr(u, ["role"]) === "customer" ? "gray" : "green"}>
                          <span className="capitalize">{pickStr(u, ["role"]).replace(/_/g, " ") || "—"}</span>
                        </Badge>
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">{formatDate(u.created_at ?? u.date_joined)}</td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex items-center justify-end gap-1.5">
                          <label className="sr-only" htmlFor={`role-${id}`}>Role for {pickStr(u, ["email"])}</label>
                          <select
                            id={`role-${id}`}
                            defaultValue={pickStr(u, ["role"])}
                            disabled={busyId === id}
                            onChange={(e) => void changeRole(u, e.target.value)}
                            className="rounded-md border border-line bg-white px-2 py-1.5 text-xs font-medium text-ink"
                          >
                            {ROLES.map((r) => <option key={r} value={r}>{r.replace(/_/g, " ")}</option>)}
                          </select>
                          <button
                            type="button"
                            className={`${btnSmall} ${suspended ? "" : "hover:border-danger hover:text-danger"}`}
                            disabled={busyId === id}
                            onClick={() => void setStatus(u, suspended ? "active" : "suspended")}
                          >
                            {busyId === id ? <Spinner label="" /> : suspended ? "Reactivate" : "Suspend"}
                          </button>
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
    </div>
  );
}
