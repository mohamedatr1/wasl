"use client";

import { useParams } from "next/navigation";
import { OrderDetail } from "@/components/OrderDetail";

export default function SellerOrderDetailPage() {
  const params = useParams();
  const id = String(params.id ?? "");
  return <OrderDetail variant="seller" orderRef={id} />;
}
