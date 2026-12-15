"use client";

import { useParams } from "next/navigation";
import { OrderDetail } from "@/components/OrderDetail";

export default function AdminOrderDetailPage() {
  const params = useParams();
  const id = String(params.id ?? "");
  return <OrderDetail variant="admin" orderRef={id} />;
}
