"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Plus } from "lucide-react";
import Link from "next/link";
import { useMemo } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { PurchaseOrder } from "@/lib/domain";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { PO_STATUSES, statusFilter } from "@/lib/statuses";

import { PoStatusBadge } from "./PoStatusBadge";

const units = (p: PurchaseOrder) => p.lines.reduce((s, l) => s + l.quantity, 0);

export function ProcurementManager() {
  const { data: me } = useMe();
  const { data, isLoading } = useQuery({ queryKey: qk.procurement(), queryFn: () => api.procurement.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<PurchaseOrder, unknown>[]>(() => [
    { header: "PO", cell: ({ row }) => <span className="font-medium">{row.original.po_number}</span> },
    { header: "Vendor", cell: ({ row }) => row.original.vendor?.name ?? "—" },
    { header: "Items", cell: ({ row }) => (
        <span className="text-muted-foreground tabular-nums">
          {row.original.lines.length} {row.original.lines.length === 1 ? "line" : "lines"} · {units(row.original)} units
        </span>
      ) },
    { header: "Total", cell: ({ row }) => <span className="font-medium tabular-nums">{money(row.original.total_amount)}</span> },
    { header: "Raised", cell: ({ row }) => fmtDate(row.original.created_at) },
    { header: "Received", cell: ({ row }) => fmtDate(row.original.received_at) },
    { header: "Status", cell: ({ row }) => <PoStatusBadge status={row.original.status} /> },
  ], []);

  const filters = useMemo<TableFilter<PurchaseOrder>[]>(() => [
    statusFilter<PurchaseOrder>((p) => p.status, PO_STATUSES),
  ], []);

  return (
    <div>
      <PageHeader title="Procurement" description="Purchase orders raised against vendors."
        actions={can(me?.role, "procurement:raise") &&
          <Button asChild><Link href="/procurement/new"><Plus className="size-4" /> New order</Link></Button>} />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(p) => `/procurement/${p.id}`}
        searchAccessor={(p) => `${p.po_number} ${p.vendor?.name ?? ""}`}
        searchPlaceholder="Search by PO number or vendor"
        filters={filters}
        emptyText="No purchase orders yet."
      />
    </div>
  );
}
