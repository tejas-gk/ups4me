"use client";
import { useParams } from "next/navigation";
import { DispatchDetail } from "@/components/features/dispatch/DispatchDetail";
export default function DispatchDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <DispatchDetail id={id} />;
}
