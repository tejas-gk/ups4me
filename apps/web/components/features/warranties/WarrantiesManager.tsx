"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { ShieldCheck } from "lucide-react";
import Link from "next/link";
import { useMemo } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Warranty } from "@/lib/domain";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { COVERAGE_TYPES, statusFilter, WARRANTY_STATUSES } from "@/lib/statuses";

export function WarrantiesManager() {
  const { data: me } = useMe();
  const { data, isLoading } = useQuery({ queryKey: qk.warranties(), queryFn: () => api.warranties.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<Warranty, unknown>[]>(() => [
    { header: "Product", cell: ({ row }) => <div><p className="font-medium">{row.original.product_name ?? "—"}</p><p className="text-xs text-muted-foreground">{row.original.ups4me_serial ?? "—"}</p></div> },
    { header: "Customer", cell: ({ row }) => row.original.customer_name ?? "—" },
    { header: "Coverage", cell: ({ row }) => `${row.original.total_months} mo` },
    { header: "Valid", cell: ({ row }) => `${fmtDate(row.original.start_date)} – ${fmtDate(row.original.end_date)}` },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
  ], []);

  const filters = useMemo<TableFilter<Warranty>[]>(() => [
    statusFilter<Warranty>((w) => w.status, WARRANTY_STATUSES),
    statusFilter<Warranty>((w) => w.coverage_type, COVERAGE_TYPES, { id: "coverage", label: "Coverage" }),
  ], []);

  return (
    <div>
      <PageHeader title="Warranties" description="Coverage registered against installed units."
        actions={can(me?.role, "warranty:approve") && <Button asChild><Link href="/warranty/approvals"><ShieldCheck className="size-4" /> Approvals</Link></Button>} />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(w) => `/warranty/${w.id}`}
        searchAccessor={(w) => `${w.product_name ?? ""} ${w.customer_name ?? ""} ${w.ups4me_serial ?? ""}`}
        searchPlaceholder="Search warranties"
        filters={filters}
        emptyText="No warranties yet."
      />
    </div>
  );
}
