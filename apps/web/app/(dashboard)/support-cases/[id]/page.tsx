"use client";
import { useParams } from "next/navigation";
import { SupportCaseDetail } from "@/components/features/support-cases/SupportCaseDetail";
export default function SupportCaseDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <SupportCaseDetail id={id} />;
}
