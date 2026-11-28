"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { UserPlus } from "lucide-react";
import { useMemo, useState } from "react";

import { DataTable } from "@/components/common/DataTable";
import { FranchiseBadge } from "@/components/common/FranchiseBadge";
import { PageHeader } from "@/components/common/PageHeader";
import { CustomerFormDialog } from "@/components/features/customers/CustomerFormDialog";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Customer } from "@/lib/domain";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { isHoRole, can } from "@/lib/rbac";

export function CustomersManager() {
  const { data: me } = useMe();
  // Finance and Customer Support see customers read-only.
  const canManage = can(me?.role, "customer:manage");
  const showFranchise = isHoRole(me?.role);
  const [open, setOpen] = useState(false);
  const { data, isLoading } = useQuery({
    queryKey: qk.customers({}),
    queryFn: () => api.customers.list({}),
  });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<Customer, unknown>[]>(() => [
    {
      header: "Code",
      cell: ({ row }) => <span className="font-mono text-xs text-muted-foreground">{row.original.code ?? "—"}</span>,
    },
    {
      header: "Customer",
      cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.name}</p>
          <p className="text-xs text-muted-foreground">{row.original.email ?? "—"}</p>
        </div>
      ),
    },
    { header: "Phone", cell: ({ row }) => row.original.phone ?? "—" },
    { header: "GSTIN", cell: ({ row }) => row.original.gstin ?? "—" },
    { header: "State", cell: ({ row }) => row.original.state ?? "—" },
    { header: "Since", cell: ({ row }) => fmtDate(row.original.created_at) },
    ...(showFranchise
      ? [{ header: "Franchise", cell: ({ row }) => <FranchiseBadge name={row.original.franchise_name} /> }] as ColumnDef<Customer, unknown>[]
      : []),
  ], [showFranchise]);

  return (
    <div>
      <PageHeader
        title="Customers"
        description="Accounts with their orders, invoices, warranties and AMCs."
        actions={canManage
          ? <Button onClick={() => setOpen(true)}><UserPlus className="size-4" /> New customer</Button>
          : undefined}
      />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(c) => `/customers/${c.id}`}
        searchAccessor={(c) => `${c.code ?? ""} ${c.name} ${c.phone ?? ""} ${c.email ?? ""} ${c.gstin ?? ""}`}
        searchPlaceholder="Search customers by code, name, phone or email"
        emptyText="No customers yet."
      />
      <CustomerFormDialog open={open} onOpenChange={setOpen} />
    </div>
  );
}
