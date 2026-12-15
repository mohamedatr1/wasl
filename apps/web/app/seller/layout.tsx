"use client";

import type { ReactNode } from "react";
import { RoleGate } from "@/components/Guard";
import { Shell } from "@/components/Shell";

export default function SellerLayout({ children }: { children: ReactNode }) {
  return (
    <RoleGate allow={["seller", "admin", "super_admin"]}>
      <Shell variant="seller">{children}</Shell>
    </RoleGate>
  );
}
