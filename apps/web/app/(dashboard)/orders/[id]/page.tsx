"use client";
import { useParams } from "next/navigation";
import { OrderDetail } from "@/components/features/orders/OrderDetail";
export default function OrderDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <OrderDetail id={id} />;
}
