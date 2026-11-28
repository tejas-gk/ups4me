"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, UserCog } from "lucide-react";
import { toast } from "sonner";

import { ActivityDialog } from "@/components/common/ActivityDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { ProofsViewer } from "@/components/common/ProofsViewer";
import { StatusBadge } from "@/components/common/StatusBadge";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { InstallationJob } from "@/lib/domain";
import { fmtDateTime, humanize } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { cn } from "@/lib/utils";

// Local shapes for the commissioning report + site checklist. The endpoints type
// these as `unknown`, so we mirror the backend response schemas here
// (app/schemas/report.py — ReportOut/ReportItemOut; app/schemas/checklist.py — JobChecklistItemOut).
interface ReportItem {
  id: string;
  product_id: string | null;
  description: string | null;
  installed: boolean;
  installed_qty: number;
  not_installed_reason: string | null;
  readings: Record<string, unknown>;
}
interface CommissioningReport {
  id: string;
  remarks: string | null;
  commissioned_at: string | null;
  items: ReportItem[];
}
interface ChecklistItem {
  id: string;
  order: number;
  label: string;
  required: boolean;
  checked: boolean;
  note: string | null;
}

export function InstallationDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const { data: job, isLoading } = useQuery({ queryKey: qk.installation(id), queryFn: () => api.installations.get(id) });

  if (isLoading || !job) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canAssign = can(me?.role, "install:assign");

  return (
    <div>
      <DetailHeader backHref="/installations" title={job.customer.name}
        subtitle={job.order_number ?? job.product_name ?? undefined}
        pills={<StatusBadge status={job.status} />}
        actions={<ActivityDialog resourceType="installation" resourceId={id} />} />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="space-y-5 lg:col-span-2">
          <Section title="Details">
            <Field label="Customer" value={job.customer.name} />
            <Field label="Phone" value={job.customer.phone} />
            <Field label="Order #" value={job.order_number} />
            <Field label="Invoice #" value={job.invoice_number} />
            <Field label="Product" value={job.product_name} />
            <Field label="Technician" value={job.technician_name ?? "Unassigned"} />
            <Field label="Slot" value={job.slot_start ? fmtDateTime(job.slot_start) : "—"} />
            <Field label="Site address" value={job.site_address ?? job.customer.site_address} />
            <Field label="Checklist" value={`${job.checklist_done}/${job.checklist_total} done`} />
          </Section>

          <Section title="Commissioning report">
            <ReportSection id={id} />
          </Section>

          <Section title="Site checklist">
            <ChecklistSection id={id} />
          </Section>

          <Section title="Proofs & acknowledgements">
            <ProofsViewer
              queryKey={["install-media", id]}
              list={() => api.installations.media(id)}
              blob={(mediaId) => api.installations.mediaBlob(id, mediaId)}
            />
          </Section>
        </div>

        <div className="space-y-5">
          {canAssign && <AssignSection job={job} />}
        </div>
      </div>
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

function ReportSection({ id }: { id: string }) {
  const { data, isLoading } = useQuery({
    queryKey: ["install-report", id],
    queryFn: () => api.installations.report(id) as Promise<CommissioningReport | null>,
  });
  if (isLoading) return <Skeleton className="h-24 w-full rounded-xl" />;
  if (!data) return <p className="text-sm text-muted-foreground">Not submitted yet.</p>;
  return (
    <div className="space-y-1">
      <Field label="Commissioned"
        value={data.commissioned_at ? fmtDateTime(data.commissioned_at) : "Draft — not yet finalised"} />
      {data.remarks && <Field label="Remarks" value={data.remarks} />}
      {data.items.length === 0
        ? <p className="pt-2 text-sm text-muted-foreground">No products recorded.</p>
        : (
          <div className="mt-2 space-y-3 border-t border-border pt-3">
            {data.items.map((it) => (
              <div key={it.id} className="border-b border-border pb-3 last:border-0 last:pb-0">
                <div className="flex items-center justify-between gap-3">
                  <span className="text-sm font-medium">{it.description ?? "Product"}</span>
                  <StatusBadge
                    status={it.installed ? "installed" : "not_installed"}
                    tone={it.installed ? "success" : "neutral"}
                    label={it.installed ? `Installed ×${it.installed_qty}` : "Not installed"} />
                </div>
                {!it.installed && it.not_installed_reason && (
                  <p className="mt-1 text-sm text-muted-foreground">{it.not_installed_reason}</p>
                )}
                <Readings readings={it.readings} />
              </div>
            ))}
          </div>
        )}
    </div>
  );
}

function ChecklistSection({ id }: { id: string }) {
  const { data, isLoading } = useQuery({
    queryKey: ["install-checklist", id],
    queryFn: () => api.installations.checklist(id) as Promise<ChecklistItem[]>,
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

function AssignSection({ job }: { job: InstallationJob }) {
  const qc = useQueryClient();
  const { data } = useQuery({ queryKey: ["installation-techs"], queryFn: () => api.installations.technicians() });
  const assign = useMutation({
    mutationFn: (technicianId: string) => api.installations.assign(job.id, technicianId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.installation(job.id) }); qc.invalidateQueries({ queryKey: ["installations"] }); toast.success("Technician assigned"); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Section title="Technician">
      <Select value={job.technician_id ?? ""} onValueChange={(v) => assign.mutate(v)}>
        <SelectTrigger><SelectValue placeholder={job.technician_name ?? "Assign technician"} /><UserCog className="size-4 text-muted-foreground" /></SelectTrigger>
        <SelectContent>
          {(data ?? []).map((t) => <SelectItem key={t.id} value={t.id}>{t.full_name}</SelectItem>)}
        </SelectContent>
      </Select>
    </Section>
  );
}
