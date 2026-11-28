"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { CalendarClock, CalendarX, FileText, Plus, ShieldCheck } from "lucide-react";
import { useMemo, useState } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { StatCard } from "@/components/common/StatCard";
import { StatusBadge } from "@/components/common/StatusBadge";
import { AmcFormDialog } from "@/components/features/amc/AmcFormDialog";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { AmcContract } from "@/lib/domain";
import { fmtDate, humanize } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { AMC_STATUSES, statusFilter } from "@/lib/statuses";

export function AmcManager() {
  const { data: me } = useMe();
  const [open, setOpen] = useState(false);
  const canCreate = can(me?.role, "amc:manage") || can(me?.role, "amc:sell");

  const summaryQ = useQuery({ queryKey: qk.amcSummary, queryFn: () => api.amc.summary() });
  const { data, isLoading } = useQuery({ queryKey: qk.amc({}), queryFn: () => api.amc.list({}) });
  const s = summaryQ.data;

  const columns = useMemo<ColumnDef<AmcContract, unknown>[]>(() => [
    { header: "Contract", cell: ({ row }) => <div><p className="font-medium">{row.original.contract_number}</p><p className="text-xs text-muted-foreground">{row.original.plan?.name ?? row.original.product_name ?? "—"}</p></div> },
    { header: "Customer", cell: ({ row }) => row.original.customer_name ?? "—" },
    { header: "Visits", cell: ({ row }) => <span className="tabular-nums">{row.original.visits_remaining}/{row.original.visits_included}</span> },
    { header: "Valid till", cell: ({ row }) => fmtDate(row.original.end_date) },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
  ], []);

  const filters = useMemo<TableFilter<AmcContract>[]>(() => [
    statusFilter<AmcContract>((c) => c.status, AMC_STATUSES),
  ], []);

  return (
    <div>
      <PageHeader title="AMC" description="Annual maintenance contracts and their scheduled visits."
        actions={canCreate && <Button onClick={() => setOpen(true)}><Plus className="size-4" /> New AMC</Button>} />

      <div className="mb-6 grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard label="Active" value={s?.active ?? 0} icon={ShieldCheck} tone="emerald" />
        <StatCard label="Expiring soon" value={s?.expiring_soon ?? 0} icon={CalendarClock} tone="amber" />
        <StatCard label="Expired" value={s?.expired ?? 0} icon={CalendarX} tone="rose" />
        <StatCard label="Total" value={s?.total ?? 0} icon={FileText} tone="blue" />
      </div>

      <DataTable
        columns={columns}
        data={data?.items ?? []}
        isLoading={isLoading}
        rowHref={(a) => `/amc/${a.id}`}
        searchAccessor={(a) => `${a.contract_number} ${a.customer_name ?? ""}`}
        searchPlaceholder="Search AMC contracts"
        filters={filters}
        emptyText="No AMC contracts."
      />

      <AmcFormDialog open={open} onOpenChange={setOpen} />
    </div>
  );
}
