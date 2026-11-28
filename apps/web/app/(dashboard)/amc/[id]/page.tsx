"use client";

import { useParams } from "next/navigation";

import { AmcDetail } from "@/components/features/amc/AmcDetail";

export default function AmcDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <AmcDetail id={id} />;
}
