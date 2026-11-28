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
import type { Order } from "@/lib/domain";
import { saveFile } from "@/lib/download";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";
import { ORDER_DISPATCH_STATUSES, ORDER_INSTALL_STATUSES, ORDER_PAYMENT_STATUSES, statusFilter } from "@/lib/statuses";

export function OrdersManager() {
  const { data: me } = useMe();
  const showFinance = can(me?.role, "order:payment") || isHoRole(me?.role);
  const showFranchise = isHoRole(me?.role);
  const { data, isLoading } = useQuery({ queryKey: qk.orders(), queryFn: () => api.orders.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<Order, unknown>[]>(() => {
    const cols: ColumnDef<Order, unknown>[] = [
      { header: "Order", cell: ({ row }) => <div><p className="font-medium">{row.original.order_number}</p><p className="text-xs text-muted-foreground">{row.original.customer_name}</p></div> },
      { header: "Total", cell: ({ row }) => <span className="font-medium tabular-nums">{money(row.original.total_amount)}</span> },
    ];
    if (showFinance) {
      cols.push(
        { header: "Paid", cell: ({ row }) => <span className="tabular-nums">{money(row.original.amount_paid)}</span> },
        { header: "Outstanding", cell: ({ row }) => <span className="tabular-nums">{money(row.original.total_amount - row.original.amount_paid)}</span> },
      );
    }
    cols.push(
      { header: "Payment", cell: ({ row }) => <StatusBadge status={row.original.payment_status} /> },
      { header: "Dispatch", cell: ({ row }) => <StatusBadge status={row.original.dispatch_status} /> },
      { header: "Expected delivery", cell: ({ row }) => fmtDate(row.original.expected_delivery_on) },
      { header: "Install", cell: ({ row }) => <StatusBadge status={row.original.installation_status} /> },
    );
    if (showFranchise) {
      cols.push({ header: "Franchise", cell: ({ row }) => <FranchiseBadge name={row.original.franchise_name} /> });
    }
    return cols;
  }, [showFinance, showFranchise]);

  const filters = useMemo<TableFilter<Order>[]>(() => [
    statusFilter<Order>((o) => o.payment_status, ORDER_PAYMENT_STATUSES, { id: "payment", label: "Payment" }),
    statusFilter<Order>((o) => o.dispatch_status, ORDER_DISPATCH_STATUSES, { id: "dispatch", label: "Dispatch" }),
    statusFilter<Order>((o) => o.installation_status, ORDER_INSTALL_STATUSES, { id: "install", label: "Install" }),
  ], []);

  return (
    <div>
      <PageHeader title="Orders" description={me?.role === "logistics_executive"
        ? "Orders assigned to you for delivery."
        : "Post-sale fulfilment: serials, billing, delivery and installation."} />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(o) => `/orders/${o.id}`}
        searchAccessor={(o) => `${o.order_number} ${o.customer_name}`}
        searchPlaceholder="Search orders"
        filters={filters}
        toolbarExtra={showFinance ? (
          <Button variant="outline"
            onClick={() => saveFile(() => api.finance.exportOrders({}), "orders.xlsx", "orders export")}>
            <Download className="size-4" /> Export
          </Button>
        ) : undefined}
        emptyText="No orders yet."
      />
    </div>
  );
}
