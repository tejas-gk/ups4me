"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { CheckCircle2 } from "lucide-react";
import { toast } from "sonner";

import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { PdfActions } from "@/components/common/PdfActions";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function InvoiceDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { data: inv, isLoading } = useQuery({ queryKey: qk.invoice(id), queryFn: () => api.invoices.get(id) });
  const markPaid = useMutation({
    mutationFn: () => api.invoices.setStatus(id, "paid"),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.invoice(id) }); qc.invalidateQueries({ queryKey: ["invoices"] }); toast.success("Marked paid"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading || !inv) return <Skeleton className="h-72 w-full rounded-2xl" />;
  const interState = inv.igst > 0;

  return (
    <div>
      <DetailHeader backHref="/invoices" title={inv.invoice_number} subtitle={inv.customer_name}
        pills={<StatusBadge status={inv.status} />}
        actions={<>
          <PdfActions loadPdf={() => api.invoices.pdf(id)} loadLink={() => api.invoices.link(id)} loadShare={(ch) => api.invoices.share(id, ch)} />
          {inv.status === "issued" && can(me?.role, "invoice:manage") &&
            <Button onClick={() => markPaid.mutate()} disabled={markPaid.isPending}><CheckCircle2 className="size-4" /> Mark paid</Button>}
        </>} />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="lg:col-span-2">
          <Section title="Line items">
            <div className="overflow-x-auto">
              <table className="w-full min-w-[560px] text-sm">
                <thead className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                  <tr className="border-b border-border"><th className="py-2 text-left">Item</th><th className="py-2 text-left">HSN</th><th className="py-2 text-right">Qty</th><th className="py-2 text-right">Rate</th><th className="py-2 text-right">GST</th><th className="py-2 text-right">Amount</th></tr>
                </thead>
                <tbody>
                  {inv.lines.map((l, i) => (
                    <tr key={i} className="border-b border-border/60 last:border-0">
                      <td className="py-2.5 font-medium">{l.description}</td>
                      <td className="py-2.5 text-muted-foreground">{l.hsn_code ?? "—"}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.quantity}</td>
                      <td className="py-2.5 text-right tabular-nums">{money(l.unit_price)}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.gst_percent}%</td>
                      <td className="py-2.5 text-right font-medium tabular-nums">{money(l.line_total)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <div className="mt-4 space-y-1 text-right text-sm">
              <div className="flex justify-end gap-8 text-muted-foreground"><span>Subtotal</span><span className="w-32 tabular-nums">{money(inv.subtotal)}</span></div>
              {interState
                ? <div className="flex justify-end gap-8 text-muted-foreground"><span>IGST</span><span className="w-32 tabular-nums">{money(inv.igst)}</span></div>
                : <>
                    <div className="flex justify-end gap-8 text-muted-foreground"><span>CGST</span><span className="w-32 tabular-nums">{money(inv.cgst)}</span></div>
                    <div className="flex justify-end gap-8 text-muted-foreground"><span>SGST</span><span className="w-32 tabular-nums">{money(inv.sgst)}</span></div>
                  </>}
              <div className="flex justify-end gap-8 text-base font-bold"><span>Total</span><span className="w-32 tabular-nums">{money(inv.total)}</span></div>
            </div>
          </Section>
        </div>
        <div>
          <Section title="Details">
            <Field label="Customer" value={inv.customer_name} />
            <Field label="Bill to" value={inv.customer_address ? <span className="whitespace-pre-line">{inv.customer_address}</span> : "—"} />
            <Field label="Ship to" value={(inv.ship_to_address ?? inv.customer_address) ? <span className="whitespace-pre-line">{inv.ship_to_address ?? inv.customer_address}</span> : "—"} />
            <Field label="GSTIN" value={inv.customer_gstin} />
            <Field label="Place of supply" value={inv.place_of_supply} />
            <Field label="Tax type" value={interState ? "Inter-state (IGST)" : "Intra-state (CGST + SGST)"} />
            <Field label="Issued" value={fmtDate(inv.issued_at)} />
          </Section>
        </div>
      </div>
    </div>
  );
}
