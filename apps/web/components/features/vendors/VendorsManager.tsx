"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Archive, ChevronDown, ChevronRight, Pencil, Plus } from "lucide-react";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { VendorFormDialog } from "@/components/features/vendors/VendorFormDialog";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Vendor } from "@/lib/domain";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { activeFilter } from "@/lib/statuses";

export function VendorsManager() {
  const qc = useQueryClient();
  const { data: me } = useMe();
  const canManage = can(me?.role, "vendor:manage");

  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<Vendor | undefined>(undefined);
  const [archiving, setArchiving] = useState<Vendor | null>(null);
  const [showArchived, setShowArchived] = useState(false);

  const { data, isLoading } = useQuery({
    queryKey: qk.vendors(),
    queryFn: () => api.vendors.list(),
  });

  const archived = useMutation({
    mutationFn: (id: string) => api.vendors.archive(id),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ["vendors"] }); toast.success("Vendor archived"); },
  });

  const { data: archivedData, isLoading: archivedLoading } = useQuery({
    queryKey: qk.vendors({ archived_only: true }),
    queryFn: () => api.vendors.list({ archived_only: true }),
    enabled: showArchived,
  });

  const columns = useMemo<ColumnDef<Vendor, unknown>[]>(() => [
    {
      header: "Vendor",
      cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.name}</p>
          <p className="font-mono text-xs text-muted-foreground">{row.original.code}</p>
        </div>
      ),
    },
    { header: "Contact", cell: ({ row }) => row.original.contact_person ?? "—" },
    { header: "Phone", cell: ({ row }) => row.original.phone ?? "—" },
    { header: "Email", cell: ({ row }) => row.original.email ?? "—" },
    { header: "GSTIN", cell: ({ row }) => row.original.gstin ?? "—" },
    { header: "Status", cell: ({ row }) =>
        row.original.is_active ? <Badge variant="secondary">Active</Badge> : <Badge variant="outline">Inactive</Badge> },
  ], []);

  const archivedColumns = useMemo<ColumnDef<Vendor, unknown>[]>(() => [
    {
      header: "Vendor",
      cell: ({ row }) => (
        <div>
          <p className="font-medium">{row.original.name}</p>
          <p className="font-mono text-xs text-muted-foreground">{row.original.code}</p>
        </div>
      ),
    },
    { header: "Contact", cell: ({ row }) => row.original.contact_person ?? "—" },
    { header: "Email", cell: ({ row }) => row.original.email ?? "—" },
    { header: "GSTIN", cell: ({ row }) => row.original.gstin ?? "—" },
    { header: "Archived", cell: ({ row }) => <span className="tabular-nums">{fmtDate(row.original.archived_at)}</span> },
  ], []);

  const filters = useMemo<TableFilter<Vendor>[]>(() => [
    activeFilter<Vendor>((v) => v.is_active),
  ], []);

  return (
    <div>
      <PageHeader
        title="Vendors"
        description="Suppliers for procurement, with their contact and tax details."
        actions={canManage
          ? <Button onClick={() => { setEditing(undefined); setOpen(true); }}><Plus className="size-4" /> New vendor</Button>
          : undefined}
      />
      <DataTable
        columns={columns}
        data={data?.items ?? []}
        isLoading={isLoading}
        searchAccessor={(v) => `${v.name} ${v.code} ${v.contact_person ?? ""} ${v.email ?? ""} ${v.gstin ?? ""}`}
        searchPlaceholder="Search vendors"
        filters={filters}
        emptyText="No vendors yet."
        rowActions={canManage ? (v) => (
          <>
            <Button variant="ghost" size="icon-sm" title="Edit"
              onClick={() => { setEditing(v); setOpen(true); }}>
              <Pencil className="size-4" />
            </Button>
            <Button variant="ghost" size="icon-sm" title="Archive"
              className="text-muted-foreground hover:text-destructive"
              onClick={() => setArchiving(v)}>
              <Archive className="size-4" />
            </Button>
          </>
        ) : undefined}
      />

      <div className="mt-4">
        <button
          type="button"
          onClick={() => setShowArchived((v) => !v)}
          className="flex w-full items-center justify-between rounded-2xl border border-border bg-card px-4 py-3 text-sm font-medium text-muted-foreground transition-colors hover:bg-muted/40"
          aria-expanded={showArchived}
        >
          <span>
            Archived vendors{showArchived && archivedData ? ` (${archivedData.total})` : ""}
          </span>
          {showArchived ? <ChevronDown className="size-4" /> : <ChevronRight className="size-4" />}
        </button>
        {showArchived && (
          <div className="mt-3 opacity-75">
            <DataTable
              columns={archivedColumns}
              data={archivedData?.items ?? []}
              isLoading={archivedLoading}
              searchAccessor={(v) => `${v.name} ${v.code} ${v.contact_person ?? ""} ${v.email ?? ""} ${v.gstin ?? ""}`}
              searchPlaceholder="Search archived vendors"
              emptyText="No archived vendors."
            />
          </div>
        )}
      </div>

      <VendorFormDialog open={open} onOpenChange={setOpen} vendor={editing} />
      <ConfirmDialog
        open={!!archiving}
        onOpenChange={(v) => { if (!v) setArchiving(null); }}
        title={`Archive ${archiving?.name ?? "vendor"}?`}
        description="Archive this vendor? It will be hidden from lists and can no longer be edited, but stays on record for existing purchase orders."
        confirmLabel="Archive vendor"
        destructive
        onConfirm={async () => { if (archiving) await archived.mutateAsync(archiving.id); }}
      />
    </div>
  );
}
