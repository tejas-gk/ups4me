"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Inbox, Plus } from "lucide-react";
import Link from "next/link";
import { useMemo } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { FranchiseBadge } from "@/components/common/FranchiseBadge";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { ServiceRequest } from "@/lib/domain";
import { fmtDate, humanize } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";
import { SERVICE_PRIORITIES, SERVICE_STATUSES, statusFilter } from "@/lib/statuses";

export function ServiceManager() {
  const { data: me } = useMe();
  const showFranchise = isHoRole(me?.role);
  const { data, isLoading } = useQuery({ queryKey: qk.services(), queryFn: () => api.services.list() });
  const rows = data?.items ?? [];

  const columns = useMemo<ColumnDef<ServiceRequest, unknown>[]>(() => [
    { header: "Request", cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.customer.name}</p>
          <p className="text-xs text-muted-foreground">
            {row.original.service_number}
            {row.original.coverage_type !== "none" ? ` · ${humanize(row.original.coverage_type)}` : ""}
          </p>
        </div>
      ) },
    { header: "Type", cell: ({ row }) => humanize(row.original.service_type) },
    { header: "Priority", cell: ({ row }) => <StatusBadge status={row.original.priority} /> },
    { header: "Technician", cell: ({ row }) => row.original.technician?.full_name ?? "Unassigned" },
    { header: "Scheduled", cell: ({ row }) => fmtDate(row.original.scheduled_at) },
    { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
    ...(showFranchise
      ? [{ header: "Franchise", cell: ({ row }) => <FranchiseBadge name={row.original.franchise_name} /> }] as ColumnDef<ServiceRequest, unknown>[]
      : []),
  ], [showFranchise]);

  const filters = useMemo<TableFilter<ServiceRequest>[]>(() => [
    statusFilter<ServiceRequest>((s) => s.status, SERVICE_STATUSES),
    statusFilter<ServiceRequest>((s) => s.priority, SERVICE_PRIORITIES, { id: "priority", label: "Priority" }),
  ], []);

  return (
    <div>
      <PageHeader title="Service Requests" description="Post-sale repairs, warranty claims and spare-part jobs."
        actions={<>
          {can(me?.role, "service:assign") && <Button asChild><Link href="/service/new"><Plus className="size-4" /> New request</Link></Button>}
          {can(me?.role, "spare_part:approve") && <Button variant="outline" asChild><Link href="/service/inbox"><Inbox className="size-4" /> Review queue</Link></Button>}
        </>} />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(s) => `/service/${s.id}`}
        searchAccessor={(s) => `${s.service_number} ${s.customer.name}`}
        searchPlaceholder="Search service requests"
        filters={filters}
        emptyText="No service requests yet."
      />
    </div>
  );
}
