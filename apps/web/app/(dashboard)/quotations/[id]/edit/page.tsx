"use client";
import { useParams } from "next/navigation";
import { QuotationForm } from "@/components/features/quotations/QuotationForm";
export default function AmendQuotationPage() {
  const { id } = useParams<{ id: string }>();
  return <QuotationForm amendId={id} />;
}
