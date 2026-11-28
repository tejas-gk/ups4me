"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { CalendarPlus } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { PdfActions } from "@/components/common/PdfActions";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Warranty } from "@/lib/domain";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function WarrantyDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const { data: w, isLoading } = useQuery({ queryKey: qk.warranty(id), queryFn: () => api.warranties.get(id) });

  if (isLoading || !w) return <Skeleton className="h-72 w-full rounded-2xl" />;

  const canManage = can(me?.role, "warranty:manage");

  return (
    <div>
      <DetailHeader backHref="/warranty" title={w.product_name ?? "Warranty"} subtitle={w.customer_name ?? undefined}
        pills={<StatusBadge status={w.status} />}
        actions={<PdfActions label="Certificate" loadPdf={() => api.warranties.certificatePdf(id)} loadLink={() => api.warranties.certificateLink(id)} loadShare={(ch) => api.warranties.certificateShare(id, ch)} />} />

      <div className="grid gap-5 lg:grid-cols-3">
        <div className="lg:col-span-2">
          <Section title="Details">
            <Field label="Customer" value={w.customer_name} />
            <Field label="Serial" value={w.ups4me_serial} />
            <Field label="Total coverage" value={`${w.total_months} mo`} />
            <Field label="Vendor warranty" value={w.vendor_warranty_months != null ? `${w.vendor_warranty_months} mo` : "—"} />
            <Field label="Coverage type" value={w.coverage_type === "onsite" ? "On-site" : "Off-site"} />
            <Field label="Start" value={fmtDate(w.start_date)} />
            <Field label="End" value={fmtDate(w.end_date)} />
          </Section>
        </div>
        {canManage && (
          <div className="space-y-5">
            <CoverageSection warranty={w} />
            <ExtendSection warranty={w} />
          </div>
        )}
      </div>
    </div>
  );
}

function CoverageSection({ warranty }: { warranty: Warranty }) {
  const qc = useQueryClient();
  const set = useMutation({
    mutationFn: (coverage_type: string) => api.warranties.setCoverage(warranty.id, coverage_type),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.warranty(warranty.id) }); toast.success("Coverage updated"); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Section title="Coverage">
      <div className="flex gap-2">
        <Button className="flex-1" size="sm" variant={warranty.coverage_type === "onsite" ? "default" : "outline"}
          onClick={() => set.mutate("onsite")} disabled={set.isPending}>On-site</Button>
        <Button className="flex-1" size="sm" variant={warranty.coverage_type === "offsite" ? "default" : "outline"}
          onClick={() => set.mutate("offsite")} disabled={set.isPending}>Off-site</Button>
      </div>
    </Section>
  );
}

function ExtendSection({ warranty }: { warranty: Warranty }) {
  const qc = useQueryClient();
  const [months, setMonths] = useState("12");
  const extend = useMutation({
    mutationFn: () => api.warranties.extend(warranty.id, Number(months)),
    onSuccess: () => { qc.invalidateQueries({ queryKey: qk.warranty(warranty.id) }); toast.success("Warranty extended"); },
    onError: (e) => toast.error((e as Error).message),
  });
  return (
    <Section title="Extend">
      <div className="flex gap-2">
        <Select value={months} onValueChange={setMonths}>
          <SelectTrigger className="flex-1"><SelectValue /></SelectTrigger>
          <SelectContent>
            <SelectItem value="12">+12 months</SelectItem>
            <SelectItem value="24">+24 months</SelectItem>
            <SelectItem value="36">+36 months</SelectItem>
          </SelectContent>
        </Select>
        <Button size="sm" onClick={() => extend.mutate()} disabled={extend.isPending}><CalendarPlus className="size-4" /> Extend</Button>
      </div>
    </Section>
  );
}
