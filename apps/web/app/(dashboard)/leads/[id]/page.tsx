"use client";

import { useParams } from "next/navigation";

import { LeadDetail } from "@/components/features/leads/LeadDetail";

export default function LeadDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <LeadDetail id={id} />;
}
