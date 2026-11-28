"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Plus } from "lucide-react";
import { useMemo, useState } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { FranchiseBadge } from "@/components/common/FranchiseBadge";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { LeadFormDialog } from "@/components/features/leads/LeadFormDialog";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Lead } from "@/lib/domain";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";
import { LEAD_STATUSES, statusFilter } from "@/lib/statuses";

const isDone = (s: string) => s === "won" || s === "lost";
const isDue = (l: Lead) => !!l.next_follow_up && new Date(l.next_follow_up) <= new Date() && !isDone(l.status);

export function LeadsManager() {
  const { data: me } = useMe();
  const showFranchise = isHoRole(me?.role);
  const [open, setOpen] = useState(false);
  const { data, isLoading } = useQuery({ queryKey: qk.leads(), queryFn: () => api.leads.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<Lead, unknown>[]>(() => [
    {
      header: "Lead",
      cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.customer_name}</p>
          <p className="text-xs text-muted-foreground">{row.original.lead_number}</p>
        </div>
      ),
    },
    { header: "Phone", cell: ({ row }) => row.original.phone ?? "—" },
    { header: "City", cell: ({ row }) => row.original.city ?? "—" },
    { header: "Source", cell: ({ row }) => row.original.source ? <span className="capitalize">{row.original.source.replace(/_/g, " ")}</span> : "—" },
    { header: "Owner", cell: ({ row }) => row.original.assigned_to_name ?? "Unassigned" },
    { header: "Follow-up", cell: ({ row }) => isDue(row.original)
        ? <StatusBadge status="overdue" label="Overdue" /> : fmtDate(row.original.next_follow_up) },
    { header: "Expected delivery", cell: ({ row }) => fmtDate(row.original.expected_delivery_on) },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
    ...(showFranchise
      ? [{ header: "Franchise", cell: ({ row }) => <FranchiseBadge name={row.original.franchise_name} /> }] as ColumnDef<Lead, unknown>[]
      : []),
  ], [showFranchise]);

  const filters = useMemo<TableFilter<Lead>[]>(() => [
    statusFilter<Lead>((l) => l.status, LEAD_STATUSES),
  ], []);

  return (
    <div>
      <PageHeader title="Leads" description="Pipeline from first contact to a won order."
        actions={<Button onClick={() => setOpen(true)}><Plus className="size-4" /> New lead</Button>} />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(l) => `/leads/${l.id}`}
        searchAccessor={(l) => `${l.customer_name} ${l.lead_number} ${l.phone ?? ""}`}
        searchPlaceholder="Search leads by name, number or phone"
        filters={filters}
        emptyText="No leads yet."
      />
      <LeadFormDialog open={open} onOpenChange={setOpen} />
    </div>
  );
}
