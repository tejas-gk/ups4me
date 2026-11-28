"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, UserCog, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { ActivityDialog } from "@/components/common/ActivityDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { PdfActions } from "@/components/common/PdfActions";
import { ProofsViewer } from "@/components/common/ProofsViewer";
import { SearchSelect } from "@/components/common/SearchSelect";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { ServiceRequest, SparePartRequest } from "@/lib/domain";
import { fmtDateTime, humanize, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, canAssignServiceTechnician } from "@/lib/rbac";
import { cn } from "@/lib/utils";

// Local shapes for the service report + checklist. The endpoints type these as
// `unknown`, so we mirror the backend response schemas here
// (app/schemas/service_report.py — ServiceReportOut/ServiceReportItemOut/ServiceChecklistItemOut).
interface ServiceReportItem {
  id: string;
  product_id: string | null;
  description: string;
  note: string | null;
  readings: Record<string, unknown>;
}
interface ServiceReport {
  id: string;
  issue_summary: string | null;
  fix_summary: string | null;
  remarks: string | null;
  commissioned_at: string | null;
  items: ServiceReportItem[];
}
interface ServiceChecklistItem {
  id: string;
  order: number;
  label: string;
  required: boolean;
  checked: boolean;
  note: string | null;
}

export function ServiceDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const qc = useQueryClient();
  const { data: s, isLoading } = useQuery({ queryKey: qk.service(id), queryFn: () => api.services.get(id) });
  const [assignOpen, setAssignOpen] = useState(false);

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: qk.service(id) });
    qc.invalidateQueries({ queryKey: ["services"] });
  };
  const transition = useMutation({
    mutationFn: (verb: string) => api.services.transition(id, verb),
    onSuccess: () => { invalidate(); toast.success("Request updated"); },
    onError: (e) => toast.error((e as Error).message),
  });
  const override = useMutation({
    mutationFn: (approve: boolean) => api.services.decideOverride(id, { approve }),
    onSuccess: () => { invalidate(); toast.success("Override decided"); },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading || !s) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canAssign = can(me?.role, "service:assign");
  // Franchise managers oversee but don't pick technicians (service manager does).
  const canPickTech = canAssignServiceTechnician(me?.role);
  const covered = s.coverage_type !== "none";
  // "Warranty – Onsite/Offsite" so support knows to send a technician or have the unit brought in.
  const coverageLabel = !covered ? "No coverage"
    : s.coverage_type === "warranty" && s.warranty_coverage
      ? `Warranty – ${s.warranty_coverage === "offsite" ? "Offsite" : "Onsite"}`
      : humanize(s.coverage_type);

  return (
    <div>
      <DetailHeader backHref="/service" title={s.service_number} subtitle={s.customer.name}
        pills={<>
          <StatusBadge status={s.status} />
          <StatusBadge status={s.coverage_type} tone={covered ? "success" : "neutral"}
            label={coverageLabel} />
        </>}
        actions={<>
          {canAssign && <>
          {s.override_status === "pending" && <>
            <Button onClick={() => override.mutate(true)} disabled={override.isPending}><Check className="size-4" /> Approve override</Button>
            <Button variant="ghost" onClick={() => override.mutate(false)} disabled={override.isPending}><X className="size-4" /> Reject override</Button>
          </>}
          {s.status === "open" && <>
            {canPickTech && <Button onClick={() => setAssignOpen(true)}><UserCog className="size-4" /> Assign technician</Button>}
            <Button variant="ghost" onClick={() => transition.mutate("cancel")} disabled={transition.isPending}><X className="size-4" /> Cancel</Button>
          </>}
          {canPickTech && (s.status === "assigned" || s.status === "in_progress") &&
            <Button variant="outline" onClick={() => setAssignOpen(true)}><UserCog className="size-4" /> Reassign technician</Button>}
          {s.status === "completed" && <Button onClick={() => transition.mutate("close")} disabled={transition.isPending}><Check className="size-4" /> Close</Button>}
          </>}
          <ActivityDialog resourceType="service" resourceId={id} />
        </>} />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Request">
            <Field label="Type" value={humanize(s.service_type)} />
            <Field label="Source" value={humanize(s.request_source)} />
            <Field label="Priority" value={<StatusBadge status={s.priority} />} />
            <Field label="Category" value={s.service_category} />
            <Field label="Complaint" value={s.complaint} />
          </Section>

          <Section title="Products under service">
            {s.items.length === 0
              ? <p className="text-sm text-muted-foreground">No products linked.</p>
              : s.items.map((it, i) => (
                <div key={i} className="flex items-center justify-between border-b border-border py-2 text-sm last:border-0">
                  <span>{it.description}</span>
                  <span className="text-muted-foreground">×{it.quantity}</span>
                </div>
              ))}
          </Section>

          <SparePartsSection serviceId={id} canApprove={can(me?.role, "spare_part:approve")} onChanged={invalidate} />

          <Section title="Service report">
            <ServiceReportSection id={id} />
          </Section>

          <Section title="Checklist">
            <ServiceChecklistSection id={id} />
          </Section>

          <Section title="Proofs & acknowledgements">
            <ProofsViewer
              queryKey={["service-media", id]}
              list={() => api.services.media(id)}
              blob={(mediaId) => api.services.mediaBlob(id, mediaId)}
            />
          </Section>

          <ServiceReturnsSection serviceId={id} />
        </div>

        <div className="space-y-5">
          <Section title="Coverage & charge">
            <Field label="Coverage" value={coverageLabel} />
            <Field label="Service charge" value={money(s.service_charge)} />
            <Field label="Parts cost" value={money(s.parts_cost)} />
            {s.override_amount != null && <Field label="Override amount" value={money(s.override_amount)} />}
          </Section>

          <Section title="Location">
            <Field label="Address" value={s.service_address} />
            <Field label="Contact" value={s.contact_name} />
            <Field label="Phone" value={s.contact_phone} />
          </Section>

          <Section title="Assignment">
            <Field label="Technician" value={s.technician?.full_name ?? "Unassigned"} />
            <Field label="Scheduled" value={fmtDateTime(s.scheduled_at)} />
          </Section>

          {s.invoice_id && (
            <Section title="Documents">
              <div className="flex items-center justify-between">
                <span className="text-sm text-muted-foreground">{s.invoice_number ?? "Service summary"}</span>
                <PdfActions label="Summary" loadPdf={() => api.services.summaryPdf(id)} loadLink={() => api.services.summaryLink(id)} loadShare={(ch) => api.services.summaryShare(id, ch)} />
              </div>
            </Section>
          )}
        </div>
      </div>

      <AssignDialog service={s} open={assignOpen} onOpenChange={setAssignOpen} onDone={invalidate} />
    </div>
  );
}

function fmtReading(v: unknown): string {
  if (v === null || v === undefined || v === "") return "—";
  if (typeof v === "boolean") return v ? "Yes" : "No";
  return String(v);
}

function Readings({ readings }: { readings: Record<string, unknown> }) {
  const entries = Object.entries(readings ?? {});
  if (entries.length === 0) return null;
  return (
    <div className="mt-2 space-y-1 rounded-lg bg-muted/50 p-3">
      {entries.map(([k, v]) => (
        <div key={k} className="flex items-center justify-between gap-3 text-sm">
          <span className="text-muted-foreground">{humanize(k)}</span>
          <span className="font-medium tabular-nums">{fmtReading(v)}</span>
        </div>
      ))}
    </div>
  );
}

function ServiceReportSection({ id }: { id: string }) {
  const { data, isLoading } = useQuery({
    queryKey: ["service-report", id],
    queryFn: () => api.services.report(id) as Promise<ServiceReport | null>,
  });
  if (isLoading) return <Skeleton className="h-24 w-full rounded-xl" />;
  if (!data) return <p className="text-sm text-muted-foreground">Not submitted yet.</p>;
  return (
    <div className="space-y-1">
      <Field label="Completed"
        value={data.commissioned_at ? fmtDateTime(data.commissioned_at) : "Draft — not yet finalised"} />
      {data.issue_summary && <Field label="Issue" value={data.issue_summary} />}
      {data.fix_summary && <Field label="Fix" value={data.fix_summary} />}
      {data.remarks && <Field label="Remarks" value={data.remarks} />}
      {data.items.length > 0 && (
        <div className="mt-2 space-y-3 border-t border-border pt-3">
          {data.items.map((it) => (
            <div key={it.id} className="border-b border-border pb-3 last:border-0 last:pb-0">
              <p className="text-sm font-medium">{it.description}</p>
              {it.note && <p className="mt-1 text-sm text-muted-foreground">{it.note}</p>}
              <Readings readings={it.readings} />
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

function ServiceChecklistSection({ id }: { id: string }) {
  const { data, isLoading } = useQuery({
    queryKey: ["service-checklist", id],
    queryFn: () => api.services.checklist(id) as Promise<ServiceChecklistItem[]>,
  });
  if (isLoading) return <Skeleton className="h-24 w-full rounded-xl" />;
  const items = [...(data ?? [])].sort((a, b) => a.order - b.order);
  if (items.length === 0) return <p className="text-sm text-muted-foreground">No checklist items.</p>;
  return (
    <div>
      {items.map((it) => (
        <div key={it.id} className="flex items-start gap-3 border-b border-border py-2.5 text-sm last:border-0">
          <span className={cn(
            "mt-0.5 inline-flex size-4 shrink-0 items-center justify-center rounded-full",
            it.checked ? "bg-emerald-500/15 text-emerald-600 dark:text-emerald-400" : "bg-muted text-muted-foreground",
          )}>
            {it.checked && <Check className="size-3" />}
          </span>
          <div className="min-w-0 flex-1">
            <p className={cn("font-medium", !it.checked && "text-muted-foreground")}>
              {it.label}{it.required && <span className="ml-1 text-rose-500">*</span>}
            </p>
            {it.note && <p className="mt-0.5 text-xs text-muted-foreground">{it.note}</p>}
          </div>
        </div>
      ))}
    </div>
  );
}

function ServiceReturnsSection({ serviceId }: { serviceId: string }) {
  const { data } = useQuery({ queryKey: qk.sparePartReturns({}), queryFn: () => api.spareParts.returns({}) });
  const returns = (data ?? []).filter((r) => r.service_request_id === serviceId);
  if (returns.length === 0) return null;
  return (
    <Section title="Faulty-part returns">
      <div className="space-y-5">
        {returns.map((r) => (
          <div key={r.id} className="space-y-2 border-b border-border pb-5 last:border-0 last:pb-0">
            <div className="flex items-start justify-between gap-3">
              <div className="min-w-0">
                <p className="text-sm font-medium">{r.name}{r.serial ? ` · ${r.serial}` : ""}</p>
                <p className="text-xs text-muted-foreground">{r.fault}</p>
              </div>
              <StatusBadge status={r.status} />
            </div>
            <ProofsViewer
              queryKey={["service-return-media", r.id]}
              list={() => api.spareParts.returnMedia(r.id)}
              blob={(mediaId) => api.spareParts.returnMediaBlob(r.id, mediaId)}
              emptyText="No return photos captured." />
          </div>
        ))}
      </div>
    </Section>
  );
}

function SparePartsSection({ serviceId, canApprove, onChanged }: { serviceId: string; canApprove: boolean; onChanged: () => void }) {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: qk.sparePartRequests({ service_request_id: serviceId }), queryFn: () => api.spareParts.requests({ service_request_id: serviceId }) });
  const invalidate = () => { qc.invalidateQueries({ queryKey: qk.sparePartRequests({ service_request_id: serviceId }) }); onChanged(); };
  const decide = useMutation({
    mutationFn: ({ reqId, approve }: { reqId: string; approve: boolean }) => api.spareParts.decide(reqId, { approve }),
    onSuccess: () => { invalidate(); toast.success("Decision saved"); },
    onError: (e) => toast.error((e as Error).message),
  });
  const fulfill = useMutation({
    mutationFn: (reqId: string) => api.spareParts.fulfill(reqId),
    onSuccess: () => { invalidate(); toast.success("Fulfilled from stock"); },
    onError: (e) => toast.error((e as Error).message),
  });

  const requests = data ?? [];
  const total = (r: SparePartRequest) => r.items.reduce((sum, it) => sum + it.unit_price * it.quantity, 0);

  return (
    <Section title="Spare parts">
      {requests.length === 0
        ? <p className="text-sm text-muted-foreground">No spare-part requests.</p>
        : requests.map((r) => (
          <div key={r.id} className="border-b border-border py-3 last:border-0">
            <div className="mb-2 flex items-center justify-between">
              <span className="text-sm font-medium">{money(total(r))}</span>
              <StatusBadge status={r.status} />
            </div>
            <div className="space-y-1">
              {r.items.map((it) => (
                <div key={it.id} className="flex items-center justify-between text-sm text-muted-foreground">
                  <span>{it.product_name} <span className="text-muted-foreground/70">×{it.quantity}</span></span>
                  <span className="tabular-nums">{money(it.unit_price * it.quantity)}</span>
                </div>
              ))}
            </div>
            {canApprove && r.status === "pending" && (
              <div className="mt-3 flex gap-2">
                <Button size="sm" onClick={() => decide.mutate({ reqId: r.id, approve: true })} disabled={decide.isPending}><Check className="size-4" /> Approve</Button>
                <Button size="sm" variant="ghost" onClick={() => decide.mutate({ reqId: r.id, approve: false })} disabled={decide.isPending}><X className="size-4" /> Reject</Button>
              </div>
            )}
            {canApprove && r.status === "approved" && (
              <Button className="mt-3" size="sm" onClick={() => fulfill.mutate(r.id)} disabled={fulfill.isPending}>Fulfil from stock</Button>
            )}
          </div>
        ))}
    </Section>
  );
}

function AssignDialog({ service, open, onOpenChange, onDone }: { service: ServiceRequest; open: boolean; onOpenChange: (v: boolean) => void; onDone: () => void }) {
  const [tech, setTech] = useState(service.technician_id ?? "");
  const [slot, setSlot] = useState("");
  const techQ = useQuery({ queryKey: ["service-techs", service.id], queryFn: () => api.services.technicians(), enabled: open });
  const mut = useMutation({
    mutationFn: () => api.services.assign(service.id, { technician_id: tech, ...(slot ? { scheduled_at: new Date(slot).toISOString() } : {}) }),
    onSuccess: () => { toast.success("Technician assigned"); onOpenChange(false); onDone(); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Assign technician</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>Technician</Label>
            <SearchSelect options={(techQ.data ?? []).map((t) => ({ value: t.id, label: t.full_name }))}
              value={tech || null} onChange={setTech} placeholder="Select technician" /></div>
          <div className="space-y-2"><Label>Scheduled slot (optional)</Label>
            <Input type="datetime-local" value={slot} onChange={(e) => setSlot(e.target.value)} /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => tech ? mut.mutate() : toast.error("Pick a technician")} disabled={mut.isPending}>Assign</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
