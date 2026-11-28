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
import { type ProductType } from "@/lib/types";

import { ProductTypeFormDialog } from "./ProductTypeFormDialog";

export function ProductTypesManager() {
  const { data: me } = useMe();
  // Read-only roles reach this page too — hide every write affordance.
  const canManage = can(me?.role, "product_type:manage");
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({
    queryKey: qk.productTypes,
    queryFn: api.productTypes.list,
  });

  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<ProductType | null>(null);
  const [deleting, setDeleting] = useState<ProductType | null>(null);

  const del = useMutation({
    mutationFn: (id: string) => api.productTypes.remove(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.productTypes });
      toast.success("Product type deleted");
    },
  });

  const columns = useMemo<ColumnDef<ProductType, unknown>[]>(
    () => [
      {
        header: "Name",
        accessorKey: "name",
        cell: ({ row }) => <span className="font-medium">{row.original.name}</span>,
      },
      {
        header: "Fields",
        cell: ({ row }) => {
          const fs = row.original.fields;
          const reqs = fs.filter((f) => (f.group ?? "requirement") === "requirement");
          const reads = fs.filter((f) => f.group === "reading");
          if (fs.length === 0) return <span className="text-muted-foreground">—</span>;
          return (
            <div className="flex flex-wrap gap-1">
              {reqs.map((f) => (
                <Badge key={f.id ?? f.name} variant="secondary">
                  {f.name}
                  <span className="ml-1 text-muted-foreground">·{f.datatype}</span>
                </Badge>
              ))}
              {reads.map((f) => (
                <Badge key={f.id ?? f.name} variant="outline">
                  {f.name}
                  <span className="ml-1 text-muted-foreground">·reading</span>
                </Badge>
              ))}
            </div>
          );
        },
      },
      {
        header: "Qty",
        cell: ({ row }) => (row.original.qty_enabled ? "Yes" : "No"),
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

  const filters = useMemo<TableFilter<ProductType>[]>(
    () => [activeFilter<ProductType>((t) => t.is_active)],
    [],
  );

  return (
    <div>
      <PageHeader
        title="Product Types"
        description="Configure the end-user products sales can quote, their fields, and value-based lead routing."
        actions={canManage ? (
          <Button
            onClick={() => {
              setEditing(null);
              setOpen(true);
            }}
          >
            <Plus className="size-4" /> New product type
          </Button>
        ) : undefined}
      />
      <DataTable
        columns={columns}
        data={data ?? []}
        isLoading={isLoading}
        searchAccessor={(t) => t.name}
        searchPlaceholder="Search product types"
        filters={filters}
        emptyText="No product types yet."
        rowActions={!canManage ? undefined : (t) => (
          <>
            <Button variant="ghost" size="icon-sm" title="Edit"
              onClick={() => { setEditing(t); setOpen(true); }}>
              <Pencil className="size-4" />
            </Button>
            <Button variant="ghost" size="icon-sm" title="Delete"
              className="text-muted-foreground hover:text-destructive"
              onClick={() => setDeleting(t)}>
              <Trash2 className="size-4" />
            </Button>
          </>
        )}
      />
      <ProductTypeFormDialog open={open} onOpenChange={setOpen} productType={editing} />
      <ConfirmDialog
        open={!!deleting}
        onOpenChange={(v) => { if (!v) setDeleting(null); }}
        title={`Delete ${deleting?.name ?? "product type"}?`}
        description="This permanently removes the product type. Types already assigned to products can't be deleted — deactivate them instead."
        confirmLabel="Delete product type"
        destructive
        onConfirm={async () => { if (deleting) await del.mutateAsync(deleting.id); }}
      />
    </div>
  );
}
