"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { ArrowRight, Check, FileCheck, Pencil, Plus, RotateCcw, UserCog, X } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { ActivityDialog } from "@/components/common/ActivityDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { StatusBadge } from "@/components/common/StatusBadge";
import { BillingAddressField, leadFullAddress } from "@/components/features/leads/BillingAddressField";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Lead, Quotation } from "@/lib/domain";
import { fmtDate, humanize, money, todayISO } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";

// The normal funnel SKIPS negotiation — it is offered as an extra, optional step
// off `quotation_sent` only when the live quotation actually carries a discount.
const NEXT: Record<string, string> = {
  new: "contacted", contacted: "qualified", requirement_collected: "qualified",
  qualified: "quotation_sent", quotation_sent: "won", negotiation: "won",
};

/** Render a requirement custom-field value for read-only display. */
function fmtReqValue(v: unknown): string {
  if (typeof v === "boolean") return v ? "Yes" : "No";
  if (Array.isArray(v)) return v.join(", ");
  return String(v);
}

export function LeadDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const router = useRouter();
  const { data: lead, isLoading } = useQuery({ queryKey: qk.lead(id), queryFn: () => api.leads.get(id) });
  const quotesQ = useQuery({ queryKey: qk.leadQuotations(id), queryFn: () => api.quotations.list({ lead_id: id }) });
  const [convertOpen, setConvertOpen] = useState(false);

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: qk.lead(id) });
    qc.invalidateQueries({ queryKey: ["leads"] });
  };
  const transition = useMutation({
    mutationFn: (status: string) => api.leads.transition(id, status),
    onSuccess: () => { invalidate(); toast.success("Lead updated"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading || !lead) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const quotes = quotesQ.data?.items ?? [];
  const approved = quotes.filter((q) => q.status === "approved" || q.status === "sent");
  const canConvert = lead.status === "won" && quotes.some((q) => q.status === "approved");
  const live = lead.status !== "won" && lead.status !== "lost";
  const target = NEXT[lead.status];
  // Both "quotation sent" and "won" require an APPROVED current quotation —
  // sharing it with the customer is optional. Enforced by the backend.
  const currentQuote = quotes.find((q) => q.is_current);
  const hasApprovedQuote = !!currentQuote && (currentQuote.status === "approved" || currentQuote.status === "sent");
  const needsApproved = target === "won" || target === "quotation_sent";
  const stepBlocked = needsApproved && !hasApprovedQuote;
  const blockedReason = !currentQuote
    ? "Generate a quotation for this lead first"
    : "Approve the quotation first";
  // Negotiation is only meaningful once a discount is on the table.
  const canNegotiate = lead.status === "quotation_sent" && (currentQuote?.discount_total ?? 0) > 0;

  return (
    <div>
      <DetailHeader backHref="/leads" title={lead.customer_name} subtitle={lead.lead_number}
        pills={<StatusBadge status={lead.status} />}
        actions={
          <>
            {canConvert && <Button onClick={() => setConvertOpen(true)}><FileCheck className="size-4" /> Convert to order</Button>}
            {live && target && (
              <Button variant="outline" onClick={() => transition.mutate(target)}
                disabled={transition.isPending || stepBlocked}
                title={stepBlocked ? blockedReason : undefined}>
                {target === "won" ? "Mark won" : `Move to ${humanize(target)}`} <ArrowRight className="size-4" />
              </Button>
            )}
            {live && canNegotiate && (
              <Button variant="ghost" onClick={() => transition.mutate("negotiation")}
                disabled={transition.isPending}
                title="The quotation carries a discount — track it as a negotiation">
                Move to negotiation
              </Button>
            )}
            {live && <Button variant="ghost" onClick={() => transition.mutate("lost")} disabled={transition.isPending}><X className="size-4" /> Mark lost</Button>}
            {lead.status === "lost" && <Button variant="outline" onClick={() => transition.mutate("new")}><RotateCcw className="size-4" /> Reopen</Button>}
            <ActivityDialog resourceType="lead" resourceId={id} />
          </>
        } />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Details">
            <Field label="Owner" value={lead.assigned_to_name ?? "Unassigned"} />
            <Field label="Phone" value={lead.phone} />
            <Field label="Location" value={[lead.city, lead.taluk].filter(Boolean).join(", ") || "—"} />
            <Field label="Address" value={lead.address || "—"} />
            <Field label="Pincode" value={lead.pincode || "—"} />
            <Field label="Email" value={lead.email || "—"} />
            <Field label="Source" value={lead.source ? humanize(lead.source) : "—"} />
            <Field label="Application" value={lead.application_type ? humanize(lead.application_type) : "—"} />
            <Field label="Inquiry date" value={fmtDate(lead.inquiry_date)} />
            <Field label="Next follow-up" value={fmtDate(lead.next_follow_up)} />
            {lead.notes && <Field label="Notes" value={lead.notes} />}
          </Section>

          <Section title="Requirements">
            {lead.requirements.length === 0
              ? <p className="text-sm text-muted-foreground">None captured.</p>
              : lead.requirements.map((r, i) => {
                // r.values keys are the human field labels; skip blanks.
                const fields = Object.entries(r.values ?? {}).filter(
                  ([, v]) => v !== null && v !== undefined && String(v).trim() !== "",
                );
                return (
                  <div key={i} className="border-b border-border py-2.5 text-sm last:border-0">
                    <div className="flex items-center justify-between gap-3">
                      <span className="font-medium">{r.product_type_name ?? "Product type"}</span>
                      <span className="text-muted-foreground">×{r.quantity}</span>
                    </div>
                    {fields.length > 0 && (
                      <dl className="mt-1.5 grid gap-x-4 gap-y-1 text-xs sm:grid-cols-2">
                        {fields.map(([label, v]) => (
                          <div key={label} className="flex gap-1.5">
                            <dt className="shrink-0 text-muted-foreground">{label}:</dt>
                            <dd className="min-w-0 wrap-break-word font-medium">{fmtReqValue(v)}</dd>
                          </div>
                        ))}
                      </dl>
                    )}
                  </div>
                );
              })}
          </Section>

          <QuotationsSection leadId={id} lead={lead} quotes={quotes} />
        </div>

        <div className="space-y-5">
          <FollowupsSection leadId={id} converted={!!lead.converted_customer_id} />
          {isHoRole(me?.role) && <ReassignSection lead={lead} onDone={invalidate} />}
        </div>
      </div>

      <ConvertDialog open={convertOpen} onOpenChange={setConvertOpen} lead={lead}
        quotes={approved} onConverted={(orderId) => router.push(`/orders/${orderId}`)} />
    </div>
  );
}

function QuotationsSection({ leadId, lead, quotes }: { leadId: string; lead: Lead; quotes: Quotation[] }) {
  // A lead has a single quotation chain: if one already exists, "add" amends the
  // current revision; otherwise it starts a fresh chain.
  const currentQuote = quotes.find((q) => q.is_current);
  const addHref = currentQuote ? `/quotations/${currentQuote.id}/edit` : `/quotations/new?lead=${leadId}`;
  return (
    <Section title="Quotations" actions={!lead.converted_customer_id && (
      <Button variant="ghost" size="sm" asChild>
        <Link href={addHref}>
          {currentQuote ? <><Pencil className="size-4" /> Revise</> : <><Plus className="size-4" /> New</>}
        </Link>
      </Button>
    )}>
      {quotes.length === 0
        ? <p className="text-sm text-muted-foreground">No quotations yet.</p>
        : quotes.map((q) => (
          <Link key={q.id} href={`/quotations/${q.id}`} className="flex items-center justify-between border-b border-border py-2.5 last:border-0 hover:text-primary">
            <div><p className="text-sm font-medium">{q.quote_number}</p><p className="text-xs text-muted-foreground">{money(q.total)}</p></div>
            <StatusBadge status={q.status} />
          </Link>
        ))}
    </Section>
  );
}

function FollowupsSection({ leadId, converted }: { leadId: string; converted: boolean }) {
  const qc = useQueryClient();
  const [date, setDate] = useState("");
  const { data } = useQuery({ queryKey: qk.leadFollowups(leadId), queryFn: () => api.leads.followups(leadId) });
  const invalidate = () => { qc.invalidateQueries({ queryKey: qk.leadFollowups(leadId) }); qc.invalidateQueries({ queryKey: qk.lead(leadId) }); };
  const add = useMutation({ mutationFn: () => api.leads.addFollowup(leadId, { due_on: date }), onSuccess: () => { setDate(""); invalidate(); toast.success("Follow-up scheduled"); }, onError: (e) => toast.error((e as Error).message) });
  const complete = useMutation({ mutationFn: (fid: string) => api.leads.completeFollowup(fid), onSuccess: () => { invalidate(); toast.success("Marked complete"); }, onError: (e) => toast.error((e as Error).message) });

  return (
    <Section title="Follow-ups">
      {!converted && (
        <div className="mb-3 flex gap-2">
          <Input type="date" min={todayISO()} value={date} onChange={(e) => setDate(e.target.value)} />
          <Button size="sm" onClick={() => date ? add.mutate() : toast.error("Pick a date")} disabled={add.isPending}>Add</Button>
        </div>
      )}
      {(data ?? []).length === 0
        ? <p className="text-sm text-muted-foreground">No follow-ups scheduled.</p>
        : (data ?? []).map((fu) => (
          <div key={fu.id} className="flex items-center justify-between border-b border-border py-2.5 last:border-0">
            <div>
              <p className="text-sm font-medium">{fmtDate(fu.due_on)}</p>
              {fu.note && <p className="text-xs text-muted-foreground">{fu.note}</p>}
            </div>
            {fu.status === "done"
              ? <StatusBadge status="done" />
              : <Button size="icon-sm" variant="ghost" onClick={() => complete.mutate(fu.id)}><Check className="size-4" /></Button>}
          </div>
        ))}
    </Section>
  );
}

function ReassignSection({ lead, onDone }: { lead: Lead; onDone: () => void }) {
  const { data } = useQuery({ queryKey: qk.leadAssignees(lead.franchise_id), queryFn: () => api.leads.assignees(lead.franchise_id) });
  const assign = useMutation({ mutationFn: (uid: string) => api.leads.assign(lead.id, uid), onSuccess: () => { onDone(); toast.success("Owner reassigned"); }, onError: (e) => toast.error((e as Error).message) });
  return (
    <Section title="Owner">
      <Select value={lead.assigned_to_id ?? ""} onValueChange={(v) => assign.mutate(v)}>
        <SelectTrigger><SelectValue placeholder="Assign owner" /><UserCog className="size-4 text-muted-foreground" /></SelectTrigger>
        <SelectContent>
          {(data ?? []).map((a) => <SelectItem key={a.id} value={a.id}>{a.full_name} · {a.active_lead_count} active</SelectItem>)}
        </SelectContent>
      </Select>
    </Section>
  );
}

function ConvertDialog({ open, onOpenChange, lead, quotes, onConverted }: {
  open: boolean; onOpenChange: (v: boolean) => void; lead: Lead;
  quotes: { id: string; quote_number: string; total: number }[]; onConverted: (orderId: string) => void;
}) {
  const [quoteId, setQuoteId] = useState(quotes[0]?.id ?? "");
  // Billing is prefilled from the address captured on the lead; it's only
  // editable (textarea) after "Edit", or when the lead has no address.
  const leadAddress = leadFullAddress(lead);
  const [billing, setBilling] = useState(leadAddress);
  const [editingBilling, setEditingBilling] = useState(!leadAddress);
  const [delivery, setDelivery] = useState("");
  const [sameAsBilling, setSameAsBilling] = useState(true);
  useEffect(() => {
    if (open) { setBilling(leadAddress); setEditingBilling(!leadAddress); }
  }, [open, leadAddress]);
  const deliveryAddress = (sameAsBilling ? billing : delivery).trim();
  // order_type is no longer collected — the backend defaults it.
  const convert = useMutation({
    mutationFn: () => api.leads.convert(lead.id, { quotation_id: quoteId || quotes[0]?.id, billing_address: billing.trim(), delivery_address: deliveryAddress }),
    onSuccess: (res) => { toast.success("Order created"); onOpenChange(false); onConverted(res.order.id); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Convert to order</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2">
            <Label>Approved quotation</Label>
            <Select value={quoteId} onValueChange={setQuoteId}>
              <SelectTrigger><SelectValue placeholder="Choose quotation" /></SelectTrigger>
              <SelectContent>{quotes.map((q) => <SelectItem key={q.id} value={q.id}>{q.quote_number} · {money(q.total)}</SelectItem>)}</SelectContent>
            </Select>
          </div>
          <BillingAddressField value={billing} onChange={setBilling} editing={editingBilling} onEdit={() => setEditingBilling(true)} />
          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <Label>Delivery address</Label>
              <label className="flex items-center gap-2 text-xs font-normal text-muted-foreground">
                <Checkbox checked={sameAsBilling} onCheckedChange={(v) => setSameAsBilling(!!v)} /> Same as billing
              </label>
            </div>
            <Textarea value={sameAsBilling ? billing : delivery} onChange={(e) => setDelivery(e.target.value)} disabled={sameAsBilling} placeholder="Delivery / shipping address" />
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => convert.mutate()} disabled={convert.isPending || !quoteId || !billing.trim()}>{convert.isPending ? "Converting…" : "Confirm & convert"}</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
