"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, Play, UserCog, Zap } from "lucide-react";
import Link from "next/link";
import { useState } from "react";
import { toast } from "sonner";

import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { SupportCase } from "@/lib/domain";
import { fmtDateTime } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function SupportCaseDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { data: c, isLoading } = useQuery({ queryKey: qk.supportCase(id), queryFn: () => api.supportCases.get(id) });
  const [resolveOpen, setResolveOpen] = useState(false);
  const [assignOpen, setAssignOpen] = useState(false);

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: qk.supportCase(id) });
    qc.invalidateQueries({ queryKey: ["support-cases"] });
  };
  const start = useMutation({
    mutationFn: () => api.supportCases.update(id, { status: "in_progress" }),
    onSuccess: () => { invalidate(); toast.success("Case in progress"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading || !c) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canManage = can(me?.role, "support_case:manage");

  return (
    <div>
      <DetailHeader backHref="/support-cases" title={c.case_number} subtitle={c.subject}
        pills={<StatusBadge status={c.status} />}
        actions={canManage && (
          <>
            {c.status === "open" && <Button onClick={() => start.mutate()} disabled={start.isPending}><Play className="size-4" /> Start working</Button>}
            {c.status !== "resolved" && <Button variant="outline" onClick={() => setResolveOpen(true)}><Check className="size-4" /> Resolve</Button>}
            <Button variant="outline" onClick={() => setAssignOpen(true)}><UserCog className="size-4" /> Reassign</Button>
          </>
        )} />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Case">
            <Field label="Subject" value={c.subject} />
            <Field label="Details" value={<span className="whitespace-pre-wrap">{c.details}</span>} />
            {c.ref_order_id && (
              <Field label="Referenced order" value={<Link href={`/orders/${c.ref_order_id}`} className="text-primary hover:underline">View order</Link>} />
            )}
          </Section>

          {c.resolution_note && (
            <Section title="Resolution">
              <p className="whitespace-pre-wrap text-sm text-muted-foreground">{c.resolution_note}</p>
            </Section>
          )}
        </div>

        <div className="space-y-5">
          <Section title="Customer">
            <Field label="Name" value={c.display_customer_name} />
            <Field label="Phone" value={c.customer_phone} />
          </Section>

          <Section title="Assignment">
            <Field label="Assigned to" value={c.assigned_to_name ?? "Unassigned"} />
            <Field label="Franchise" value={c.franchise_name} />
            <Field label="Created" value={fmtDateTime(c.created_at)} />
          </Section>
        </div>
      </div>

      <ResolveDialog caseId={id} open={resolveOpen} onOpenChange={setResolveOpen} onDone={invalidate} />
      <AssignDialog supportCase={c} open={assignOpen} onOpenChange={setAssignOpen} onDone={invalidate} />
    </div>
  );
}

function ResolveDialog({ caseId, open, onOpenChange, onDone }: { caseId: string; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  const [note, setNote] = useState("");
  const mut = useMutation({
    mutationFn: () => api.supportCases.update(caseId, { status: "resolved", resolution_note: note.trim() || null }),
    onSuccess: () => { toast.success("Case resolved"); setNote(""); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Resolve case</DialogTitle></DialogHeader>
        <div className="space-y-2">
          <Label>Resolution note (optional)</Label>
          <Textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder="How was this resolved?" />
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => mut.mutate()} disabled={mut.isPending}>Resolve</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function AssignDialog({ supportCase, open, onOpenChange, onDone }: { supportCase: SupportCase; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  const { data } = useQuery({
    queryKey: ["support-case-support", supportCase.franchise_id],
    queryFn: () => api.supportCases.customerSupport(supportCase.franchise_id),
    enabled: open,
  });
  const assign = useMutation({
    mutationFn: (execId: string | null) => api.supportCases.assign(supportCase.id, execId),
    onSuccess: () => { toast.success("Case reassigned"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  const execs = data ?? [];
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Reassign case</DialogTitle></DialogHeader>
        <div className="space-y-3">
          <button type="button" onClick={() => assign.mutate(null)} disabled={assign.isPending}
            className="flex w-full items-center gap-3 rounded-xl border border-primary/40 bg-primary/5 px-4 py-3 text-left hover:bg-primary/10 disabled:opacity-60">
            <Zap className="size-4 shrink-0 text-primary" />
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-medium">Auto-assign least-loaded</span>
              <span className="block text-xs text-muted-foreground">Pick the least-loaded agent</span>
            </span>
          </button>
          <div className="max-h-[45vh] overflow-y-auto rounded-xl border border-border">
            {execs.length === 0
              ? <p className="px-4 py-6 text-center text-sm text-muted-foreground">No customer-support agents available.</p>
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
