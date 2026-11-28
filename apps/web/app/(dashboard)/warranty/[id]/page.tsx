"use client";
import { useParams } from "next/navigation";
import { WarrantyDetail } from "@/components/features/warranties/WarrantyDetail";
export default function WarrantyDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <WarrantyDetail id={id} />;
}
