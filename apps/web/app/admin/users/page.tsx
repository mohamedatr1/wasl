"use client";

import { useMemo, useState } from "react";
import { api, firstSuccess, qs, toPage, ApiError } from "@/lib/api";
import { formatDate, idOf, pickStr, type AnyRecord } from "@/lib/format";
import { useAsync } from "@/lib/hooks";
import { useAuth } from "@/lib/auth";
import {
  Badge,
  Card,
  ConfirmDialog,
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
  selectCls,
  selectSmCls,
  tableCls,
  tableScrollCls,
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

const ROLE_TONES: Record<string, string> = {
  customer: "gray",
  seller: "terra",
  admin: "green",
  super_admin: "solid",
};

export default function AdminUsersPage() {
  const { user: currentUser } = useAuth();
  const [page, setPage] = useState(1);
  const [role, setRole] = useState("");
  const [search, setSearch] = useState("");
  const [busyId, setBusyId] = useState<string | null>(null);
  const [actionError, setActionError] = useState<ApiError | null>(null);
  const [pendingSuspend, setPendingSuspend] = useState<{ user: AnyRecord; next: "active" | "suspended" } | null>(null);
  const [pendingRole, setPendingRole] = useState<{ user: AnyRecord; nextRole: string } | null>(null);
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

  async function confirmSetStatus() {
    if (!pendingSuspend) return;
    const { user, next } = pendingSuspend;
    const id = idOf(user);
    setBusyId(id);
    setActionError(null);
    try {
      await firstSuccess([
        () => api.patch(`/admin/users/${id}/status`, { status: next, is_active: next === "active" }),
        () => api.patch(`/admin/users/${id}`, { status: next, is_active: next === "active" }),
      ]);
      setPendingSuspend(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Status update failed"));
      setPendingSuspend(null);
    } finally {
      setBusyId(null);
    }
  }

  async function confirmChangeRole() {
    if (!pendingRole) return;
    const { user, nextRole } = pendingRole;
    const id = idOf(user);
    setBusyId(id);
    setActionError(null);
    try {
      await api.patch(`/admin/users/${id}`, { role: nextRole });
      setPendingRole(null);
      reload();
    } catch (e) {
      setActionError(e instanceof ApiError ? e : new ApiError("Role change failed"));
      setPendingRole(null);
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
          <label htmlFor="user-search" className={labelCls}>Search</label>
          <input id="user-search" value={search} onChange={(e) => setSearch(e.target.value)} className={inputCls} placeholder="Name or email…" />
        </div>
        <div>
          <label htmlFor="user-role" className={labelCls}>Role</label>
          <select id="user-role" value={role} onChange={(e) => { setRole(e.target.value); setPage(1); }} className={selectCls}>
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
          <div className={tableScrollCls}>
            <table className={`${tableCls} min-w-[760px]`}>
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
                  const userRole = pickStr(u, ["role"]);
                  const isSelf = currentUser !== null && String(currentUser.id) === id;
                  const protectedRow = isSelf || userRole === "super_admin";
                  const guardTitle = isSelf
                    ? "This is your own account"
                    : userRole === "super_admin"
                      ? "Super admin accounts can't be changed here"
                      : undefined;
                  return (
                    <tr key={id} className="border-b border-line/60 last:border-0 hover:bg-cream/50">
                      <td className="py-2.5 pr-3">
                        <span className="font-medium text-ink">{userName(u)}</span>
                        <span className="block text-xs text-ink-soft">{pickStr(u, ["email"]) || id}</span>
                      </td>
                      <td className="py-2.5 pr-3">
                        <Badge tone={ROLE_TONES[userRole] ?? "gray"}>
                          <span className="capitalize">{userRole.replace(/_/g, " ") || "—"}</span>
                        </Badge>
                      </td>
                      <td className="py-2.5 pr-3"><StatusBadge status={status} /></td>
                      <td className="py-2.5 pr-3 whitespace-nowrap text-ink-soft">{formatDate(u.created_at ?? u.date_joined)}</td>
                      <td className="py-2.5 whitespace-nowrap">
                        <span className="flex items-center justify-end gap-1.5">
                          <label className="sr-only" htmlFor={`role-${id}`}>Role for {pickStr(u, ["email"])}</label>
                          <select
                            id={`role-${id}`}
                            value={userRole}
                            disabled={busyId === id || protectedRow}
                            title={guardTitle}
                            onChange={(e) => {
                              const nextRole = e.target.value;
                              if (!nextRole || nextRole === userRole) return;
                              setPendingRole({ user: u, nextRole });
                            }}
                            className={selectSmCls}
                          >
                            {ROLES.map((r) => <option key={r} value={r}>{r.replace(/_/g, " ")}</option>)}
                          </select>
                          <button
                            type="button"
                            className={`${btnSmall} ${suspended ? "" : "hover:border-danger hover:text-danger"}`}
                            disabled={busyId === id || protectedRow}
                            title={guardTitle}
                            onClick={() => setPendingSuspend({ user: u, next: suspended ? "active" : "suspended" })}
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

      <ConfirmDialog
        open={pendingSuspend !== null}
        title={pendingSuspend?.next === "suspended" ? "Suspend this account?" : "Reactivate this account?"}
        description={
          pendingSuspend ? (
            <>
              {pendingSuspend.next === "suspended" ? "Suspend" : "Reactivate"}{" "}
              <span className="font-semibold text-ink">
                {pickStr(pendingSuspend.user, ["email"]) || userName(pendingSuspend.user)}
              </span>
              {pendingSuspend.next === "suspended"
                ? ". They will no longer be able to sign in or trade."
                : ". They will be able to sign in again."}
            </>
          ) : null
        }
        confirmLabel={pendingSuspend?.next === "suspended" ? "Suspend account" : "Reactivate account"}
        danger={pendingSuspend?.next === "suspended"}
        busy={busyId !== null}
        onConfirm={() => void confirmSetStatus()}
        onCancel={() => setPendingSuspend(null)}
      />
      <ConfirmDialog
        open={pendingRole !== null}
        title="Change user role?"
        description={
          pendingRole ? (
            <>
              Change{" "}
              <span className="font-semibold text-ink">
                {pickStr(pendingRole.user, ["email"]) || userName(pendingRole.user)}
              </span>{" "}
              from “{pickStr(pendingRole.user, ["role"]).replace(/_/g, " ")}” to “
              {pendingRole.nextRole.replace(/_/g, " ")}”? Their dashboard access changes immediately.
            </>
          ) : null
        }
        confirmLabel="Change role"
        busy={busyId !== null}
        onConfirm={() => void confirmChangeRole()}
        onCancel={() => setPendingRole(null)}
      />
    </div>
  );
}
