"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Plus } from "lucide-react";
import { useMemo, useState } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { SupportCaseFormDialog } from "@/components/features/support-cases/SupportCaseFormDialog";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { SupportCase } from "@/lib/domain";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";
import { statusFilter } from "@/lib/statuses";

const SUPPORT_CASE_STATUSES = ["open", "in_progress", "resolved"] as const;

export function SupportCasesManager() {
  const { data: me } = useMe();
  const [open, setOpen] = useState(false);
  const { data, isLoading } = useQuery({ queryKey: qk.supportCases(), queryFn: () => api.supportCases.list() });
  const rows = data?.items ?? [];

  // HO / all-franchises agents see cases across franchises → show the franchise column.
  const crossFranchise = isHoRole(me?.role) || !me?.franchise_id;

  const columns = useMemo<ColumnDef<SupportCase, unknown>[]>(() => {
    const cols: ColumnDef<SupportCase, unknown>[] = [
      { header: "Case", cell: ({ row }) => (
          <div>
            <p className="font-medium">{row.original.subject}</p>
            <p className="text-xs text-muted-foreground">{row.original.case_number}</p>
          </div>
        ) },
      { header: "Customer", cell: ({ row }) => row.original.display_customer_name ?? "—" },
      { header: "Assigned to", cell: ({ row }) => row.original.assigned_to_name ?? "Unassigned" },
    ];
    if (crossFranchise) {
      cols.push({ header: "Franchise", cell: ({ row }) => row.original.franchise_name
        ? <Badge variant="secondary">{row.original.franchise_name}</Badge>
        : <span className="text-muted-foreground">—</span> });
    }
    cols.push({ header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> });
    return cols;
  }, [crossFranchise]);

  const filters = useMemo<TableFilter<SupportCase>[]>(() => [
    statusFilter<SupportCase>((c) => c.status, SUPPORT_CASE_STATUSES),
  ], []);

  return (
    <div>
      <PageHeader title="Support Cases" description="Customer queries and complaints, routed to an agent."
        actions={can(me?.role, "support_case:manage") && <Button onClick={() => setOpen(true)}><Plus className="size-4" /> New case</Button>} />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(c) => `/support-cases/${c.id}`}
        searchAccessor={(c) => `${c.case_number} ${c.subject} ${c.display_customer_name ?? ""} ${c.assigned_to_name ?? ""}`}
        searchPlaceholder="Search support cases"
        filters={filters}
        emptyText="No support cases yet."
      />
      <SupportCaseFormDialog open={open} onOpenChange={setOpen} />
    </div>
  );
}
