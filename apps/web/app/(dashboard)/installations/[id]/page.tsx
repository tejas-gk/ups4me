"use client";
import { useParams } from "next/navigation";
import { InstallationDetail } from "@/components/features/installations/InstallationDetail";
export default function InstallationDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <InstallationDetail id={id} />;
}
