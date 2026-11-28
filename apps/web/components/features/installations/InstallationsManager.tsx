"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { useMemo } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { api } from "@/lib/api/endpoints";
import type { InstallationJob } from "@/lib/domain";
import { fmtDateTime } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { INSTALL_JOB_STATUSES, statusFilter } from "@/lib/statuses";

export function InstallationsManager() {
  const { data, isLoading } = useQuery({ queryKey: qk.installations(), queryFn: () => api.installations.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<InstallationJob, unknown>[]>(() => [
    { header: "Customer", cell: ({ row }) => <div><p className="font-medium">{row.original.customer.name}</p>{row.original.customer.phone && <p className="text-xs text-muted-foreground">{row.original.customer.phone}</p>}</div> },
    { header: "Order #", cell: ({ row }) => <span className="font-mono text-xs">{row.original.order_number ?? "—"}</span> },
    { header: "Invoice #", cell: ({ row }) => <span className="font-mono text-xs">{row.original.invoice_number ?? "—"}</span> },
    { header: "Product", cell: ({ row }) => row.original.product_name ?? "—" },
    { header: "Technician", cell: ({ row }) => row.original.technician_name ?? "Unassigned" },
    { header: "Slot", cell: ({ row }) => row.original.slot_start ? fmtDateTime(row.original.slot_start) : "—" },
    { header: "Progress", cell: ({ row }) => <span className="tabular-nums">{row.original.checklist_done}/{row.original.checklist_total}</span> },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
  ], []);

  const filters = useMemo<TableFilter<InstallationJob>[]>(() => [
    statusFilter<InstallationJob>((j) => j.status, INSTALL_JOB_STATUSES),
  ], []);

  return (
    <div>
      <PageHeader title="Installations" description="Monitor scheduled, in-progress and completed installation jobs." />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(j) => `/installations/${j.id}`}
        searchAccessor={(j) => `${j.customer.name} ${j.customer.phone ?? ""} ${j.order_number ?? ""} ${j.invoice_number ?? ""} ${j.product_name ?? ""} ${j.technician_name ?? ""}`}
        searchPlaceholder="Search installations"
        filters={filters}
        emptyText="No installations yet."
      />
    </div>
  );
}
