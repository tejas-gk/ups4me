"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, ShieldCheck, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { EmptyState } from "@/components/common/EmptyState";
import { PageHeader } from "@/components/common/PageHeader";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import type { WarrantyExtensionRequest } from "@/lib/domain";
import { money } from "@/lib/format";
import { qk } from "@/lib/query/keys";

export function WarrantyApprovals() {
  const { data, isLoading } = useQuery({ queryKey: qk.warrantyExtensions("pending"), queryFn: () => api.warranties.extensions("pending") });
  const rows = data ?? [];

  return (
    <div>
      <PageHeader title="Warranty approvals" description="Extended-warranty requests awaiting a decision." />
      {isLoading ? (
        <Skeleton className="h-40 w-full rounded-2xl" />
      ) : rows.length === 0 ? (
        <EmptyState icon={ShieldCheck} title="Nothing to review" description="Extension requests will appear here." />
      ) : (
        <div className="grid gap-4 md:grid-cols-2">
          {rows.map((r) => <RequestCard key={r.id} request={r} />)}
        </div>
      )}
    </div>
  );
}

function RequestCard({ request }: { request: WarrantyExtensionRequest }) {
  const [approveOpen, setApproveOpen] = useState(false);
  const [rejectOpen, setRejectOpen] = useState(false);
  return (
    <Card className="gap-4 shadow-card">
      <div>
        <p className="font-semibold">{request.customer_name ?? "Customer"}</p>
        <p className="mt-1 text-sm text-muted-foreground">{request.product_names.join(", ") || "—"}</p>
      </div>
      {request.total_months != null ? (
        <p className="text-sm">Requested coverage: <span className="font-medium">{request.total_months} mo</span></p>
      ) : (
        <div className="space-y-1 text-sm">
          {request.lines.map((l, i) => (
            <div key={l.warranty_id} className="flex items-center justify-between gap-3">
              <span className="text-muted-foreground truncate">{request.product_names[i] ?? `Warranty ${i + 1}`}</span>
              <span className="font-medium whitespace-nowrap">+{l.extra_months} mo · {money(l.cost)}</span>
            </div>
          ))}
          {request.proposed_amount != null && (
            <div className="mt-1 flex items-center justify-between gap-3 border-t border-border pt-1">
              <span className="text-muted-foreground">Proposed amount</span>
              <span className="font-semibold">{money(request.proposed_amount)}</span>
            </div>
          )}
        </div>
      )}
      {request.note && <p className="rounded-xl bg-muted/40 p-3 text-sm text-muted-foreground">{request.note}</p>}
      <div className="flex gap-2">
        <Button size="sm" onClick={() => setApproveOpen(true)}><Check className="size-4" /> Approve</Button>
        <Button size="sm" variant="ghost" onClick={() => setRejectOpen(true)}><X className="size-4" /> Reject</Button>
      </div>
      <ApproveDialog request={request} open={approveOpen} onOpenChange={setApproveOpen} />
      <RejectDialog request={request} open={rejectOpen} onOpenChange={setRejectOpen} />
    </Card>
  );
}

function ApproveDialog({ request, open, onOpenChange }: { request: WarrantyExtensionRequest; open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const [amount, setAmount] = useState(request.proposed_amount != null ? String(request.proposed_amount) : "");
  const mut = useMutation({
    mutationFn: () => api.warranties.decideExtension(request.id, { approve: true, ...(amount.trim() ? { amount: Number(amount) } : {}) }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["warranty-extensions"] }); toast.success("Extension approved"); onOpenChange(false); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-sm">
        <DialogHeader><DialogTitle>Approve extension</DialogTitle></DialogHeader>
        <div className="space-y-2">
          <Label>Warranty invoice amount (optional)</Label>
          <Input type="number" value={amount} onChange={(e) => setAmount(e.target.value)} placeholder="Leave blank for no charge" />
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => mut.mutate()} disabled={mut.isPending}>Approve</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function RejectDialog({ request, open, onOpenChange }: { request: WarrantyExtensionRequest; open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const [note, setNote] = useState("");
  const mut = useMutation({
    mutationFn: () => api.warranties.decideExtension(request.id, { approve: false, ...(note.trim() ? { note: note.trim() } : {}) }),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["warranty-extensions"] }); toast.success("Extension rejected"); onOpenChange(false); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-sm">
        <DialogHeader><DialogTitle>Reject extension</DialogTitle></DialogHeader>
        <div className="space-y-2">
          <Label>Reason</Label>
          <Textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder="Explain why this request is declined" />
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => mut.mutate()} disabled={mut.isPending}>Reject</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
