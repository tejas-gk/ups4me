"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { BadgeCheck, Plus, RotateCcw, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { fmtDate, humanize, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function AmcDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const [visitOpen, setVisitOpen] = useState(false);
  const [cancelOpen, setCancelOpen] = useState(false);
  const { data: c, isLoading } = useQuery({ queryKey: qk.amcContract(id), queryFn: () => api.amc.get(id) });

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: qk.amcContract(id) });
    qc.invalidateQueries({ queryKey: ["amc"] });
    qc.invalidateQueries({ queryKey: qk.amcSummary });
  };
  const renew = useMutation({ mutationFn: () => api.amc.renew(id, {}), onSuccess: () => { invalidate(); toast.success("Contract renewed"); }, onError: (e) => toast.error((e as Error).message) });
  const markPaid = useMutation({ mutationFn: () => api.amc.markPaid(id), onSuccess: () => { invalidate(); toast.success("Marked as paid"); }, onError: (e) => toast.error((e as Error).message) });

  if (isLoading || !c) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canManage = can(me?.role, "amc:manage");
  const canSell = can(me?.role, "amc:sell");
  const live = c.status === "active";
  // A paid AMC is cancelled only by HO / Finance, who record the refund (UAT E2).
  const canCancel = c.payment_completed
    ? ["admin", "ho_executive", "finance"].includes(me?.role ?? "")
    : canManage;

  return (
    <div>
      <DetailHeader backHref="/amc" title={c.contract_number} subtitle={c.customer_name ?? undefined}
        pills={<StatusBadge status={c.status} />}
        actions={
          <>
            {!c.payment_completed && canSell && <Button variant="outline" onClick={() => markPaid.mutate()} disabled={markPaid.isPending}><BadgeCheck className="size-4" /> Mark paid</Button>}
            {canManage && <Button onClick={() => setVisitOpen(true)}><Plus className="size-4" /> Log visit</Button>}
            {canManage && <Button variant="outline" onClick={() => renew.mutate()} disabled={renew.isPending}><RotateCcw className="size-4" /> Renew</Button>}
            {canCancel && live && <Button variant="ghost" onClick={() => setCancelOpen(true)}><X className="size-4" /> Cancel</Button>}
          </>
        } />
      {c.payment_completed
        ? <PaidCancelDialog id={id} amount={Number(c.amount)} number={c.contract_number} open={cancelOpen} onOpenChange={setCancelOpen} onDone={invalidate} />
        : <ConfirmDialog
        open={cancelOpen}
        onOpenChange={setCancelOpen}
        title={`Cancel ${c.contract_number}?`}
        description="The AMC contract will be cancelled and no further visits can be logged against it. This cannot be undone."
        confirmLabel="Cancel contract"
        destructive
        onConfirm={async () => { await api.amc.cancel(id); invalidate(); toast.success("Contract cancelled"); }}
      />}

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Service history">
            {c.visits.length === 0
              ? <p className="text-sm text-muted-foreground">No visits logged yet.</p>
              : c.visits.map((v) => (
                <div key={v.id} className="border-b border-border py-3 last:border-0">
                  <p className="text-sm font-medium">{fmtDate(v.visited_on)}</p>
                  {v.summary && <p className="mt-0.5 text-sm text-muted-foreground">{v.summary}</p>}
                </div>
              ))}
          </Section>
        </div>

        <div className="space-y-5">
          <Section title="Coverage">
            <Field label="Plan" value={c.plan?.name ?? c.product_name ?? "—"} />
            <Field label="Term" value={`${c.months} months`} />
            <Field label="Amount" value={money(c.amount)} />
            <Field label="Payment" value={c.payment_completed ? "Completed" : "Pending"} />
            <Field label="Visits used" value={`${c.visits_used} of ${c.visits_included}`} />
            <Field label="Visits remaining" value={c.visits_remaining} />
            {c.product_name && <Field label="Product" value={c.product_name} />}
            {c.ups4me_serial && <Field label="Serial" value={c.ups4me_serial} />}
            <Field label="Start" value={fmtDate(c.start_date)} />
            <Field label="End" value={fmtDate(c.end_date)} />
          </Section>
          {c.status === "cancelled" && c.cancellation && (
            <Section title="Cancellation">
              <Field label="Reason" value={c.cancellation.reason ?? "—"} />
              {c.cancellation.refund && <Field label="Refund"
                value={c.cancellation.refund === "none" ? "No refund"
                  : `${humanize(c.cancellation.refund)} · ${money(c.cancellation.refund_amount)}`} />}
              <Field label="Cancelled by" value={c.cancellation.cancelled_by ?? "—"} />
              {c.cancellation.cancelled_at && <Field label="Cancelled on" value={fmtDate(c.cancellation.cancelled_at)} />}
            </Section>
          )}
        </div>
      </div>

      <LogVisitDialog id={id} open={visitOpen} onOpenChange={setVisitOpen} onDone={invalidate} />
    </div>
  );
}

function LogVisitDialog({ id, open, onOpenChange, onDone }: { id: string; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  const [date, setDate] = useState(new Date().toISOString().slice(0, 10));
  const [summary, setSummary] = useState("");
  const mut = useMutation({
    mutationFn: () => api.amc.logVisit(id, { visited_on: date, summary: summary.trim() || null }),
    onSuccess: () => { toast.success("Visit logged"); setSummary(""); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Log visit</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Visited on</Label><Input type="date" value={date} onChange={(e) => setDate(e.target.value)} /></div>
          <div className="space-y-2"><Label>Summary</Label><Textarea value={summary} onChange={(e) => setSummary(e.target.value)} placeholder="Work carried out" /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => date ? mut.mutate() : toast.error("Pick a date")} disabled={mut.isPending}>Log visit</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

/** Cancelling a PAID AMC: reason + refund decision are mandatory and recorded. */
function PaidCancelDialog({ id, amount, number, open, onOpenChange, onDone }: {
  id: string; amount: number; number: string; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void;
}) {
  const [reason, setReason] = useState("");
  const [refund, setRefund] = useState<"full" | "partial" | "none">("none");
  const [partial, setPartial] = useState("");
  const mut = useMutation({
    mutationFn: () => api.amc.cancel(id, {
      reason: reason.trim(),
      refund,
      refund_amount: refund === "partial" ? Number(partial) : null,
    }),
    onSuccess: () => { toast.success("Contract cancelled"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  const submit = () => {
    if (!reason.trim()) return toast.error("Give a reason for cancelling");
    if (refund === "partial") {
      const n = Number(partial);
      if (!(n > 0 && n < amount)) return toast.error("Partial refund must be more than 0 and less than the AMC amount");
    }
    mut.mutate();
  };
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Cancel {number}?</DialogTitle></DialogHeader>
        <p className="text-sm text-muted-foreground">
          This AMC is already paid ({money(amount)}). Record why it is cancelled and what is refunded. This cannot be undone.
        </p>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Reason</Label>
            <Textarea value={reason} onChange={(e) => setReason(e.target.value)} placeholder="Why the contract is cancelled" /></div>
          <div className="space-y-2"><Label>Refund</Label>
            <div className="grid grid-cols-3 gap-2">
              {(["none", "partial", "full"] as const).map((r) => (
                <Button key={r} type="button" variant={refund === r ? "default" : "outline"} size="sm" onClick={() => setRefund(r)}>
                  {r === "none" ? "No refund" : r === "full" ? `Full (${money(amount)})` : "Partial"}
                </Button>
              ))}
            </div>
          </div>
          {refund === "partial" && (
            <div className="space-y-2"><Label>Refund amount (₹)</Label>
              <Input inputMode="decimal" value={partial} onChange={(e) => setPartial(e.target.value.replace(/[^0-9.]/g, ""))} placeholder="Amount refunded" /></div>
          )}
          {refund === "full" && <p className="text-xs text-muted-foreground">A full refund also cancels the AMC invoice.</p>}
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Keep contract</Button>
          <Button variant="destructive" onClick={submit} disabled={mut.isPending}>Cancel contract</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
