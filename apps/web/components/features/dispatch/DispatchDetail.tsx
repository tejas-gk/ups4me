"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Ban, PackageCheck, Pencil, UserCog, Zap } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { PdfActions } from "@/components/common/PdfActions";
import { ProofsViewer } from "@/components/common/ProofsViewer";
import { StatusBadge } from "@/components/common/StatusBadge";
import { DispatchCreateDialog } from "@/components/features/dispatch/DispatchCreateDialog";
import { DispatchProductsBox } from "@/components/features/dispatch/DispatchProductsBox";
import { ProductsSummary } from "@/components/features/dispatch/ProductsSummary";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { WorkloadBrief } from "@/lib/domain";
import { fmtDate, fmtDateTime } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";

export function DispatchDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { data: d, isLoading } = useQuery({ queryKey: qk.dispatch(id), queryFn: () => api.dispatch.get(id) });
  const warehouse = isHoRole(me?.role) || me?.role === "warehouse_manager";
  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: api.franchises.list, enabled: warehouse });
  const [assignShipOpen, setAssignShipOpen] = useState(false);
  const [editOpen, setEditOpen] = useState(false);
  const [assignReceiveOpen, setAssignReceiveOpen] = useState(false);

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: qk.dispatch(id) });
    qc.invalidateQueries({ queryKey: qk.dispatchItems(id) });
    qc.invalidateQueries({ queryKey: ["dispatches"] });
  };
  const fulfil = useMutation({ mutationFn: () => api.dispatch.fulfill(id, { auto: true }), onSuccess: () => { invalidate(); toast.success("Fulfilled — stock reserved"); }, onError: (e) => toast.error((e as Error).message) });
  const cancel = useMutation({ mutationFn: () => api.dispatch.cancel(id), onSuccess: () => { invalidate(); toast.success("Cancelled"); }, onError: (e) => toast.error((e as Error).message) });

  if (isLoading || !d) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canManage = can(me?.role, "dispatch:manage");
  const canReceive = can(me?.role, "dispatch:receive");
  // Edit + cancel live BEFORE approval. A direct (warehouse-initiated) dispatch
  // is born approved and never passes an approval step, so it stays cancellable
  // until it ships — the server applies the same rule.
  const canEditRequest = (canManage || can(me?.role, "dispatch:request")) && d.status === "requested";
  const canCancel = (canManage || can(me?.role, "dispatch:request")) &&
    (d.status === "requested" || (d.direct && d.status === "approved"));
  const franchiseName = franchisesQ.data?.items.find((fr) => fr.id === d.franchise_id)?.name;
  const hasDoc = d.status !== "requested" && d.status !== "cancelled";

  return (
    <div>
      <DetailHeader backHref="/dispatch" title={d.dispatch_number}
        subtitle={[warehouse ? franchiseName : undefined, d.warehouse ? `from ${d.warehouse.name}` : undefined].filter(Boolean).join(" · ") || undefined}
        pills={<StatusBadge status={d.status} />}
        actions={
          <>
            {canManage && d.status === "requested" &&
              <Button onClick={() => fulfil.mutate()} disabled={fulfil.isPending}><PackageCheck className="size-4" /> Fulfil</Button>}
            {canEditRequest &&
              <Button variant="outline" onClick={() => setEditOpen(true)}><Pencil className="size-4" /> Edit</Button>}
            {canManage && d.status === "approved" &&
              <Button variant={d.assigned_executive_id ? "outline" : "default"} onClick={() => setAssignShipOpen(true)}>
                <UserCog className="size-4" /> {d.assigned_executive_id ? "Reassign executive" : "Assign executive"}
              </Button>}
            {canCancel &&
              <Button variant="ghost" onClick={() => cancel.mutate()} disabled={cancel.isPending}><Ban className="size-4" /> Cancel</Button>}
            {canReceive && (d.status === "dispatched" || d.status === "approved") &&
              <Button variant={d.receive_executive_id ? "outline" : "default"} onClick={() => setAssignReceiveOpen(true)}>
                <UserCog className="size-4" /> {d.receive_executive_id ? "Reassign receiver" : "Assign receiver"}
              </Button>}
            {hasDoc && <PdfActions loadPdf={() => api.dispatch.pdf(id)} loadLink={() => api.dispatch.link(id)} />}
          </>
        } />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Line items">
            <div className="overflow-x-auto">
              <table className="w-full min-w-[420px] text-sm">
                <thead className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                  <tr className="border-b border-border">
                    <th className="py-2 text-left">Product</th>
                    <th className="py-2 text-right">Fulfilled / Requested</th>
                  </tr>
                </thead>
                <tbody>
                  {d.lines.map((l, i) => (
                    <tr key={i} className="border-b border-border/60 last:border-0">
                      <td className="py-2.5 font-medium">{l.product_name}</td>
                      <td className="py-2.5 text-right tabular-nums">{l.fulfilled_qty} / {l.requested_qty}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </Section>
          {d.status === "requested" && canManage && (
            <DispatchProductsBox id={id} canEdit={canManage} />
          )}
          {d.status !== "requested" && (
            <Section title="Products summary">
              <ProductsSummary dispatchId={id} />
            </Section>
          )}
          {d.status !== "requested" && (
            <Section title="Proofs & acknowledgements">
              <ProofsViewer
                queryKey={["dispatch-media", d.id]}
                list={() => api.dispatch.media(d.id)}
                blob={(m) => api.dispatch.mediaBlob(d.id, m)}
                emptyText="No dispatch proofs yet."
              />
            </Section>
          )}
        </div>
        <div className="space-y-5">
          <Section title="Summary">
            {warehouse && <Field label="Franchise" value={franchiseName ?? "—"} />}
            {d.assigned_executive_name && <Field label="Dispatch executive" value={d.assigned_executive_name} />}
            {d.receive_executive_name && <Field label="Receive executive" value={d.receive_executive_name} />}
            {d.courier_name && <Field label="Courier" value={d.courier_name} />}
            {d.transporter_name && <Field label="Transporter" value={d.transporter_name} />}
            {d.transport_number && <Field label="Transport #" value={d.transport_number} />}
            {d.expected_delivery && <Field label="Expected" value={fmtDate(d.expected_delivery)} />}
            {d.dispatched_at && <Field label="Dispatched" value={fmtDateTime(d.dispatched_at)} />}
            {d.received_at && <Field label="Received" value={fmtDateTime(d.received_at)} />}
            {d.received_by && <Field label="Received by" value={d.received_by} />}
            <Field label="Created" value={fmtDate(d.created_at)} />
          </Section>
        </div>
      </div>

      <AssignExecutiveDialog
        title="Assign dispatch executive"
        subtitle="The executive marks it dispatched (courier, transport, cargo photos) in the mobile app."
        emptyText="No warehouse executives available."
        queryKey={["dispatch-warehouse-execs"]}
        open={assignShipOpen} onOpenChange={setAssignShipOpen}
        fetchExecutives={() => api.dispatch.warehouseExecutives()}
        assign={(execId) => api.dispatch.assignExecutive(id, execId)}
        invalidateKey={qk.dispatch(id)} onDone={invalidate} />
      <AssignExecutiveDialog
        title="Assign receive executive"
        subtitle="The executive confirms receipt (POD photos, signature) in the mobile app."
        emptyText="No franchise executives available."
        queryKey={["dispatch-franchise-execs", id]}
        open={assignReceiveOpen} onOpenChange={setAssignReceiveOpen}
        fetchExecutives={() => api.dispatch.franchiseExecutives(id)}
        assign={(execId) => api.dispatch.assignReceiveExecutive(id, execId)}
        invalidateKey={qk.dispatch(id)} onDone={invalidate} />
      <DispatchCreateDialog open={editOpen} onOpenChange={setEditOpen} editId={id} />
    </div>
  );
}

/** Generic executive-assignment picker (warehouse ship side or franchise receive
 *  side). The manager assigns; the executive performs the physical step in the
 *  mobile app. Mirrors the OrderDetail transfer picker: an auto-assign tile plus a
 *  scrollable list of WorkloadBrief. */
function AssignExecutiveDialog({
  title, subtitle, emptyText, queryKey, open, onOpenChange, fetchExecutives, assign, invalidateKey, onDone,
}: {
  title: string;
  subtitle: string;
  emptyText: string;
  queryKey: readonly unknown[];
  open: boolean;
  onOpenChange: (v: boolean) => void;
  fetchExecutives: () => Promise<WorkloadBrief[]>;
  assign: (execId: string | null) => Promise<unknown>;
  invalidateKey: readonly unknown[];
  onDone: () => void;
}) {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey, queryFn: fetchExecutives, enabled: open });
  const mut = useMutation({
    mutationFn: (execId: string | null) => assign(execId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: invalidateKey }); toast.success("Executive assigned"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  const execs: WorkloadBrief[] = data ?? [];
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>{title}</DialogTitle></DialogHeader>
        <p className="-mt-2 text-xs text-muted-foreground">{subtitle}</p>
        <div className="space-y-3">
          <button type="button" onClick={() => mut.mutate(null)} disabled={mut.isPending}
            className="flex w-full items-center gap-3 rounded-xl border border-primary/40 bg-primary/5 px-4 py-3 text-left hover:bg-primary/10 disabled:opacity-60">
            <Zap className="size-4 shrink-0 text-primary" />
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-medium">Auto-assign least-loaded</span>
              <span className="block text-xs text-muted-foreground">Pick the executive with the fewest open jobs</span>
            </span>
          </button>
          <div className="max-h-[45vh] overflow-y-auto rounded-xl border border-border">
            {execs.length === 0
              ? <p className="px-4 py-6 text-center text-sm text-muted-foreground">{emptyText}</p>
              : (
                <div className="divide-y divide-border/60">
                  {execs.map((s) => (
                    <button key={s.id} type="button" onClick={() => mut.mutate(s.id)} disabled={mut.isPending}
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
