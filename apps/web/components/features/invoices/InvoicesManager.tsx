"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Download } from "lucide-react";
import { useMemo } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { FranchiseBadge } from "@/components/common/FranchiseBadge";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Invoice } from "@/lib/domain";
import { saveFile } from "@/lib/download";
import { fmtDate, humanize, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";
import { INVOICE_KINDS, INVOICE_STATUSES, statusFilter } from "@/lib/statuses";

export function InvoicesManager() {
  const { data: me } = useMe();
  const showFinance = can(me?.role, "invoice:manage") || isHoRole(me?.role);
  const showFranchise = isHoRole(me?.role);
  const { data, isLoading } = useQuery({ queryKey: qk.invoices(), queryFn: () => api.invoices.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<Invoice, unknown>[]>(() => {
    const cols: ColumnDef<Invoice, unknown>[] = [
      { header: "Invoice", cell: ({ row }) => <div><p className="font-medium">{row.original.invoice_number}</p><p className="text-xs text-muted-foreground">{row.original.customer_name}</p></div> },
      { header: "Kind", cell: ({ row }) => humanize(row.original.kind) },
    ];
    if (showFinance) {
      cols.push(
        { header: "Subtotal", cell: ({ row }) => <span className="tabular-nums">{money(row.original.subtotal)}</span> },
        { header: "GST", cell: ({ row }) => <span className="tabular-nums">{money(row.original.gst_total)}</span> },
      );
    }
    cols.push(
      { header: "Total", cell: ({ row }) => <span className="font-medium tabular-nums">{money(row.original.total)}</span> },
      { header: "Expected delivery", cell: ({ row }) => fmtDate(row.original.expected_delivery_on) },
      { header: "Issued", cell: ({ row }) => fmtDate(row.original.issued_at) },
      { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
    );
    if (showFranchise) {
      cols.push({ header: "Franchise", cell: ({ row }) => <FranchiseBadge name={row.original.franchise_name} /> });
    }
    return cols;
  }, [showFinance, showFranchise]);

  const filters = useMemo<TableFilter<Invoice>[]>(() => [
    statusFilter<Invoice>((i) => i.status, INVOICE_STATUSES),
    statusFilter<Invoice>((i) => i.kind, INVOICE_KINDS, { id: "kind", label: "Kind" }),
  ], []);

  return (
    <div>
      <PageHeader title="Invoices" description="GST invoices raised from orders, services and warranties." />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(i) => `/invoices/${i.id}`}
        searchAccessor={(i) => `${i.invoice_number} ${i.customer_name}`}
        searchPlaceholder="Search invoices"
        filters={filters}
        toolbarExtra={showFinance ? (
          <Button variant="outline"
            onClick={() => saveFile(() => api.finance.exportInvoices({}), "invoices.xlsx", "invoices export")}>
            <Download className="size-4" /> Export
          </Button>
        ) : undefined}
        emptyText="No invoices yet."
      />
    </div>
  );
}
