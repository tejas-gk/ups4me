"use client";
import { useParams } from "next/navigation";
import { ServiceDetail } from "@/components/features/service/ServiceDetail";
export default function ServiceDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <ServiceDetail id={id} />;
}
