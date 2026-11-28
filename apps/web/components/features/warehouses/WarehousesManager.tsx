"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { type ColumnDef } from "@tanstack/react-table";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/common/ConfirmDialog";
import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { Warehouse } from "@/lib/domain";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { activeFilter } from "@/lib/statuses";
import * as valid from "@/lib/validation";

const EMPTY = {
  name: "", address: "", contact_person: "", phone: "", email: "", gstin: "", pan: "",
};

/** Warehouse master list. Reference data only — stock remains one central pool
 *  and nothing is scoped to a warehouse; it just supplies an address to stamp
 *  onto a purchase order (delivery) or a dispatch (source). */
export function WarehousesManager() {
  const { data: me } = useMe();
  const canManage = can(me?.role, "warehouse:manage");
  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<Warehouse | undefined>(undefined);
  const [deleting, setDeleting] = useState<Warehouse | null>(null);
  const qc = useQueryClient();

  const { data, isLoading } = useQuery({
    queryKey: qk.warehouses(),
    queryFn: () => api.warehouses.list(),
  });

  const remove = useMutation({
    mutationFn: () => api.warehouses.remove(deleting!.id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["warehouses"] });
      toast.success("Warehouse removed");
      setDeleting(null);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const columns = useMemo<ColumnDef<Warehouse, unknown>[]>(() => [
    { header: "Code", cell: ({ row }) => <span className="font-mono text-xs">{row.original.code}</span> },
    { header: "Name", cell: ({ row }) => <span className="font-medium">{row.original.name}</span> },
    { header: "Address", cell: ({ row }) => row.original.address ?? "—" },
    { header: "Contact", cell: ({ row }) => row.original.contact_person ?? "—" },
    { header: "Phone", cell: ({ row }) => row.original.phone ?? "—" },
    { header: "GSTIN", cell: ({ row }) => row.original.gstin ?? "—" },
    { header: "PAN", cell: ({ row }) => row.original.pan ?? "—" },
    {
      header: "Status",
      cell: ({ row }) => (
        <Badge variant={row.original.is_active ? "default" : "secondary"}>
          {row.original.is_active ? "Active" : "Inactive"}
        </Badge>
      ),
    },
  ], []);

  const filters = useMemo<TableFilter<Warehouse>[]>(() => [activeFilter<Warehouse>((w) => w.is_active)], []);

  return (
    <div>
      <PageHeader
        title="Warehouses"
        description="Your warehouse sites and their tax details. Used when raising a purchase order or a dispatch; stock itself stays in one central pool."
        actions={canManage
          ? <Button onClick={() => { setEditing(undefined); setOpen(true); }}><Plus className="size-4" /> New warehouse</Button>
          : undefined}
      />
      <DataTable
        columns={columns}
        data={data?.items ?? []}
        isLoading={isLoading}
        searchAccessor={(w) => `${w.name} ${w.code} ${w.contact_person ?? ""} ${w.address ?? ""} ${w.gstin ?? ""}`}
        searchPlaceholder="Search warehouses"
        filters={filters}
        emptyText="No warehouses yet."
        rowActions={canManage ? (w) => (
          <>
            <Button variant="ghost" size="icon-sm" title="Edit"
              onClick={() => { setEditing(w); setOpen(true); }}>
              <Pencil className="size-4" />
            </Button>
            <Button variant="ghost" size="icon-sm" title="Remove"
              className="text-muted-foreground hover:text-destructive"
              onClick={() => setDeleting(w)}>
              <Trash2 className="size-4" />
            </Button>
          </>
        ) : undefined}
      />

      <WarehouseFormDialog open={open} onOpenChange={setOpen} warehouse={editing} />
      <ConfirmDialog
        open={!!deleting}
        onOpenChange={(v) => { if (!v) setDeleting(null); }}
        title={`Remove ${deleting?.name ?? "warehouse"}?`}
        description="Purchase orders and dispatches already raised keep the address stamped on them."
        confirmLabel="Remove"
        destructive
        onConfirm={() => remove.mutate()}
      />
    </div>
  );
}

function WarehouseFormDialog({
  open, onOpenChange, warehouse,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  warehouse?: Warehouse;
}) {
  const qc = useQueryClient();
  const [f, setF] = useState(EMPTY);
  const editing = !!warehouse;

  useEffect(() => {
    if (!open) return;
    setF(warehouse
      ? {
          name: warehouse.name,
          address: warehouse.address ?? "",
          contact_person: warehouse.contact_person ?? "",
          phone: warehouse.phone ?? "",
          email: warehouse.email ?? "",
          gstin: warehouse.gstin ?? "",
          pan: warehouse.pan ?? "",
        }
      : EMPTY);
  }, [open, warehouse]);

  const set = (k: keyof typeof EMPTY) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
    setF((s) => ({ ...s, [k]: e.target.value }));

  const mut = useMutation({
    mutationFn: () => {
      const body = {
        name: f.name.trim(),
        address: f.address.trim() || null,
        contact_person: f.contact_person.trim() || null,
        phone: f.phone.trim() || null,
        email: f.email.trim() || null,
        gstin: f.gstin.trim() || null,
        pan: f.pan.trim() || null,
      };
      return editing ? api.warehouses.update(warehouse!.id, body) : api.warehouses.create(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["warehouses"] });
      toast.success(editing ? "Warehouse updated" : "Warehouse created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (!f.name.trim()) return toast.error("Name is required");
    for (const err of [
      valid.phone(f.phone), valid.email(f.email), valid.gstin(f.gstin), valid.pan(f.pan),
    ]) {
      if (err) return toast.error(err);
    }
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{editing ? "Edit warehouse" : "New warehouse"}</DialogTitle>
        </DialogHeader>
        <div className="grid gap-4 py-2 sm:grid-cols-2">
          <div className="space-y-2 sm:col-span-2">
            <Label>Name</Label>
            <Input value={f.name} onChange={set("name")} placeholder="Chennai central warehouse" />
          </div>
          {editing && (
            <div className="space-y-2 sm:col-span-2">
              <Label>Code</Label>
              <div className="rounded-xl border border-border bg-muted/40 px-3 py-2 font-mono text-sm text-muted-foreground">
                {warehouse!.code} — generated automatically.
              </div>
            </div>
          )}
          <div className="space-y-2 sm:col-span-2">
            <Label>Address</Label>
            <Textarea value={f.address} onChange={set("address")} placeholder="Address here..." />
          </div>
          <div className="space-y-2"><Label>Contact person</Label><Input value={f.contact_person} onChange={set("contact_person")} /></div>
          <div className="space-y-2"><Label>Phone</Label><Input value={f.phone} onChange={set("phone")} placeholder="9876543210" /></div>
          <div className="space-y-2 sm:col-span-2"><Label>Email</Label><Input type="email" value={f.email} onChange={set("email")} placeholder="name@example.com" /></div>
          <div className="space-y-2">
            <Label>GSTIN</Label>
            <Input value={f.gstin} placeholder="22AAAAA0000A1Z5"
              onChange={(e) => setF((s) => ({ ...s, gstin: valid.upperAlnum(e.target.value).slice(0, 15) }))} />
          </div>
          <div className="space-y-2">
            <Label>PAN</Label>
            <Input value={f.pan} placeholder="ABCDE1234F"
              onChange={(e) => setF((s) => ({ ...s, pan: valid.upperAlnum(e.target.value).slice(0, 10) }))} />
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : editing ? "Save changes" : "Create"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
