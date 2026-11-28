"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Ban, Check, Pencil, ShoppingCart, UserCog, X, Zap } from "lucide-react";
import Link from "next/link";
import { useState } from "react";
import { toast } from "sonner";

import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { PdfActions } from "@/components/common/PdfActions";
import { ProofsViewer } from "@/components/common/ProofsViewer";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { PurchaseOrder, WorkloadBrief } from "@/lib/domain";
import { fmtDate, money, num } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

import { PoStatusBadge } from "./PoStatusBadge";

export function ProcurementDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { data: po, isLoading } = useQuery({ queryKey: qk.purchaseOrder(id), queryFn: () => api.procurement.get(id) });
  const [orderOpen, setOrderOpen] = useState(false);
  const [assignOpen, setAssignOpen] = useState(false);

  const invalidate = () => { qc.invalidateQueries({ queryKey: qk.purchaseOrder(id) }); qc.invalidateQueries({ queryKey: ["procurement"] }); };
  const approve = useMutation({ mutationFn: () => api.procurement.approve(id), onSuccess: () => { invalidate(); toast.success("Approved"); }, onError: (e) => toast.error((e as Error).message) });
  const reject = useMutation({ mutationFn: () => api.procurement.reject(id), onSuccess: () => { invalidate(); toast.success("Rejected"); }, onError: (e) => toast.error((e as Error).message) });
  const cancel = useMutation({ mutationFn: () => api.procurement.cancel(id), onSuccess: () => { invalidate(); toast.success("Cancelled"); }, onError: (e) => toast.error((e as Error).message) });

  if (isLoading || !po) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canApprove = can(me?.role, "procurement:approve");
  const canFulfill = can(me?.role, "procurement:fulfill");
  // The raiser amends/withdraws their own PO; HO/finance may also correct one
  // before approving it.
  const canEdit = can(me?.role, "procurement:raise") || canApprove;
  const hasDoc = ["approved", "ordered", "partially_received", "received"].includes(po.status);
  // With the vendor / an executive: obtain is open until every line is received.
  const inObtain = po.status === "ordered" || po.status === "partially_received";
  const showObtain = inObtain || po.status === "received";

  return (
    <div>
      <DetailHeader backHref="/procurement" title={po.po_number} subtitle={po.vendor?.name ?? undefined}
        pills={<PoStatusBadge status={po.status} />}
        actions={
          <>
            {po.status === "requested" && canApprove && <>
              <Button onClick={() => approve.mutate()} disabled={approve.isPending}><Check className="size-4" /> Approve</Button>
              <Button variant="ghost" onClick={() => reject.mutate()} disabled={reject.isPending}><X className="size-4" /> Reject</Button>
            </>}
            {/* Edit + cancel exist only BEFORE approval — once approved the PO is
                a financial commitment and the server freezes it. */}
            {po.status === "requested" && canEdit && <>
              <Button variant="outline" asChild><Link href={`/procurement/${id}/edit`}><Pencil className="size-4" /> Edit</Link></Button>
              <Button variant="ghost" onClick={() => cancel.mutate()} disabled={cancel.isPending}><Ban className="size-4" /> Cancel</Button>
            </>}
            {po.status === "approved" && canFulfill &&
              <Button onClick={() => setOrderOpen(true)}><ShoppingCart className="size-4" /> Place order</Button>}
            {inObtain && canFulfill &&
              <Button variant={po.assigned_executive_id ? "outline" : "default"} onClick={() => setAssignOpen(true)}>
                <UserCog className="size-4" /> {po.assigned_executive_id ? "Reassign executive" : "Assign executive"}
              </Button>}
            {hasDoc && <PdfActions loadPdf={() => api.procurement.pdf(id)} loadLink={() => api.procurement.link(id)} />}
          </>
        } />

      {showObtain && (
        <div className="mb-5 flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted-foreground">
          <span>Obtain executive: <span className="font-medium text-foreground">{po.assigned_executive_name ?? "Unassigned"}</span></span>
          <span>
            Progress: {po.status === "received"
              ? "stock received into inventory"
              : po.status === "partially_received"
                ? `part received — ${po.lines.reduce((s, l) => s + l.received_qty, 0)} of ${po.lines.reduce((s, l) => s + l.quantity, 0)} units in`
              : po.assigned_executive_id
                ? "assigned — awaiting on-site receipt in the mobile app"
                : "awaiting executive assignment"}
          </span>
        </div>
      )}

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Line items">
            <div className="overflow-x-auto">
              <table className="w-full min-w-[520px] text-sm">
                <thead className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                  <tr className="border-b border-border">
                    <th className="py-2 text-left">Product</th><th className="py-2 text-right">Qty</th>
                    {showObtain && <th className="py-2 text-right">Received</th>}
                    <th className="py-2 text-right">Rate (excl. GST)</th><th className="py-2 text-right">GST %</th>
                    <th className="py-2 text-right">Taxable</th>
                  </tr>
                </thead>
                <tbody>
                  {po.lines.map((l, i) => (
                    <tr key={i} className="border-b border-border/60 last:border-0">
                      <td className="py-2.5 font-medium">{l.description}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.quantity}</td>
                      {showObtain && (
                        <td className={`py-2.5 text-right tabular-nums ${l.received_qty >= l.quantity ? "text-emerald-600 dark:text-emerald-400" : l.received_qty > 0 ? "text-amber-700 dark:text-amber-400" : "text-muted-foreground"}`}>
                          {l.received_qty} / {l.quantity}
                        </td>
                      )}
                      <td className="py-2.5 text-right tabular-nums">{money(l.unit_cost)}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.gst_percent == null ? "—" : `${l.gst_percent}%`}</td>
                      <td className="py-2.5 text-right font-medium tabular-nums">{money(l.line_total)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            {(() => {
              const gst = po.lines.reduce((s, l) => s + num(l.line_total) * (num(l.gst_percent) / 100), 0);
              return (
                <div className="mt-4 flex flex-col items-end gap-1 text-sm">
                  <div className="flex justify-end gap-8"><span className="text-muted-foreground">Subtotal (excl. GST)</span><span className="w-32 text-right tabular-nums">{money(po.total_amount)}</span></div>
                  <div className="flex justify-end gap-8"><span className="text-muted-foreground">GST</span><span className="w-32 text-right tabular-nums">{money(gst)}</span></div>
                  <div className="flex justify-end gap-8 text-base font-bold"><span>Grand total</span><span className="w-32 text-right tabular-nums">{money(num(po.total_amount) + gst)}</span></div>
                </div>
              );
            })()}
          </Section>
          {(po.status === "received" || po.status === "partially_received") && (
            <Section title="Proofs & acknowledgements">
              <ProofsViewer
                queryKey={["po-media", po.id]}
                list={() => api.procurement.media(po.id)}
                blob={(m) => api.procurement.mediaBlob(po.id, m)}
                emptyText="No receipt proofs captured."
              />
            </Section>
          )}
        </div>
        <div className="space-y-5">
          <Section title="Summary">
            <Field label="Vendor" value={po.vendor?.name ?? "—"} />
            {showObtain &&
              <Field label="Obtain executive" value={po.assigned_executive_name ?? "Unassigned"} />}
            {po.warehouse && <Field label="Warehouse" value={`${po.warehouse.name} (${po.warehouse.code})`} />}
            {po.source_address && <Field label="Source" value={po.source_address} />}
            {po.delivery_address && <Field label="Delivery" value={po.delivery_address} />}
            <Field label="Expected delivery" value={po.expected_delivery_on ? fmtDate(po.expected_delivery_on) : "—"} />
            <Field label="Created" value={fmtDate(po.created_at)} />
            {po.received_at && <Field label="Received" value={fmtDate(po.received_at)} />}
            {po.notes && <Field label="Notes" value={po.notes} />}
          </Section>
        </div>
      </div>

      <PlaceOrderDialog po={po} open={orderOpen} onOpenChange={setOrderOpen} onDone={invalidate} />
      <AssignExecutiveDialog po={po} open={assignOpen} onOpenChange={setAssignOpen} onDone={invalidate} />
    </div>
  );
}

/** Manager assigns a warehouse executive to physically obtain the ordered stock.
 *  The executive completes the obtain step (label/product photos, serials and the
 *  receiver signature) in the mobile app. Mirrors the OrderDetail transfer picker. */
function AssignExecutiveDialog({ po, open, onOpenChange, onDone }: { po: PurchaseOrder; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: ["procurement-warehouse-execs"], queryFn: () => api.procurement.warehouseExecutives(), enabled: open });
  const assign = useMutation({
    mutationFn: (execId: string | null) => api.procurement.assignExecutive(po.id, execId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.purchaseOrder(po.id) }); toast.success("Executive assigned"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  const execs: WorkloadBrief[] = data ?? [];
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Assign obtain executive</DialogTitle></DialogHeader>
        <p className="-mt-2 text-xs text-muted-foreground">The executive receives the stock on site (photos, serials, signature) in the mobile app.</p>
        <div className="space-y-3">
          <button type="button" onClick={() => assign.mutate(null)} disabled={assign.isPending}
            className="flex w-full items-center gap-3 rounded-xl border border-primary/40 bg-primary/5 px-4 py-3 text-left hover:bg-primary/10 disabled:opacity-60">
            <Zap className="size-4 shrink-0 text-primary" />
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-medium">Auto-assign least-loaded</span>
              <span className="block text-xs text-muted-foreground">Pick the warehouse executive with the fewest open jobs</span>
            </span>
          </button>
          <div className="max-h-[45vh] overflow-y-auto rounded-xl border border-border">
            {execs.length === 0
              ? <p className="px-4 py-6 text-center text-sm text-muted-foreground">No warehouse executives available.</p>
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

function PlaceOrderDialog({ po, open, onOpenChange, onDone }: { po: PurchaseOrder; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  // Prefilled with the date captured at creation; the manager can adjust it here.
  const [expected, setExpected] = useState(po.expected_delivery_on ?? "");
  const mut = useMutation({
    mutationFn: () => api.procurement.order(po.id, expected || null),
    onSuccess: () => { toast.success("Order placed"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  const hasVendor = !!po.vendor;
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-sm">
        <DialogHeader><DialogTitle>Place order</DialogTitle></DialogHeader>
        <div className="space-y-2">
          <Label>Vendor</Label>
          {/* Vendor is fixed at PO creation and cannot be changed here. */}
          <div className="rounded-xl border border-border bg-muted/40 px-3.5 py-2.5 text-sm font-medium">
            {po.vendor?.name ?? "No vendor set"}
          </div>
          <p className="text-xs text-muted-foreground">
            {hasVendor
              ? "The vendor was chosen when this purchase order was created and can't be changed."
              : "This purchase order has no vendor. Recreate it with a vendor to place the order."}
          </p>
        </div>
        <div className="space-y-2">
          <Label htmlFor="po-expected">Expected delivery date <span className="text-muted-foreground">(optional)</span></Label>
          <Input id="po-expected" type="date" value={expected} onChange={(e) => setExpected(e.target.value)} />
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => mut.mutate()} disabled={mut.isPending || !hasVendor}>Place order</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
