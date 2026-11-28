"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Plus, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { SearchSelect } from "@/components/common/SearchSelect";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";

interface Line { product_id: string; quantity: number }

/** Create a stock request / direct dispatch — or, with `editId`, amend the lines
 * of one that is still awaiting approval (the server enforces that window). */
export function DispatchCreateDialog({ open, onOpenChange, editId }: {
  open: boolean; onOpenChange: (v: boolean) => void; editId?: string;
}) {
  const qc = useQueryClient();
  const { data: me } = useMe();
  const warehouse = isHoRole(me?.role) || me?.role === "warehouse_manager";
  const editing = !!editId;

  const [franchiseId, setFranchiseId] = useState("");
  const [warehouseId, setWarehouseId] = useState("");
  const [lines, setLines] = useState<Line[]>([{ product_id: "", quantity: 1 }]);

  const productsQ = useQuery({
    queryKey: qk.productsFull({ active: 1 }),
    queryFn: () => api.productsFull.list({ active_only: true, page_size: 100 }),
    enabled: open,
  });
  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: api.franchises.list, enabled: open && warehouse && !editing });
  const warehousesQ = useQuery({ queryKey: qk.warehouses({ active: 1 }), queryFn: () => api.warehouses.list({ active_only: true }), enabled: open && warehouse });
  const existingQ = useQuery({ queryKey: qk.dispatch(editId ?? ""), queryFn: () => api.dispatch.get(editId!), enabled: open && editing });

  // Hydrate from the request being amended.
  useEffect(() => {
    const d = existingQ.data;
    if (!d) return;
    setFranchiseId(d.franchise_id);
    setWarehouseId(d.warehouse_id ?? "");
    setLines(d.lines.length
      ? d.lines.map((l) => ({ product_id: l.product_id ?? "", quantity: l.requested_qty }))
      : [{ product_id: "", quantity: 1 }]);
  }, [existingQ.data]);

  const reset = () => { setFranchiseId(""); setWarehouseId(""); setLines([{ product_id: "", quantity: 1 }]); };

  const mut = useMutation({
    mutationFn: () => {
      const payload = lines.filter((l) => l.product_id).map((l) => ({ product_id: l.product_id, quantity: l.quantity }));
      if (editing) return api.dispatch.update(editId!, { lines: payload, warehouse_id: warehouseId || null });
      return warehouse
        ? api.dispatch.direct({ franchise_id: franchiseId, lines: payload, warehouse_id: warehouseId || null })
        : api.dispatch.request({ lines: payload });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["dispatches"] });
      if (editing) qc.invalidateQueries({ queryKey: qk.dispatch(editId!) });
      toast.success(editing ? "Request updated" : warehouse ? "Dispatch created" : "Stock requested");
      onOpenChange(false);
      if (!editing) reset();
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const products = productsQ.data?.items ?? [];
  const productOptions = products.map((p) => ({
    value: p.id,
    label: p.name,
    sub: p.current_stock > 0 ? `${p.code} · ${p.current_stock} in HO stock` : `${p.code} · out of stock`,
  }));
  // Soft cap for the warehouse (direct dispatch) path: warn — don't block — when a
  // requested quantity exceeds central HO stock, mirroring the mobile dispatch_create screen.
  const stockById = new Map(products.map((p) => [p.id, p.current_stock]));
  const hasLine = lines.some((l) => l.product_id);

  function submit() {
    if (!editing && warehouse && !franchiseId) return toast.error("Choose a destination franchise");
    if (!hasLine) return toast.error("Add at least one product");
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>
            {editing ? `Edit ${existingQ.data?.dispatch_number ?? "request"}` : warehouse ? "Send stock" : "Request stock"}
          </DialogTitle>
          <DialogDescription>
            {editing
              ? "Change the products and quantities. Only possible while the request is awaiting approval."
              : warehouse ? "Transfer serial-tracked stock to a franchise." : "Request stock from the central warehouse."}
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-4">
          {warehouse && !editing && (
            <div className="space-y-2">
              <Label>Destination franchise</Label>
              <SearchSelect options={(franchisesQ.data?.items ?? []).map((fr) => ({ value: fr.id, label: fr.name }))}
                value={franchiseId || null} onChange={setFranchiseId}
                placeholder="Choose franchise" searchPlaceholder="Search franchises…" />
            </div>
          )}
          {warehouse && (
            <div className="space-y-2">
              <Label>Ship from warehouse</Label>
              <SearchSelect options={(warehousesQ.data?.items ?? []).map((w) => ({ value: w.id, label: w.name, sub: w.code }))}
                value={warehouseId || null} onChange={setWarehouseId}
                placeholder="Choose warehouse" searchPlaceholder="Search warehouses…" />
              <p className="text-xs text-muted-foreground">
                {(warehousesQ.data?.items ?? []).find((w) => w.id === warehouseId)?.address}
              </p>
            </div>
          )}
          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <Label>Products</Label>
              <Button type="button" variant="ghost" size="sm" onClick={() => setLines((l) => [...l, { product_id: "", quantity: 1 }])}>
                <Plus className="size-4" /> Add
              </Button>
            </div>
            {lines.map((l, i) => {
              const stock = l.product_id ? stockById.get(l.product_id) : undefined;
              const overStock = warehouse && stock !== undefined && l.quantity > stock;
              return (
                <div key={i} className="space-y-1">
                  <div className="flex items-center gap-2">
                    <div className="flex-1">
                      <SearchSelect options={productOptions} value={l.product_id || null}
                        onChange={(v) => setLines((ls) => ls.map((x, idx) => idx === i ? { ...x, product_id: v } : x))}
                        placeholder="Product" searchPlaceholder="Search products…" />
                    </div>
                    <Input type="number" min={1} value={l.quantity} className="w-20"
                      onChange={(e) => setLines((ls) => ls.map((x, idx) => idx === i ? { ...x, quantity: Math.max(1, Number(e.target.value) || 1) } : x))} />
                    <Button type="button" variant="ghost" size="icon" onClick={() => setLines((ls) => ls.length > 1 ? ls.filter((_, idx) => idx !== i) : ls)}>
                      <Trash2 className="size-4 text-muted-foreground" />
                    </Button>
                  </div>
                  {overStock && (
                    <p className="pl-1 text-xs text-amber-600 dark:text-amber-400">
                      Only {stock} in HO stock — exceeds available quantity.
                    </p>
                  )}
                </div>
              );
            })}
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : editing ? "Save changes" : warehouse ? "Send stock" : "Request stock"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
