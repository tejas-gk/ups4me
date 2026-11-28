"use client";
import { useParams } from "next/navigation";
import { PurchaseOrderForm } from "@/components/features/procurement/PurchaseOrderForm";
export default function EditPurchaseOrderPage() {
  const { id } = useParams<{ id: string }>();
  return <PurchaseOrderForm editId={id} />;
}
