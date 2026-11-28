"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { CalendarClock, Check, Send, TriangleAlert, Truck, UserCog, Zap } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { ActivityDialog } from "@/components/common/ActivityDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { MediaUploader, type BufferedMedia } from "@/components/common/MediaUploader";
import { SignaturePad } from "@/components/common/SignaturePad";
import { PdfActions } from "@/components/common/PdfActions";
import { ProofsViewer } from "@/components/common/ProofsViewer";
import { SearchSelect } from "@/components/common/SearchSelect";
import { StatusBadge } from "@/components/common/StatusBadge";
import { ProductsBox } from "@/components/features/orders/ProductsBox";
import { Button } from "@/components/ui/button";
import { FieldError } from "@/components/ui/field-error";
import * as valid from "@/lib/validation";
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
import type { InstallationJob, InvoiceLine, Order, WorkloadBrief } from "@/lib/domain";
import { fmtDate, fmtDateTime, humanize, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, keepsControlAfterTransfer } from "@/lib/rbac";
import { relativeTime } from "@/lib/ui";
import { cn } from "@/lib/utils";

export function OrderDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { data: o, isLoading } = useQuery({ queryKey: qk.order(id), queryFn: () => api.orders.get(id) });
  const serialsQ = useQuery({ queryKey: qk.orderSerials(id), queryFn: () => api.orders.serials(id) });
  // The generated invoice (once serialised) carries the tax split for the summary breakdown.
  const invoicesQ = useQuery({ queryKey: qk.invoices({ order_id: id }), queryFn: () => api.invoices.list({ order_id: id }) });
  const inv = invoicesQ.data?.items[0];
  const [escalateOpen, setEscalateOpen] = useState(false);

  const resolveEscalation = useMutation({
    mutationFn: () => api.orders.resolveEscalation(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.order(id) }); toast.success("Escalation resolved"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading || !o) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canManage = can(me?.role, "order:manage");
  const canSerialize = can(me?.role, "order:serialize");
  // Delivery is now driven by an assigned logistics executive (mobile). On web the
  // order handler (order:assign) assigns them; managers keep the manual delivery UI
  // as a fallback (order:manage / order:deliver).
  const canAssign = can(me?.role, "order:assign");
  const canDeliver = can(me?.role, "order:deliver");
  // Delivery actions: order managers, or the logistics executive assigned to this
  // order (UAT F1 — mirrors backend _assert_can_deliver).
  const canRunDelivery = canManage || (canDeliver && !!me?.id && o.assigned_logistics_executive_id === me.id);
  const canEscalate = can(me?.role, "order:escalate");
  // Products lock === invoice generated: the whole order stays gated behind the lock.
  const locked = serialsQ.data?.locked ?? false;
  // Customer support escalates an in-process order (invoiced/locked, not yet delivered).
  const inProcess = locked && o.dispatch_status !== "delivered";
  // The original sales/finance handler loses write access once the order is
  // transferred to the service team (backend enforces this; we mirror it in UI).
  // Mirrors backend _assert_order_mutable: exempts admin/HO/franchisee and the SM.
  const readOnly = !!o.transferred
    && me?.id === o.owner_id
    && me?.id !== o.assigned_service_manager_id
    && !keepsControlAfterTransfer(me?.role);

  return (
    <div>
      <DetailHeader backHref="/orders" title={o.order_number} subtitle={o.customer_name}
        pills={<>
          <StatusBadge status={o.payment_status} label={`Payment: ${humanize(o.payment_status)}`} />
          <StatusBadge status={o.dispatch_status} label={`Delivery: ${humanize(o.dispatch_status)}`} />
          <StatusBadge status={o.installation_status} label={`Install: ${o.installation_status.replace("_", " ")}`} />
          {o.escalated && <StatusBadge status="escalated" tone="danger" label="Escalated" />}
        </>}
        actions={<>
          {canEscalate && inProcess && !o.escalated && (
            <Button variant="outline" onClick={() => setEscalateOpen(true)}><TriangleAlert className="size-4" /> Escalate</Button>
          )}
          {canManage && o.escalated && (
            <Button variant="outline" onClick={() => resolveEscalation.mutate()} disabled={resolveEscalation.isPending}>
              <Check className="size-4" /> Resolve escalation
            </Button>
          )}
          <ActivityDialog resourceType="order" resourceId={id} />
        </>} />

      {o.escalated && (
        <div className="mb-5 rounded-xl border border-rose-500/30 bg-rose-500/5 px-4 py-3 text-sm">
          <p className="flex items-center gap-1.5 font-medium text-rose-600 dark:text-rose-400">
            <TriangleAlert className="size-4" /> Escalated{o.escalated_at ? ` · ${relativeTime(o.escalated_at)}` : ""}
          </p>
          {o.escalation_note && <p className="mt-1 whitespace-pre-wrap text-muted-foreground">{o.escalation_note}</p>}
        </div>
      )}
      {readOnly && (
        <div className="mb-5 rounded-xl border border-border bg-muted/40 px-4 py-3 text-sm text-muted-foreground">
          This order was transferred to the service team — you have read-only access.
        </div>
      )}
      <EscalateDialog orderId={id} open={escalateOpen} onOpenChange={setEscalateOpen} />

      {(o.handled_by || o.last_action) && (
        <div className="mb-5 flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted-foreground">
          {o.handled_by && <span>Handled by <span className="font-medium text-foreground">{o.handled_by}</span></span>}
          {o.last_action && (
            <span>
              Last action: {humanize(o.last_action)}{o.last_action_by ? ` by ${o.last_action_by}` : ""}
              {o.last_action_at ? ` · ${relativeTime(o.last_action_at)}` : ""}
            </span>
          )}
        </div>
      )}

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <ProductsBox id={id} canEdit={canSerialize && !readOnly} />
          {locked && (
            <>
              <PaymentsSection order={o} canPay={can(me?.role, "order:payment") && !readOnly} />
              {(canManage || canAssign || canDeliver) && (
                <DeliverySection order={o} canManage={canRunDelivery && !readOnly} canAssign={canAssign && !readOnly} />
              )}
              <Section title="Proofs & acknowledgements">
                <ProofsViewer
                  queryKey={["order-media", o.id]}
                  list={() => api.orders.media(o.id)}
                  blob={(m) => api.orders.mediaBlob(o.id, m)}
                  emptyText="No delivery proofs yet."
                />
              </Section>
              <InstallSection order={o} canSchedule={can(me?.role, "install:schedule") && !readOnly} />
            </>
          )}
        </div>
        {locked && (
          <div className="space-y-5">
            <Section title="Summary">
              <Field label="Order type" value={o.order_type} />
              {inv ? (
                <>
                  <Field label="Subtotal (excl. GST)" value={money(inv.subtotal)} />
                  <Field label="GST" value={money(inv.gst_total)} />
                  <Field label="Total (incl. GST)" value={money(inv.total)} />
                </>
              ) : (
                <Field label="Total (incl. GST)" value={money(o.total_amount)} />
              )}
              <Field label="Paid" value={money(o.amount_paid)} />
              {o.transferred && <Field label="Handled by" value={o.handled_by} />}
              <Field label="Committed by" value={fmtDate(o.delivery_committed_on)} />
              <Field label="Created" value={fmtDate(o.created_at)} />
            </Section>
            {canManage && <TransferSection order={o} locked={locked} readOnly={readOnly} />}
          </div>
        )}
      </div>
    </div>
  );
}

function PaymentsSection({ order, canPay }: { order: Order; canPay: boolean }) {
  const qc = useQueryClient();
  const [open, setOpen] = useState(false);
  const paymentsQ = useQuery({ queryKey: qk.orderPayments(order.id), queryFn: () => api.orders.payments(order.id) });
  const invoicesQ = useQuery({ queryKey: qk.invoices({ order_id: order.id }), queryFn: () => api.invoices.list({ order_id: order.id }) });
  const inv = invoicesQ.data?.items[0];
  const due = Math.max(0, order.total_amount - order.amount_paid);

  return (
    <Section title="Payments" actions={inv && <PdfActions loadPdf={() => api.invoices.pdf(inv.id)} loadLink={() => api.invoices.link(inv.id)} loadShare={(ch) => api.invoices.share(inv.id, ch)} />}>
      <div className="grid grid-cols-3 gap-3 rounded-xl bg-muted/40 p-3 text-center">
        <div><p className="text-xs text-muted-foreground">Total</p><p className="font-bold">{money(order.total_amount)}</p></div>
        <div><p className="text-xs text-muted-foreground">Paid</p><p className="font-bold text-emerald-600 dark:text-emerald-400">{money(order.amount_paid)}</p></div>
        <div><p className="text-xs text-muted-foreground">Due</p><p className="font-bold text-amber-600 dark:text-amber-400">{money(due)}</p></div>
      </div>
      {canPay && <PaymentStatusSelector order={order} />}
      <div className="mt-3">
        {(paymentsQ.data ?? []).map((p) => (
          <div key={p.id} className="flex items-center justify-between border-b border-border py-2 text-sm last:border-0">
            <span>{fmtDate(p.paid_on)} · {p.payment_type}</span><span className="font-medium">{money(p.amount)}</span>
          </div>
        ))}
      </div>
      {canPay && due > 0 && <Button className="mt-3" size="sm" onClick={() => setOpen(true)}>Record payment</Button>}
      <RecordPaymentDialog order={order} due={due} open={open} onOpenChange={setOpen}
        onDone={() => { qc.invalidateQueries({ queryKey: qk.order(order.id) }); qc.invalidateQueries({ queryKey: qk.orderPayments(order.id) }); }} />
    </Section>
  );
}

/** A 3-state payment-status selector. Unpaid & Credit are set directly; "Paid" is
 *  computed by the backend once payments settle the balance, so it is never
 *  manually selectable — tapping it explains why. */
function PaymentStatusSelector({ order }: { order: Order }) {
  const qc = useQueryClient();
  const current = order.payment_status;
  const mut = useMutation({
    mutationFn: (status: "unpaid" | "credit") => api.orders.setPaymentStatus(order.id, status),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.order(order.id) }); toast.success("Payment status updated"); },
    onError: (e) => toast.error((e as Error).message),
  });
  const base = "flex-1 rounded-lg px-3 py-1.5 text-sm font-medium capitalize transition";
  return (
    <div className="mt-3">
      <p className="mb-1.5 text-xs text-muted-foreground">Payment status</p>
      <div className="flex gap-1 rounded-xl bg-muted p-1">
        {(["unpaid", "credit"] as const).map((v) => (
          <button key={v} type="button" disabled={mut.isPending}
            onClick={() => current !== v && mut.mutate(v)}
            className={cn(base, current === v ? "bg-background text-foreground shadow-sm" : "text-muted-foreground hover:text-foreground")}>
            {v}
          </button>
        ))}
        <button type="button" title="Record payments to mark this order paid"
          onClick={() => { if (current !== "paid") toast("Record payments to mark this order paid"); }}
          className={cn(base, "cursor-not-allowed",
            current === "paid" ? "bg-background text-emerald-600 shadow-sm dark:text-emerald-400" : "text-muted-foreground/50")}>
          Paid
        </button>
      </div>
    </div>
  );
}

function RecordPaymentDialog({ order, due, open, onOpenChange, onDone }: { order: Order; due: number; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  const [type, setType] = useState("partial");
  const [amount, setAmount] = useState("");
  const [date, setDate] = useState(new Date().toISOString().slice(0, 10));
  const mut = useMutation({
    mutationFn: () => api.orders.recordPayment(order.id, { payment_type: type, amount: type === "full" ? due : Number(amount), paid_on: date }),
    onSuccess: () => { toast.success("Payment recorded"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  // Partial payment must be a positive amount that doesn't exceed the balance due.
  const amountErr = type === "partial"
    ? valid.number(amount, { required: true, min: 0.01, max: Math.round(due), label: "Amount" })
    : null;
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-sm">
        <DialogHeader><DialogTitle>Record payment</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Type</Label>
            <Select value={type} onValueChange={setType}><SelectTrigger><SelectValue /></SelectTrigger>
              <SelectContent><SelectItem value="partial">Partial</SelectItem><SelectItem value="full">Full (₹{Math.round(due)})</SelectItem></SelectContent></Select>
          </div>
          {type === "partial" && <div className="space-y-2"><Label>Amount (max ₹{Math.round(due)})</Label><Input type="number" min={0} step="0.01" value={amount} onChange={(e) => setAmount(e.target.value)} aria-invalid={!!amountErr} /><FieldError>{amountErr}</FieldError></div>}
          <div className="space-y-2"><Label>Date</Label><Input type="date" value={date} onChange={(e) => setDate(e.target.value)} /></div>
        </div>
        <DialogFooter><Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button><Button onClick={() => mut.mutate()} disabled={mut.isPending || !!amountErr}>Record</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function DeliverySection({ order, canManage, canAssign }: { order: Order; canManage: boolean; canAssign: boolean }) {
  const qc = useQueryClient();
  const [setupOpen, setSetupOpen] = useState(false);
  const [deliverOpen, setDeliverOpen] = useState(false);
  const [assignOpen, setAssignOpen] = useState(false);
  const [ackSig, setAckSig] = useState<string | null>(null);
  // Cargo/POD photos are held in a client buffer and only POSTed when the action is
  // submitted — nothing persists if the section is abandoned (fixes the re-upload cap bug).
  const [cargoBuf, setCargoBuf] = useState<BufferedMedia[]>([]);
  const [podBuf, setPodBuf] = useState<BufferedMedia[]>([]);
  const invalidate = () => { qc.invalidateQueries({ queryKey: qk.order(order.id) }); qc.invalidateQueries({ queryKey: qk.orderMedia(order.id) }); };
  const dispatch = useMutation({
    mutationFn: async () => {
      // Upload the buffered cargo photos + acknowledger signature, then dispatch.
      for (const m of cargoBuf) {
        await api.orders.addMedia(order.id, { kind: "cargo_photo", data_base64: m.dataBase64, content_type: m.contentType });
      }
      if (ackSig != null) {
        await api.orders.addMedia(order.id, { kind: "ack_signature", data_base64: ackSig, content_type: "image/png" });
      }
      return api.orders.dispatch(order.id);
    },
    onSuccess: () => { setCargoBuf([]); setAckSig(null); invalidate(); toast.success("Marked dispatched"); },
    onError: (e) => toast.error((e as Error).message),
  });

  const carrier = !!order.delivery_type && order.delivery_type !== "self";
  return (
    <Section title="Delivery" actions={order.dispatch_status === "delivered" && <PdfActions label="Receipt" loadPdf={() => api.orders.receiptPdf(order.id)} loadLink={() => api.orders.receiptLink(order.id)} loadShare={(ch) => api.orders.receiptShare(order.id, ch)} />}>
      {(canAssign || order.assigned_logistics_executive_name) && (
        <div className="mb-4 rounded-xl border border-border p-3">
          <Field label="Logistics executive" value={order.assigned_logistics_executive_name ?? "Unassigned"} />
          {canAssign && order.dispatch_status !== "delivered" && (
            <Button className="mt-2" size="sm" variant="outline" onClick={() => setAssignOpen(true)}>
              <UserCog className="size-4" /> {order.assigned_logistics_executive_name ? "Reassign" : "Assign"} logistics executive
            </Button>
          )}
          <AssignLogisticsDialog order={order} open={assignOpen} onOpenChange={setAssignOpen} />
        </div>
      )}
      {!order.delivery_type ? (
        <>
          <p className="text-sm text-muted-foreground">Set the delivery method to begin.</p>
          {canManage && <Button className="mt-3" size="sm" onClick={() => setSetupOpen(true)}><Truck className="size-4" /> Set delivery details</Button>}
        </>
      ) : (
        <div className="space-y-3">
          <Field label="Method" value={order.delivery_type.replace("_", " ")} />
          {order.courier_name && <Field label="Courier" value={order.courier_name} />}
          {order.transport_number && <Field label="Transport #" value={order.transport_number} />}
          {canManage && order.dispatch_status === "pending" && (
            <div className="space-y-3 rounded-xl border border-border p-3">
              {carrier && <>
                <div className="flex items-center justify-between"><span className="text-sm">Cargo photos</span><MediaUploader label="Add" buffered items={cargoBuf} onBufferChange={setCargoBuf} min={2} max={2} /></div>
                <div className="space-y-2 border-t border-border pt-3"><span className="text-sm">Acknowledger signature</span><SignaturePad value={ackSig} onChange={setAckSig} /></div>
              </>}
              <Button size="sm" onClick={() => dispatch.mutate()} disabled={dispatch.isPending || (carrier && (cargoBuf.length < 2 || ackSig === null))}><Send className="size-4" /> Mark dispatched</Button>
            </div>
          )}
          {canManage && order.dispatch_status !== "pending" && order.dispatch_status !== "delivered" && (
            <div className="space-y-3 rounded-xl border border-border p-3">
              <div className="flex items-center justify-between"><span className="text-sm">Proof-of-delivery photos</span><MediaUploader label="Add" buffered items={podBuf} onBufferChange={setPodBuf} min={2} max={2} /></div>
              <Button size="sm" onClick={() => setDeliverOpen(true)} disabled={carrier && podBuf.length < 2}>Mark delivered</Button>
            </div>
          )}
          {order.dispatch_status === "delivered" && <Field label="Received by" value={order.received_by} />}
        </div>
      )}
      <SetDeliveryDialog order={order} open={setupOpen} onOpenChange={setSetupOpen} onDone={invalidate} />
      <DeliverConfirmDialog order={order} open={deliverOpen} onOpenChange={setDeliverOpen} podBuf={podBuf} onDone={() => { setPodBuf([]); invalidate(); }} onError={invalidate} />
    </Section>
  );
}

function SetDeliveryDialog({ order, open, onOpenChange, onDone }: { order: Order; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  // shipping_address is fixed at order creation — displayed read-only and never sent.
  const [f, setF] = useState({ delivery_type: "self", courier_name: "", transporter_name: "", transport_number: "", expected_delivery_on: "" });
  const mut = useMutation({
    mutationFn: () => api.orders.setDelivery(order.id, Object.fromEntries(Object.entries(f).map(([k, v]) => [k, v || null]))),
    onSuccess: () => { toast.success("Delivery details saved"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Delivery details</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Method</Label>
            <Select value={f.delivery_type} onValueChange={(v) => setF((s) => ({ ...s, delivery_type: v }))}><SelectTrigger><SelectValue /></SelectTrigger>
              <SelectContent><SelectItem value="self">Self pickup</SelectItem><SelectItem value="third_party">Third-party courier</SelectItem><SelectItem value="company_dispatched">Company dispatched</SelectItem></SelectContent></Select>
          </div>
          {f.delivery_type !== "self" && <>
            <div className="space-y-2"><Label>Courier / transporter</Label><Input value={f.courier_name} onChange={(e) => setF((s) => ({ ...s, courier_name: e.target.value }))} /></div>
            <div className="space-y-2"><Label>Transport number</Label><Input value={f.transport_number} onChange={(e) => setF((s) => ({ ...s, transport_number: e.target.value }))} /></div>
          </>}
          <div className="space-y-2">
            <Label>Shipping address (set at order creation)</Label>
            <div className="whitespace-pre-wrap rounded-xl border border-border bg-muted/40 px-3 py-2 text-sm text-muted-foreground">{order.shipping_address || "—"}</div>
          </div>
          <div className="space-y-2"><Label>Expected delivery</Label><Input type="date" value={f.expected_delivery_on} onChange={(e) => setF((s) => ({ ...s, expected_delivery_on: e.target.value }))} /></div>
        </div>
        <DialogFooter><Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button><Button onClick={() => mut.mutate()} disabled={mut.isPending}>Save</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function DeliverConfirmDialog({ order, open, onOpenChange, onDone, onError, podBuf = [] }: { order: Order; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void; onError?: () => void; podBuf?: BufferedMedia[] }) {
  const [f, setF] = useState({ received_by: "", damage_shortage_report: "", customer_remarks: "" });
  // Customer/receiver signs on delivery (required for every delivery type).
  const [receiverSig, setReceiverSig] = useState<string | null>(null);
  const mut = useMutation({
    mutationFn: async () => {
      // Upload the buffered proof-of-delivery photos + receiver signature, then confirm.
      for (const m of podBuf) {
        await api.orders.addMedia(order.id, { kind: "pod_photo", data_base64: m.dataBase64, content_type: m.contentType });
      }
      if (receiverSig != null) {
        await api.orders.addMedia(order.id, { kind: "receiver_signature", data_base64: receiverSig, content_type: "image/png" });
      }
      return api.orders.deliver(order.id, { received_by: f.received_by.trim(), damage_shortage_report: f.damage_shortage_report.trim() || null, customer_remarks: f.customer_remarks.trim() || null });
    },
    onSuccess: () => { setReceiverSig(null); toast.success("Marked delivered"); onOpenChange(false); onDone(); },
    onError: (e) => { toast.error((e as Error).message); onError?.(); },
  });
  const submit = () => {
    if (!f.received_by.trim()) return toast.error("Record who received it");
    if (receiverSig == null) return toast.error("Capture the receiver's signature");
    mut.mutate();
  };
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Confirm delivery</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Received by (customer / receiver name)</Label><Input value={f.received_by} onChange={(e) => setF((s) => ({ ...s, received_by: e.target.value }))} /></div>
          <div className="space-y-2"><Label>Customer / receiver signature</Label><SignaturePad value={receiverSig} onChange={setReceiverSig} /></div>
          <div className="space-y-2"><Label>Damage / shortage (optional)</Label><Textarea value={f.damage_shortage_report} onChange={(e) => setF((s) => ({ ...s, damage_shortage_report: e.target.value }))} /></div>
          <div className="space-y-2"><Label>Customer remarks (optional)</Label><Textarea value={f.customer_remarks} onChange={(e) => setF((s) => ({ ...s, customer_remarks: e.target.value }))} /></div>
        </div>
        <DialogFooter><Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending || !f.received_by.trim() || receiverSig == null}>Confirm</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function InstallSection({ order, canSchedule }: { order: Order; canSchedule: boolean }) {
  const [open, setOpen] = useState(false);
  const [rescheduleMode, setRescheduleMode] = useState(false);
  const delivered = order.dispatch_status === "delivered";
  const scheduled = !!order.installation_job_id;
  const jobQ = useQuery({
    queryKey: ["installation", order.installation_job_id],
    queryFn: () => api.installations.get(order.installation_job_id!),
    enabled: scheduled,
  });
  const job = jobQ.data;
  const canReschedule = canSchedule && !!job && (job.status === "assigned" || job.status === "on_hold");

  return (
    <Section title="Installation">
      <Field label="Status" value={order.installation_status.replace("_", " ")} />
      {order.installation_status === "not_required" ? (
        <p className="text-sm text-muted-foreground">No installation required for this order.</p>
      ) : scheduled && job ? (
        <div className="mt-2 space-y-1">
          <Field label="Technician" value={job.technician_name ?? "Unassigned"} />
          {job.product_name && <Field label="Products" value={job.product_name} />}
          {job.slot_start && <Field label="Scheduled" value={fmtDate(job.slot_start)} />}
          <Field label="Site address" value={job.site_address ?? "—"} />
          {canReschedule && (
            <Button className="mt-2" size="sm" variant="outline"
              onClick={() => { setRescheduleMode(true); setOpen(true); }}>
              <CalendarClock className="size-4" /> Reschedule
            </Button>
          )}
        </div>
      ) : !delivered ? (
        <p className="text-sm text-muted-foreground">Scheduling unlocks after the order is delivered.</p>
      ) : (order.installation_status !== "completed" && canSchedule && (
        <Button className="mt-2" size="sm" onClick={() => { setRescheduleMode(false); setOpen(true); }}>
          <CalendarClock className="size-4" /> Schedule technician
        </Button>
      ))}
      {open && (
        <ScheduleInstallDialog
          key={rescheduleMode ? `resched-${job?.id ?? ""}` : "new"}
          order={order}
          job={rescheduleMode ? job : undefined}
          open={open}
          onOpenChange={setOpen}
        />
      )}
    </Section>
  );
}

function ScheduleInstallDialog(
  { order, job, open, onOpenChange }:
  { order: Order; job?: InstallationJob; open: boolean; onOpenChange: (v: boolean) => void },
) {
  const qc = useQueryClient();
  const isReschedule = !!job;
  const invQ = useQuery({ queryKey: qk.invoices({ order_id: order.id }), queryFn: () => api.invoices.list({ order_id: order.id }), enabled: open });
  const techQ = useQuery({ queryKey: ["order-techs", order.id], queryFn: () => api.orders.technicians(order.id), enabled: open });
  const lines = invQ.data?.items[0]?.lines ?? [];
  const shipping = (order.shipping_address ?? "").trim();
  const [tech, setTech] = useState(job?.technician_id ?? "");
  const [slot, setSlot] = useState(job?.slot_start ? new Date(job.slot_start).toISOString().slice(0, 16) : "");
  const [sameAsShip, setSameAsShip] = useState(!!shipping && (!job?.site_address || job.site_address === shipping));
  const [address, setAddress] = useState(job?.site_address ?? shipping);
  const [picked, setPicked] = useState<Record<string, boolean>>(() => {
    const init: Record<string, boolean> = {};
    for (const it of job?.items ?? []) if (it.product_id) init[it.product_id] = true;
    return init;
  });
  const siteValue = sameAsShip ? shipping : address;

  const mut = useMutation<unknown, Error, { auto: boolean }>({
    // `auto` forces backend auto-assignment (no technician_id) regardless of the picker.
    mutationFn: ({ auto }) => {
      const items = lines.filter((l) => l.product_id && picked[l.product_id])
        .map((l) => ({ product_id: l.product_id, description: l.description, quantity: l.quantity }));
      const body = {
        ...(!auto && tech ? { technician_id: tech } : {}),
        slot_start: slot ? new Date(slot).toISOString() : new Date().toISOString(),
        site_address: siteValue.trim(),
        items,
      };
      return isReschedule ? api.installations.reschedule(job!.id, body) : api.orders.scheduleInstall(order.id, body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.order(order.id) });
      qc.invalidateQueries({ queryKey: ["installation", order.installation_job_id] });
      toast.success(isReschedule ? "Installation rescheduled" : "Installation scheduled");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });
  const submit = (auto: boolean) => {
    if (!Object.values(picked).some(Boolean)) { toast.error("Pick at least one product"); return; }
    mut.mutate({ auto });
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-md">
        <DialogHeader><DialogTitle>{isReschedule ? "Reschedule installation" : "Schedule installation"}</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Products</Label>
            {lines.map((l, i) => l.product_id && (
              <label key={i} className="flex items-center gap-2 text-sm">
                <Checkbox checked={!!picked[l.product_id]} onCheckedChange={(v) => setPicked((p) => ({ ...p, [l.product_id!]: !!v }))} />
                {l.description} <span className="text-muted-foreground">×{l.quantity}</span>
              </label>
            ))}
          </div>
          <div className="space-y-2"><Label>Technician</Label>
            <SearchSelect options={(techQ.data ?? []).map((t) => ({ value: t.id, label: `${t.full_name} · ${t.workload} active` }))}
              value={tech || null} onChange={setTech} placeholder="Select a technician" />
            <Button type="button" variant="outline" className="w-full" onClick={() => submit(true)} disabled={mut.isPending}>
              <Zap className="size-4" /> Auto-assign least-loaded technician
            </Button>
          </div>
          <div className="space-y-2"><Label>Slot</Label><Input type="datetime-local" value={slot} onChange={(e) => setSlot(e.target.value)} /></div>
          <div className="space-y-2"><Label>Site address</Label>
            {shipping && (
              <label className="flex items-center gap-2 text-sm text-muted-foreground">
                <Checkbox checked={sameAsShip} onCheckedChange={(v) => setSameAsShip(!!v)} /> Same as shipping address
              </label>
            )}
            <Textarea value={siteValue} readOnly={sameAsShip} disabled={sameAsShip}
              onChange={(e) => setAddress(e.target.value)} placeholder="Installation site" />
          </div>
        </div>
        <DialogFooter><Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => submit(false)} disabled={mut.isPending}>{isReschedule ? "Reschedule" : "Schedule"}</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

/** Once the order is locked/invoiced it can be handed to the service team. After
 *  transfer the original sales/finance handler is read-only and this shows who
 *  now owns it; otherwise it offers the transfer action. */
function TransferSection({ order, locked, readOnly }: { order: Order; locked: boolean; readOnly: boolean }) {
  const [open, setOpen] = useState(false);
  if (order.transferred) {
    return (
      <Section title="Service team">
        <Field label="Handled by" value={order.handled_by ?? order.assigned_service_manager_name} />
        <p className="mt-1 text-xs text-muted-foreground">Transferred to the service team — after-sales is handled there.</p>
      </Section>
    );
  }
  return (
    <Section title="Service transfer">
      <p className="text-sm text-muted-foreground">
        Hand this order to a service manager to coordinate delivery, installation and after-sales.
      </p>
      <Button className="mt-3" size="sm" disabled={!locked || readOnly} onClick={() => setOpen(true)}>
        <UserCog className="size-4" /> Transfer to Service Manager
      </Button>
      <TransferDialog order={order} open={open} onOpenChange={setOpen} />
    </Section>
  );
}

function TransferDialog({ order, open, onOpenChange }: { order: Order; open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: ["order-sms", order.id], queryFn: () => api.orders.serviceManagers(order.id), enabled: open });
  const assign = useMutation({
    mutationFn: (smId: string | null) => api.orders.assignServiceManager(order.id, smId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.order(order.id) }); toast.success("Transferred to service manager"); onOpenChange(false); },
    onError: (e) => toast.error((e as Error).message),
  });
  const managers = data ?? [];
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Transfer to service manager</DialogTitle></DialogHeader>
        <div className="space-y-3">
          <button type="button" onClick={() => assign.mutate(null)} disabled={assign.isPending}
            className="flex w-full items-center gap-3 rounded-xl border border-primary/40 bg-primary/5 px-4 py-3 text-left hover:bg-primary/10 disabled:opacity-60">
            <Zap className="size-4 shrink-0 text-primary" />
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-medium">Auto assign</span>
              <span className="block text-xs text-muted-foreground">Pick the least-loaded service manager</span>
            </span>
          </button>
          <div className="max-h-[45vh] overflow-y-auto rounded-xl border border-border">
            {managers.length === 0
              ? <p className="px-4 py-6 text-center text-sm text-muted-foreground">No service managers available.</p>
              : (
                <div className="divide-y divide-border/60">
                  {managers.map((s) => (
                    <button key={s.id} type="button" onClick={() => assign.mutate(s.id)} disabled={assign.isPending}
                      className="flex w-full items-center justify-between gap-3 px-4 py-2.5 text-left text-sm hover:bg-accent disabled:opacity-60">
                      <span className="font-medium">{s.full_name}</span>
                      <span className="text-xs text-muted-foreground">{s.workload} active</span>
                    </button>
                  ))}
                </div>
              )}
          </div>
        </div>
        <DialogFooter><Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

/** Customer support raises an escalation on an in-process order with a required note. */
function EscalateDialog({ orderId, open, onOpenChange }: { orderId: string; open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const [note, setNote] = useState("");
  const mut = useMutation({
    mutationFn: () => api.orders.escalate(orderId, note.trim()),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.order(orderId) }); toast.success("Order escalated"); setNote(""); onOpenChange(false); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Escalate order</DialogTitle></DialogHeader>
        <div className="space-y-2">
          <Label>Reason for escalation</Label>
          <Textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder="Describe the delay or issue that needs attention" />
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => note.trim() ? mut.mutate() : toast.error("A note is required")} disabled={mut.isPending}>Escalate</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

/** Assign (or auto-assign least-loaded) a logistics executive to run the delivery.
 *  Mirrors the service-manager TransferDialog picker. */
function AssignLogisticsDialog({ order, open, onOpenChange }: { order: Order; open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: ["order-logistics", order.id], queryFn: () => api.orders.logisticsExecutives(order.id), enabled: open });
  const assign = useMutation({
    mutationFn: (execId: string | null) => api.orders.assignLogisticsExecutive(order.id, execId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.order(order.id) }); toast.success("Logistics executive assigned"); onOpenChange(false); },
    onError: (e) => toast.error((e as Error).message),
  });
  const execs = data ?? [];
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Assign logistics executive</DialogTitle></DialogHeader>
        <div className="space-y-3">
          <button type="button" onClick={() => assign.mutate(null)} disabled={assign.isPending}
            className="flex w-full items-center gap-3 rounded-xl border border-primary/40 bg-primary/5 px-4 py-3 text-left hover:bg-primary/10 disabled:opacity-60">
            <Zap className="size-4 shrink-0 text-primary" />
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-medium">Auto-assign least-loaded</span>
              <span className="block text-xs text-muted-foreground">Pick the least-loaded logistics executive</span>
            </span>
          </button>
          <div className="max-h-[45vh] overflow-y-auto rounded-xl border border-border">
            {execs.length === 0
              ? <p className="px-4 py-6 text-center text-sm text-muted-foreground">No logistics executives available.</p>
              : (
                <div className="divide-y divide-border/60">
                  {execs.map((s) => (
                    <button key={s.id} type="button" onClick={() => assign.mutate(s.id)} disabled={assign.isPending}
                      className="flex w-full items-center justify-between gap-3 px-4 py-2.5 text-left text-sm hover:bg-accent disabled:opacity-60">
                      <span className="font-medium">{s.full_name}</span>
                      <span className="text-xs text-muted-foreground">{s.workload} active</span>
                    </button>
                  ))}
                </div>
              )}
          </div>
        </div>
        <DialogFooter><Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
