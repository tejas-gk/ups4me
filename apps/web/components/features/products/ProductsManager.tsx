"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { type ColumnDef } from "@tanstack/react-table";
import { Archive, ChevronDown, ChevronRight, Pencil, Plus } from "lucide-react";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { fmtDate, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { activeFilter } from "@/lib/statuses";
import { type Product } from "@/lib/types";

import { ProductFormDialog } from "./ProductFormDialog";

export function ProductsManager() {
  const { data: me } = useMe();
  // Read-only roles reach this page too — hide every write affordance.
  const canManage = can(me?.role, "product:manage");
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({ queryKey: qk.products(), queryFn: () => api.products.list() });
  const { data: types } = useQuery({ queryKey: qk.productTypes, queryFn: api.productTypes.list });

  const typeName = useMemo(() => {
    const m = new Map<string, string>();
    for (const t of types ?? []) m.set(t.id, t.name);
    return m;
  }, [types]);

  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<Product | null>(null);
  const [archiving, setArchiving] = useState<Product | null>(null);
  const [showArchived, setShowArchived] = useState(false);

  const archived = useMutation({
    mutationFn: (id: string) => api.products.archive(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["admin", "products"] }); toast.success("Product archived"); },
  });

  const { data: archivedData, isLoading: archivedLoading } = useQuery({
    queryKey: ["admin", "products", "archived"],
    queryFn: () => api.products.archived(),
    enabled: showArchived,
  });

  const columns = useMemo<ColumnDef<Product, unknown>[]>(() => [
    { header: "Code", cell: ({ row }) => <span className="font-mono text-xs">{row.original.code}</span> },
    { header: "Name", cell: ({ row }) => <span className="font-medium">{row.original.name}</span> },
    { header: "Type", cell: ({ row }) => {
        const id = row.original.product_type_id;
        if (!id) return <Badge variant="outline">Unassigned</Badge>;
        return <Badge variant="secondary">{typeName.get(id) ?? "—"}</Badge>;
      } },
    { header: "Brand", cell: ({ row }) =>
        row.original.is_own_brand
          ? <Badge variant="secondary">UPS4ME</Badge>
          : <span className="text-muted-foreground">{row.original.brand ?? "Vendor"}</span> },
    { header: "Warranty", cell: ({ row }) => `${row.original.warranty_months} mo` },
    { header: "Stock", cell: ({ row }) => <span className="tabular-nums">{row.original.current_stock}</span> },
    { header: "Price (excl. GST)", cell: ({ row }) => <span className="tabular-nums">{money(row.original.mrp)}</span> },
    { header: "Status", cell: ({ row }) =>
        row.original.is_active ? <Badge variant="secondary">Active</Badge> : <Badge variant="outline">Inactive</Badge> },
  ], [typeName]);

  const archivedColumns = useMemo<ColumnDef<Product, unknown>[]>(() => [
    { header: "Code", cell: ({ row }) => <span className="font-mono text-xs">{row.original.code}</span> },
    { header: "Name", cell: ({ row }) => <span className="font-medium">{row.original.name}</span> },
    { header: "Type", cell: ({ row }) => {
        const id = row.original.product_type_id;
        if (!id) return <Badge variant="outline">Unassigned</Badge>;
        return <Badge variant="secondary">{typeName.get(id) ?? "—"}</Badge>;
      } },
    { header: "Price (excl. GST)", cell: ({ row }) => <span className="tabular-nums">{money(row.original.mrp)}</span> },
    { header: "Archived", cell: ({ row }) => <span className="tabular-nums">{fmtDate(row.original.archived_at)}</span> },
  ], [typeName]);

  const filters = useMemo<TableFilter<Product>[]>(() => [
    activeFilter<Product>((p) => p.is_active),
    ...(types && types.length
      ? [{
          id: "type",
          label: "Type",
          options: types.map((t) => ({ value: t.id, label: t.name })),
          test: (p: Product, v: string) => p.product_type_id === v,
        } satisfies TableFilter<Product>]
      : []),
  ], [types]);

  return (
    <div>
      <PageHeader
        title="Products"
        description="The catalog sales can quote. Assign each product a type (its reading fields drive the technician's commissioning report) and a default warranty."
        actions={canManage ? (
          <Button onClick={() => { setEditing(null); setOpen(true); }}>
            <Plus className="size-4" /> New product
          </Button>
        ) : undefined}
      />
      <DataTable
        columns={columns}
        data={data?.items ?? []}
        isLoading={isLoading}
        searchAccessor={(p) => `${p.code} ${p.name} ${p.brand ?? ""}`}
        searchPlaceholder="Search products by name, code or brand"
        filters={filters}
        emptyText="No products yet."
        rowActions={!canManage ? undefined : (p) => (
          <>
            <Button variant="ghost" size="icon-sm" title="Edit"
              onClick={() => { setEditing(p); setOpen(true); }}>
              <Pencil className="size-4" />
            </Button>
            <Button variant="ghost" size="icon-sm" title="Archive"
              className="text-muted-foreground hover:text-destructive"
              onClick={() => setArchiving(p)}>
              <Archive className="size-4" />
            </Button>
          </>
        )}
      />

      <div className="mt-4">
        <button
          type="button"
          onClick={() => setShowArchived((v) => !v)}
          className="flex w-full items-center justify-between rounded-2xl border border-border bg-card px-4 py-3 text-sm font-medium text-muted-foreground transition-colors hover:bg-muted/40"
          aria-expanded={showArchived}
        >
          <span>
            Archived products{showArchived && archivedData ? ` (${archivedData.total})` : ""}
          </span>
          {showArchived ? <ChevronDown className="size-4" /> : <ChevronRight className="size-4" />}
        </button>
        {showArchived && (
          <div className="mt-3 opacity-75">
            <DataTable
              columns={archivedColumns}
              data={archivedData?.items ?? []}
              isLoading={archivedLoading}
              searchAccessor={(p) => `${p.code} ${p.name} ${p.brand ?? ""}`}
              searchPlaceholder="Search archived products"
              emptyText="No archived products."
            />
          </div>
        )}
      </div>

      <ProductFormDialog open={open} onOpenChange={setOpen} product={editing} productTypes={types ?? []} />
      <ConfirmDialog
        open={!!archiving}
        onOpenChange={(v) => { if (!v) setArchiving(null); }}
        title={`Archive ${archiving?.name ?? "product"}?`}
        description="Archive this product? It will be hidden from lists and can no longer be edited, but stays on record for existing orders/quotations."
        confirmLabel="Archive product"
        destructive
        onConfirm={async () => { if (archiving) await archived.mutateAsync(archiving.id); }}
      />
    </div>
  );
}
