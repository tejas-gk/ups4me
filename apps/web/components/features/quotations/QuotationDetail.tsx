"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, ExternalLink, FileCheck, Pencil, Send, X } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { ActivityDialog } from "@/components/common/ActivityDialog";
import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { PdfActions } from "@/components/common/PdfActions";
import { StatusBadge } from "@/components/common/StatusBadge";
import { BillingAddressField, leadFullAddress } from "@/components/features/leads/BillingAddressField";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Quotation } from "@/lib/domain";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function QuotationDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const router = useRouter();
  const { data: q, isLoading } = useQuery({ queryKey: qk.quotation(id), queryFn: () => api.quotations.get(id) });
  const revsQ = useQuery({ queryKey: qk.quotationRevisions(id), queryFn: () => api.quotations.revisions(id) });
  const [convertOpen, setConvertOpen] = useState(false);

  const invalidate = () => { qc.invalidateQueries({ queryKey: qk.quotation(id) }); qc.invalidateQueries({ queryKey: ["quotations"] }); };
  const transition = useMutation({ mutationFn: (s: string) => api.quotations.transition(id, s), onSuccess: () => { invalidate(); toast.success("Updated"); }, onError: (e) => toast.error((e as Error).message) });

  if (isLoading || !q) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const manage = can(me?.role, "quote:manage");
  // A DISCOUNTED quotation is approved by the HO Executive and nobody else
  // (mirrors quotation_service.transition); a zero-discount one by anyone
  // holding quote:approve.
  const discounted = q.discount_total > 0;
  const approve = discounted
    ? me?.role === "ho_executive"
    : can(me?.role, "quote:approve");
  const live = !["converted", "expired", "rejected"].includes(q.status);

  return (
    <div>
      <DetailHeader backHref="/quotations" title={q.quote_number} subtitle={`${q.customer_name} · Rev ${q.revision_number}`}
        pills={<StatusBadge status={q.status} />}
        actions={
          <>
            {q.lead_id && <Button variant="ghost" asChild><Link href={`/leads/${q.lead_id}`}><ExternalLink className="size-4" /> View lead</Link></Button>}
            {q.order_id && <Button variant="ghost" asChild><Link href={`/orders/${q.order_id}`}><ExternalLink className="size-4" /> View order{q.order_number ? ` ${q.order_number}` : ""}</Link></Button>}
            {q.status === "draft" && manage && <Button onClick={() => transition.mutate("submitted")}><Send className="size-4" /> Submit</Button>}
            {q.status === "submitted" && approve && <>
              <Button onClick={() => transition.mutate("approved")}><Check className="size-4" /> Approve</Button>
              <Button variant="ghost" onClick={() => transition.mutate("rejected")}><X className="size-4" /> Reject</Button>
            </>}
            {q.status === "submitted" && !approve && discounted && can(me?.role, "quote:approve") && (
              <span className="text-sm text-muted-foreground">Awaiting Head Office Executive approval (discounted)</span>
            )}
            {(q.status === "approved" || q.status === "sent") && <>
              {q.status === "approved" && manage && <Button variant="outline" onClick={() => transition.mutate("sent")}><Send className="size-4" /> Mark as sent</Button>}
              {manage && q.is_current && <Button onClick={() => setConvertOpen(true)}><FileCheck className="size-4" /> Convert to order</Button>}
            </>}
            {(q.status === "approved" || q.status === "sent" || q.status === "converted") &&
              <PdfActions loadPdf={() => api.quotations.pdf(id)} loadLink={() => api.quotations.link(id)} loadShare={(ch) => api.quotations.share(id, ch)} />}
            {live && manage && <Button variant="ghost" asChild><Link href={`/quotations/${id}/edit`}><Pencil className="size-4" /> Amend</Link></Button>}
            <ActivityDialog resourceType="quotation" resourceId={id} />
          </>
        } />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="lg:col-span-2">
          <Section title="Line items">
            <div className="overflow-x-auto">
              <table className="w-full min-w-[520px] text-sm">
                <thead className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                  <tr className="border-b border-border">
                    <th className="py-2 text-left">Product</th><th className="py-2 text-right">Qty</th>
                    <th className="py-2 text-right">Price</th><th className="py-2 text-right">Disc</th><th className="py-2 text-right">Amount</th>
                  </tr>
                </thead>
                <tbody>
                  {q.lines.map((l, i) => (
                    <tr key={i} className="border-b border-border/60 last:border-0">
                      <td className="py-2.5 font-medium">{l.description}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.quantity}</td>
                      <td className="py-2.5 text-right tabular-nums">{money(l.unit_price)}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.discount_percent}%</td>
                      <td className="py-2.5 text-right font-medium tabular-nums">{money(l.line_total)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <div className="mt-4 space-y-1 text-right text-sm">
              <div className="flex justify-end gap-8 text-muted-foreground"><span>Subtotal</span><span className="w-32 tabular-nums">{money(q.subtotal)}</span></div>
              {q.discount_total > 0 && <div className="flex justify-end gap-8 text-muted-foreground"><span>Discount</span><span className="w-32 tabular-nums">−{money(q.discount_total)}</span></div>}
              <div className="flex justify-end gap-8 text-muted-foreground"><span>GST</span><span className="w-32 tabular-nums">{money(q.gst_total)}</span></div>
              <div className="flex justify-end gap-8 text-base font-bold"><span>Total</span><span className="w-32 tabular-nums">{money(q.total)}</span></div>
            </div>
          </Section>
        </div>
        <div className="space-y-5">
          <Section title="Summary">
            <Field label="Deliver within" value={q.delivery_within_days != null ? `${q.delivery_within_days} days` : "—"} />
            <Field label="Created" value={fmtDate(q.created_at)} />
            {q.notes && <Field label="Notes" value={q.notes} />}
          </Section>
          <Section title="Revisions">
            {(revsQ.data ?? []).map((r) => (
              <Link key={r.id} href={`/quotations/${r.id}`} className="flex items-center justify-between border-b border-border py-2 last:border-0 text-sm hover:text-primary">
                <span>Rev {r.revision_number}{r.is_current ? " · current" : ""}</span>
                <StatusBadge status={r.status} />
              </Link>
            ))}
          </Section>
        </div>
      </div>

      <ConvertDialog open={convertOpen} onOpenChange={setConvertOpen} quote={q}
        onConverted={(orderId) => router.push(`/orders/${orderId}`)} />
    </div>
  );
}

/** Convert an approved/sent quotation into an order. A lead-linked quote goes
 *  through the lead-convert endpoint (builds the full customer + a mandatory
 *  billing address); a lead-less quote uses the bare quotation-convert path. */
function ConvertDialog({ open, onOpenChange, quote, onConverted }: {
  open: boolean; onOpenChange: (v: boolean) => void; quote: Quotation; onConverted: (orderId: string) => void;
}) {
  const isLead = !!quote.lead_id;
  // Billing is prefilled from the lead's captured address (read-only + "Edit").
  const leadQ = useQuery({
    queryKey: qk.lead(quote.lead_id ?? ""),
    queryFn: () => api.leads.get(quote.lead_id!),
    enabled: open && isLead,
  });
  const leadAddress = leadFullAddress(leadQ.data);
  const [billing, setBilling] = useState("");
  const [editingBilling, setEditingBilling] = useState(false);
  const [delivery, setDelivery] = useState("");
  const [sameAsBilling, setSameAsBilling] = useState(true);
  const [confirmOpen, setConfirmOpen] = useState(false);
  const deliveryAddress = (isLead && sameAsBilling ? billing : delivery).trim();
  useEffect(() => {
    if (open && leadQ.isSuccess) { setBilling(leadAddress); setEditingBilling(!leadAddress); }
  }, [open, leadQ.isSuccess, leadAddress]);
  // order_type is no longer collected — the backend defaults it.
  const convert = useMutation({
    mutationFn: () => isLead
      ? api.leads.convert(quote.lead_id!, { quotation_id: quote.id, billing_address: billing.trim(), delivery_address: deliveryAddress }).then((r) => r.order.id)
      : api.quotations.convert(quote.id, { delivery_address: deliveryAddress }).then((o) => o.id),
    onSuccess: (orderId) => { toast.success("Order created"); onOpenChange(false); onConverted(orderId); },
    onError: (e) => toast.error((e as Error).message),
  });
  // Lead-linked quotes mark the lead WON and spin up the customer — confirm first.
  const submit = () => {
    if (isLead) { if (!billing.trim()) { toast.error("Enter a billing address"); return; } setConfirmOpen(true); }
    else convert.mutate();
  };
  return (
    <>
      <Dialog open={open} onOpenChange={onOpenChange}>
        <DialogContent className="sm:max-w-md">
          <DialogHeader><DialogTitle>Convert to order</DialogTitle></DialogHeader>
          <div className="space-y-4">
            {isLead ? (
              <>
                {leadQ.isLoading ? <Skeleton className="h-16 w-full" /> : (
                  <BillingAddressField value={billing} onChange={setBilling}
                    editing={editingBilling || leadQ.isError} onEdit={() => setEditingBilling(true)} />
                )}
                <div className="space-y-2">
                  <div className="flex items-center justify-between">
                    <Label>Delivery address</Label>
                    <label className="flex items-center gap-2 text-xs font-normal text-muted-foreground">
                      <Checkbox checked={sameAsBilling} onCheckedChange={(v) => setSameAsBilling(!!v)} /> Same as billing
                    </label>
                  </div>
                  <Textarea value={sameAsBilling ? billing : delivery} onChange={(e) => setDelivery(e.target.value)} disabled={sameAsBilling} placeholder="Delivery / shipping address" />
                </div>
              </>
            ) : (
              <div className="space-y-2"><Label>Delivery address</Label>
                <Textarea value={delivery} onChange={(e) => setDelivery(e.target.value)} placeholder="Delivery / shipping address (optional)" /></div>
            )}
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
            <Button onClick={submit} disabled={convert.isPending || (isLead && !billing.trim())}>{convert.isPending ? "Converting…" : "Convert to order"}</Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
      <ConfirmDialog open={confirmOpen} onOpenChange={setConfirmOpen}
        title="Convert lead to order?"
        description="This will mark the lead WON and create the customer."
        confirmLabel="Confirm & convert"
        onConfirm={() => convert.mutate()} />
    </>
  );
}
