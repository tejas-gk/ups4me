"use client";
import { useParams } from "next/navigation";
import { ProcurementDetail } from "@/components/features/procurement/ProcurementDetail";
export default function ProcurementDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <ProcurementDetail id={id} />;
}
