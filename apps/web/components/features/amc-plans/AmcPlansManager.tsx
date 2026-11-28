"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { type ColumnDef } from "@tanstack/react-table";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { activeFilter } from "@/lib/statuses";
import { type AmcPlan } from "@/lib/types";

import { AmcPlanFormDialog } from "./AmcPlanFormDialog";

const inr = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  maximumFractionDigits: 0,
});

export function AmcPlansManager() {
  const { data: me } = useMe();
  // Read-only roles reach this page too — hide every write affordance.
  const canManage = can(me?.role, "amc_plan:manage");
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({
    queryKey: qk.amcPlans,
    queryFn: api.amcPlans.list,
  });

  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<AmcPlan | null>(null);
  const [deleting, setDeleting] = useState<AmcPlan | null>(null);

  const del = useMutation({
    mutationFn: (id: string) => api.amcPlans.remove(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.amcPlans });
      toast.success("AMC plan deleted");
    },
  });

  const columns = useMemo<ColumnDef<AmcPlan, unknown>[]>(
    () => [
      {
        header: "Plan",
        accessorKey: "name",
        cell: ({ row }) => <span className="font-medium">{row.original.name}</span>,
      },
      {
        header: "Duration",
        cell: ({ row }) => `${row.original.months} mo`,
      },
      {
        header: "Visits",
        cell: ({ row }) => row.original.visits_included,
      },
      {
        header: "Cost",
        cell: ({ row }) => inr.format(row.original.cost),
      },
      {
        header: "Status",
        cell: ({ row }) =>
          row.original.is_active ? (
            <Badge variant="secondary">Active</Badge>
          ) : (
            <Badge variant="outline">Inactive</Badge>
          ),
      },
    ],
    [],
  );

  const filters = useMemo<TableFilter<AmcPlan>[]>(
    () => [activeFilter<AmcPlan>((p) => p.is_active)],
    [],
  );

  return (
    <div>
      <PageHeader
        title="AMC Plans"
        description="Define the annual-maintenance contracts a technician can sell — duration, included visits, cost, and any plan parameters."
        actions={canManage ? (
          <Button
            onClick={() => {
              setEditing(null);
              setOpen(true);
            }}
          >
            <Plus className="size-4" /> New AMC plan
          </Button>
        ) : undefined}
      />
      <DataTable
        columns={columns}
        data={data ?? []}
        isLoading={isLoading}
        searchAccessor={(p) => p.name}
        searchPlaceholder="Search plans"
        filters={filters}
        emptyText="No AMC plans yet."
        rowActions={!canManage ? undefined : (p) => (
          <>
            <Button variant="ghost" size="icon-sm" title="Edit"
              onClick={() => { setEditing(p); setOpen(true); }}>
              <Pencil className="size-4" />
            </Button>
            <Button variant="ghost" size="icon-sm" title="Delete"
              className="text-muted-foreground hover:text-destructive"
              onClick={() => setDeleting(p)}>
              <Trash2 className="size-4" />
            </Button>
          </>
        )}
      />
      <AmcPlanFormDialog open={open} onOpenChange={setOpen} plan={editing} />
      <ConfirmDialog
        open={!!deleting}
        onOpenChange={(v) => { if (!v) setDeleting(null); }}
        title={`Delete ${deleting?.name ?? "AMC plan"}?`}
        description="This permanently removes the AMC plan. Plans already sold to customers can't be deleted — deactivate them instead."
        confirmLabel="Delete plan"
        destructive
        onConfirm={async () => { if (deleting) await del.mutateAsync(deleting.id); }}
      />
    </div>
  );
}
