"use client";

import type { ReactNode } from "react";
import { RoleGate } from "@/components/Guard";
import { Shell } from "@/components/Shell";

export default function AdminLayout({ children }: { children: ReactNode }) {
  return (
    <RoleGate allow={["admin", "super_admin"]}>
      <Shell variant="admin">{children}</Shell>
    </RoleGate>
  );
}
