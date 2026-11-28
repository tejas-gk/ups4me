"use client";
import { useParams } from "next/navigation";
import { InvoiceDetail } from "@/components/features/invoices/InvoiceDetail";
export default function InvoiceDetailPage() {
  const { id } = useParams<{ id: string }>();
  return <InvoiceDetail id={id} />;
}
