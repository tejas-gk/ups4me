"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { useMemo } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { FranchiseBadge } from "@/components/common/FranchiseBadge";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Quotation } from "@/lib/domain";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";
import { QUOTATION_STATUSES, statusFilter } from "@/lib/statuses";

export function QuotationsManager() {
  const { data: me } = useMe();
  const showFranchise = isHoRole(me?.role);
  const { data, isLoading } = useQuery({ queryKey: qk.quotations(), queryFn: () => api.quotations.list() });
  const rows = (data?.items ?? []).filter((q) => q.is_current);

  const columns = useMemo<ColumnDef<Quotation, unknown>[]>(() => [
    { header: "Quotation", cell: ({ row }) => <div><p className="font-medium">{row.original.quote_number}</p><p className="text-xs text-muted-foreground">{row.original.customer_name}</p></div> },
    { header: "Rev", cell: ({ row }) => <span className="tabular-nums">{row.original.revision_number}</span> },
    { header: "Total", cell: ({ row }) => money(row.original.total) },
    { header: "Valid", cell: ({ row }) => row.original.delivery_within_days ? `${row.original.delivery_within_days} days` : "—" },
    { header: "Expected delivery", cell: ({ row }) => fmtDate(row.original.expected_delivery_on) },
    { header: "Created", cell: ({ row }) => fmtDate(row.original.created_at) },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
    ...(showFranchise
      ? [{ header: "Franchise", cell: ({ row }) => <FranchiseBadge name={row.original.franchise_name} /> }] as ColumnDef<Quotation, unknown>[]
      : []),
  ], [showFranchise]);

  const filters = useMemo<TableFilter<Quotation>[]>(() => [
    statusFilter<Quotation>((q) => q.status, QUOTATION_STATUSES),
  ], []);

  return (
    <div>
      <PageHeader title="Quotations" description="Priced proposals awaiting approval and conversion." />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(q) => `/quotations/${q.id}`}
        searchAccessor={(q) => `${q.quote_number} ${q.customer_name}`}
        searchPlaceholder="Search quotations"
        filters={filters}
        emptyText="No quotations yet."
      />
    </div>
  );
}
