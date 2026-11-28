"use client";

import { useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Plus, Send } from "lucide-react";
import { useMemo, useState } from "react";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { StatusBadge } from "@/components/common/StatusBadge";
import { DispatchCreateDialog } from "@/components/features/dispatch/DispatchCreateDialog";
import { Button } from "@/components/ui/button";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { DispatchOrder } from "@/lib/domain";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can, isHoRole } from "@/lib/rbac";
import { DISPATCH_STATUSES, statusFilter } from "@/lib/statuses";

const sum = (d: DispatchOrder, k: "requested_qty" | "fulfilled_qty") => d.lines.reduce((s, l) => s + l[k], 0);
const transport = (d: DispatchOrder) => d.courier_name || d.transporter_name || "";

export function DispatchManager() {
  const { data: me } = useMe();
  const warehouse = isHoRole(me?.role) || me?.role === "warehouse_manager";
  const [open, setOpen] = useState(false);
  const { data, isLoading } = useQuery({ queryKey: qk.dispatches(), queryFn: () => api.dispatch.list() });
  const rows = data?.items ?? [];

  // Resolve destination franchise names (warehouse/HO view only).
  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: () => api.franchises.list(), enabled: warehouse });
  const franchiseName = useMemo(() => {
    const m = new Map<string, string>();
    for (const f of franchisesQ.data?.items ?? []) m.set(f.id, f.name);
    return (id: string) => m.get(id) ?? "—";
  }, [franchisesQ.data]);

  const columns = useMemo<ColumnDef<DispatchOrder, unknown>[]>(() => {
    const cols: ColumnDef<DispatchOrder, unknown>[] = [
      { header: "Dispatch", cell: ({ row }) => <span className="font-medium">{row.original.dispatch_number}</span> },
    ];
    if (warehouse) {
      cols.push({ header: "Destination", cell: ({ row }) => franchiseName(row.original.franchise_id) });
    }
    cols.push(
      { header: "Items", cell: ({ row }) => {
          const d = row.original;
          return (
            <span className="text-muted-foreground tabular-nums">
              {d.lines.length} {d.lines.length === 1 ? "product" : "products"} · {sum(d, "fulfilled_qty")}/{sum(d, "requested_qty")} units
            </span>
          );
        } },
      { header: "Transport", cell: ({ row }) => {
          const d = row.original;
          const name = transport(d);
          if (!name && !d.transport_number) return "—";
          return (
            <div>
              <p>{name || "—"}</p>
              {d.transport_number && <p className="text-xs text-muted-foreground">{d.transport_number}</p>}
            </div>
          );
        } },
      { header: "Expected", cell: ({ row }) => fmtDate(row.original.expected_delivery) },
      { header: "Received", cell: ({ row }) => fmtDate(row.original.received_at) },
      { header: "Status", cell: ({ row }) => <StatusBadge status={row.original.status} /> },
    );
    return cols;
  }, [warehouse, franchiseName]);

  const filters = useMemo<TableFilter<DispatchOrder>[]>(() => [
    statusFilter<DispatchOrder>((d) => d.status, DISPATCH_STATUSES),
  ], []);

  const canSend = warehouse && can(me?.role, "dispatch:manage");
  const canRequest = !warehouse && can(me?.role, "dispatch:request");

  return (
    <div>
      <PageHeader title="Dispatch"
        description={warehouse ? "Serial-tracked stock transfers to franchises." : "Stock transfers from the central warehouse."}
        actions={
          canSend ? <Button onClick={() => setOpen(true)}><Send className="size-4" /> Send stock</Button>
          : canRequest ? <Button onClick={() => setOpen(true)}><Plus className="size-4" /> Request stock</Button>
          : undefined
        } />
      <DataTable
        columns={columns}
        data={rows}
        isLoading={isLoading}
        rowHref={(d) => `/dispatch/${d.id}`}
        searchAccessor={(d) => `${d.dispatch_number} ${transport(d)} ${d.transport_number ?? ""} ${warehouse ? franchiseName(d.franchise_id) : ""}`}
        searchPlaceholder="Search by dispatch number, transport or destination"
        filters={filters}
        emptyText="No dispatches yet."
      />
      <DispatchCreateDialog open={open} onOpenChange={setOpen} />
    </div>
  );
}
