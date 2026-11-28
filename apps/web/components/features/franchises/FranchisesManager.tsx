"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Building2, Pencil, Plus, Trash2 } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { toast } from "sonner";

import { DataTable, type TableFilter } from "@/components/common/DataTable";
import { PageHeader } from "@/components/common/PageHeader";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";
import { activeFilter } from "@/lib/statuses";
import * as valid from "@/lib/validation";
import { FRANCHISE_TYPE_LABELS, type Franchise, type FranchiseType } from "@/lib/types";

const EMPTY = {
  name: "", code: "", type: "franchise" as FranchiseType, contact_person: "",
  address: "", phone: "", email: "", gstin: "", pan: "",
};

function FranchiseFormDialog({
  open,
  onOpenChange,
  franchise,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  franchise?: Franchise | null;
}) {
  const qc = useQueryClient();
  const editing = !!franchise;
  const [form, setForm] = useState(EMPTY);

  useEffect(() => {
    if (!open) return;
    setForm(
      franchise
        ? {
            name: franchise.name,
            code: franchise.code,
            type: franchise.type,
            contact_person: franchise.contact_person ?? "",
            address: franchise.address ?? "",
            phone: franchise.phone ?? "",
            email: franchise.email ?? "",
            gstin: franchise.gstin ?? "",
            pan: franchise.pan ?? "",
          }
        : EMPTY,
    );
  }, [open, franchise]);

  const mut = useMutation({
    mutationFn: () => {
      const body = {
        name: form.name,
        type: form.type,
        contact_person: form.contact_person || null,
        address: form.address || null,
        phone: form.phone || null,
        email: form.email || null,
        gstin: form.gstin || null,
        pan: form.pan || null,
      };
      return editing
        ? api.franchises.update(franchise!.id, body)
        : api.franchises.create({ ...body, code: form.code });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.franchises });
      toast.success(editing ? "Franchise updated" : "Franchise created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{editing ? "Edit franchise" : "Create franchise"}</DialogTitle>
        </DialogHeader>
        <div className="grid gap-4 py-2">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>Name</Label>
              <Input value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} />
            </div>
            <div className="space-y-2">
              <Label>Code</Label>
              <Input
                value={form.code}
                disabled={editing}
                placeholder="CHN"
                maxLength={5}
                onChange={(e) => setForm({ ...form, code: e.target.value.toUpperCase() })}
              />
              {!editing && (
                <p className="text-xs text-muted-foreground">
                  Up to 5 letters or digits, no spaces — it prefixes every code this
                  branch generates (e.g. CHN-LD-0001).
                </p>
              )}
            </div>
          </div>
          <div className="space-y-2">
            <Label>Type</Label>
            <Select
              value={form.type}
              onValueChange={(v) => setForm({ ...form, type: v as FranchiseType })}
            >
              <SelectTrigger>
                <SelectValue placeholder="Select type" />
              </SelectTrigger>
              <SelectContent>
                {(Object.keys(FRANCHISE_TYPE_LABELS) as FranchiseType[]).map((t) => (
                  <SelectItem key={t} value={t}>{FRANCHISE_TYPE_LABELS[t]}</SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="space-y-2">
            <Label>Contact Person</Label>
            <Input
              value={form.contact_person}
              onChange={(e) => setForm({ ...form, contact_person: e.target.value })}
              placeholder="Owner / primary contact"
            />
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>GSTIN</Label>
              <Input value={form.gstin} placeholder="22AAAAA0000A1Z5"
                onChange={(e) => setForm({ ...form, gstin: valid.upperAlnum(e.target.value).slice(0, 15) })} />
            </div>
            <div className="space-y-2">
              <Label>PAN</Label>
              <Input value={form.pan} placeholder="ABCDE1234F"
                onChange={(e) => setForm({ ...form, pan: valid.upperAlnum(e.target.value).slice(0, 10) })} />
            </div>
          </div>
          <div className="space-y-2">
            <Label>Address</Label>
            <Input value={form.address} onChange={(e) => setForm({ ...form, address: e.target.value })} />
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>Phone</Label>
              <Input value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} />
            </div>
            <div className="space-y-2">
              <Label>Email</Label>
              <Input value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} />
            </div>
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button
            onClick={() => {
              if (!form.name.trim()) return toast.error("Name is required");
              const codeErr = valid.code(form.code, "Franchise code", 5, { required: !editing });
              if (codeErr) return toast.error(codeErr);
              const phoneErr = valid.phone(form.phone);
              if (phoneErr) return toast.error(phoneErr);
              const emailErr = valid.email(form.email);
              if (emailErr) return toast.error(emailErr);
              const gstErr = valid.gstin(form.gstin);
              if (gstErr) return toast.error(gstErr);
              const panErr = valid.pan(form.pan);
              if (panErr) return toast.error(panErr);
              mut.mutate();
            }}
            disabled={mut.isPending}
          >
            {mut.isPending ? "Saving…" : editing ? "Save changes" : "Create"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function DeleteDialog({
  franchise,
  onOpenChange,
}: {
  franchise: Franchise | null;
  onOpenChange: (v: boolean) => void;
}) {
  const qc = useQueryClient();
  const [confirm, setConfirm] = useState("");
  useEffect(() => setConfirm(""), [franchise]);

  const mut = useMutation({
    mutationFn: () => api.franchises.remove(franchise!.id),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: qk.franchises });
      const total = Object.values(res.wiped ?? {}).reduce((a, b) => a + b, 0);
      toast.success(`Deleted "${franchise!.name}" and ${total} related records`);
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const armed = !!franchise && confirm.trim() === franchise.code;

  return (
    <Dialog open={!!franchise} onOpenChange={(v) => !v && onOpenChange(false)}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle className="text-destructive">Delete franchise</DialogTitle>
          <DialogDescription>
            This permanently wipes <strong>{franchise?.name}</strong> and{" "}
            <strong>all of its data</strong> — every user, customer, lead, quotation, order,
            invoice, inventory unit and stock record. This cannot be undone.
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-2 py-2">
          <Label>
            Type the franchise code <span className="font-mono text-foreground">{franchise?.code}</span>{" "}
            to confirm
          </Label>
          <Input
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            placeholder={franchise?.code}
            autoFocus
          />
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button variant="destructive" disabled={!armed || mut.isPending} onClick={() => mut.mutate()}>
            {mut.isPending ? "Deleting…" : "Permanently delete"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

export function FranchisesManager() {
  const { data: me } = useMe();
  // Check the permission, not a hardcoded role — ho_executive, finance and
  // warehouse_manager can open this page but only admin may write.
  const canManage = can(me?.role, "franchise:manage");
  const { data, isLoading } = useQuery({ queryKey: qk.franchises, queryFn: api.franchises.list });

  const [formOpen, setFormOpen] = useState(false);
  const [editing, setEditing] = useState<Franchise | null>(null);
  const [deleting, setDeleting] = useState<Franchise | null>(null);

  const columns = useMemo<ColumnDef<Franchise, unknown>[]>(
    () => [
      {
        header: "Franchise",
        cell: ({ row }) => (
          <div className="flex items-center gap-3">
            <div className="grid size-9 place-items-center rounded-xl bg-primary/10 text-primary">
              <Building2 className="size-4" />
            </div>
            <div>
              <p className="font-medium">{row.original.name}</p>
              <p className="text-xs text-muted-foreground">{row.original.code}</p>
            </div>
          </div>
        ),
      },
      {
        header: "Type",
        cell: ({ row }) => (
          <Badge variant={row.original.type === "brand_shop" ? "secondary" : "outline"}>
            {FRANCHISE_TYPE_LABELS[row.original.type] ?? row.original.type}
          </Badge>
        ),
      },
      { header: "Contact", cell: ({ row }) => row.original.contact_person ?? "—" },
      { header: "Phone", cell: ({ row }) => row.original.phone ?? "—" },
      { header: "Email", cell: ({ row }) => row.original.email ?? "—" },
      {
        header: "Status",
        cell: ({ row }) =>
          row.original.is_active ? (
            <Badge className="border-emerald-200 bg-emerald-50 text-emerald-700 dark:border-emerald-900/40 dark:bg-emerald-950/40 dark:text-emerald-300">
              Active
            </Badge>
          ) : (
            <Badge variant="secondary">Inactive</Badge>
          ),
      },
    ],
    [],
  );

  const filters = useMemo<TableFilter<Franchise>[]>(
    () => [activeFilter<Franchise>((f) => f.is_active)],
    [],
  );

  return (
    <div>
      <PageHeader
        title="Franchises"
        description="Manage franchise branches across the network."
        actions={
          canManage ? (
            <Button
              onClick={() => {
                setEditing(null);
                setFormOpen(true);
              }}
            >
              <Plus className="size-4" /> New franchise
            </Button>
          ) : undefined
        }
      />
      <DataTable
        columns={columns}
        data={data?.items ?? []}
        isLoading={isLoading}
        searchAccessor={(f) => `${f.name} ${f.code} ${f.contact_person ?? ""} ${f.phone ?? ""} ${f.email ?? ""}`}
        searchPlaceholder="Search franchises"
        filters={filters}
        emptyText="No franchises yet."
        rowActions={canManage ? (f) => (
          <>
            <Button variant="ghost" size="icon-sm" title="Edit"
              onClick={() => { setEditing(f); setFormOpen(true); }}>
              <Pencil className="size-4" />
            </Button>
            <Button variant="ghost" size="icon-sm" title="Delete"
              className="text-muted-foreground hover:text-destructive"
              onClick={() => setDeleting(f)}>
              <Trash2 className="size-4" />
            </Button>
          </>
        ) : undefined}
      />
      <FranchiseFormDialog open={formOpen} onOpenChange={setFormOpen} franchise={editing} />
      <DeleteDialog franchise={deleting} onOpenChange={() => setDeleting(null)} />
    </div>
  );
}
