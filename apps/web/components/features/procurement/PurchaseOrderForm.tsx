"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { DetailHeader, Section } from "@/components/common/DetailLayout";
import { emptyRow, LineItemsEditor, type LineRow } from "@/components/common/LineItemsEditor";
import { SearchSelect } from "@/components/common/SearchSelect";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import { num } from "@/lib/format";
import { qk } from "@/lib/query/keys";

/** Raise a new purchase order against a vendor, or — with `editId` — amend one
 * that is still awaiting approval. Once approved a PO is a financial commitment
 * and the server refuses further edits. */
export function PurchaseOrderForm({ editId }: { editId?: string } = {}) {
  const router = useRouter();
  const qc = useQueryClient();
  const editing = !!editId;

  const [vendorId, setVendorId] = useState("");
  const [source, setSource] = useState("");
  // Goods come FROM the vendor, so this is on by default.
  const [sourceSameAsVendor, setSourceSameAsVendor] = useState(true);
  const [warehouseId, setWarehouseId] = useState("");
  const [delivery, setDelivery] = useState("");
  const [notes, setNotes] = useState("");
  const [expected, setExpected] = useState("");
  const [rows, setRows] = useState<LineRow[]>([emptyRow()]);

  const productsQ = useQuery({ queryKey: qk.productsFull({ active: 1 }), queryFn: () => api.productsFull.list({ active_only: true, page_size: 100 }) });
  const vendorsQ = useQuery({ queryKey: qk.vendors({ active: 1 }), queryFn: () => api.vendors.list({ active_only: true }) });
  const warehousesQ = useQuery({ queryKey: qk.warehouses({ active: 1 }), queryFn: () => api.warehouses.list({ active_only: true }) });
  const existingQ = useQuery({
    queryKey: qk.purchaseOrder(editId ?? ""),
    queryFn: () => api.procurement.get(editId!),
    enabled: editing,
  });

  // Hydrate the form from the PO being amended.
  useEffect(() => {
    const po = existingQ.data;
    if (!po) return;
    setVendorId(po.vendor?.id ?? "");
    setSource(po.source_address ?? "");
    setWarehouseId(po.warehouse_id ?? "");
    setSourceSameAsVendor(!po.source_address || po.source_address === (po.vendor as { address?: string } | null)?.address);
    setDelivery(po.delivery_address ?? "");
    setNotes(po.notes ?? "");
    setExpected(po.expected_delivery_on ?? "");
    setRows(po.lines.length
      ? po.lines.map((l) => ({
          product_id: l.product_id ?? "", description: l.description, quantity: l.quantity,
          price: num(l.unit_cost), discount_percent: 0, gst_percent: num(l.gst_percent ?? 18),
        }))
      : [emptyRow()]);
  }, [existingQ.data]);

  const selectedVendor = (vendorsQ.data?.items ?? []).find((v) => v.id === vendorId)
    ?? (editing ? existingQ.data?.vendor as { address?: string } | undefined : undefined);
  const selectedWarehouse = (warehousesQ.data?.items ?? []).find((w) => w.id === warehouseId);

  const body = () => ({
    warehouse_id: warehouseId || null,
    source_same_as_vendor: sourceSameAsVendor,
    source_address: sourceSameAsVendor ? null : source.trim() || null,
    delivery_address: delivery.trim() || null,
    notes: notes.trim() || null,
    expected_delivery_on: expected || null,
    lines: rows.filter((r) => r.product_id || r.description).map((r) => ({
      product_id: r.product_id || null, description: r.description || "Item", quantity: r.quantity,
      unit_cost: r.price, gst_percent: r.gst_percent ?? null,
    })),
  });

  const mut = useMutation({
    mutationFn: () => editing
      ? api.procurement.update(editId!, body())
      : api.procurement.create({ vendor_id: vendorId || null, ...body() }),
    onSuccess: (po) => {
      qc.invalidateQueries({ queryKey: ["procurement"] });
      qc.invalidateQueries({ queryKey: qk.purchaseOrder(po.id) });
      toast.success(editing ? "Purchase order updated" : "Purchase order raised");
      router.push(`/procurement/${po.id}`);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <div>
      <DetailHeader backHref={editing ? `/procurement/${editId}` : "/procurement"}
        title={editing ? `Edit ${existingQ.data?.po_number ?? "purchase order"}` : "New purchase order"}
        subtitle={vendorsQ.data?.items.find((v) => v.id === vendorId)?.name || undefined} />
      <div className="space-y-5">
        <Section title="Details">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>Vendor</Label>
              {editing ? (
                <div className="rounded-xl border border-border bg-muted/40 px-3 py-2 text-sm text-muted-foreground">
                  {existingQ.data?.vendor?.name ?? "—"} — the vendor is fixed once the order is raised.
                </div>
              ) : (
                <>
                  <SearchSelect options={(vendorsQ.data?.items ?? []).map((v) => ({ value: v.id, label: v.name, sub: v.code }))}
                    value={vendorId || null} onChange={setVendorId} placeholder="Choose vendor" searchPlaceholder="Search vendors…"
                    title="Select vendor" />
                  <p className="text-xs text-muted-foreground">The vendor is fixed once the order is raised and can&apos;t be changed later.</p>
                </>
              )}
            </div>
            <div className="space-y-2">
              <Label>Source address</Label>
              <label className="flex items-center gap-2 text-sm">
                <Checkbox checked={sourceSameAsVendor}
                  onCheckedChange={(v) => setSourceSameAsVendor(v === true)} />
                Same as vendor address
              </label>
              {sourceSameAsVendor
                ? (
                  <div className="rounded-xl border border-border bg-muted/40 px-3 py-2 text-sm text-muted-foreground">
                    {selectedVendor?.address || "No address on this vendor."}
                  </div>
                )
                : <Input value={source} onChange={(e) => setSource(e.target.value)} placeholder="Source address here..." />}
            </div>
            <div className="space-y-2">
              <Label>Deliver to warehouse</Label>
              <SearchSelect options={(warehousesQ.data?.items ?? []).map((w) => ({ value: w.id, label: w.name, sub: w.code }))}
                value={warehouseId || null} onChange={setWarehouseId}
                placeholder="Choose warehouse" searchPlaceholder="Search warehouses…" title="Select warehouse" />
              <p className="text-xs text-muted-foreground">{selectedWarehouse?.address}</p>
            </div>
            <div className="space-y-2">
              <Label>Expected delivery date <span className="text-muted-foreground">(optional)</span></Label>
              <Input type="date" value={expected} onChange={(e) => setExpected(e.target.value)} />
            </div>
            <div className="space-y-2 sm:col-span-2"><Label>Notes</Label><Textarea value={notes} onChange={(e) => setNotes(e.target.value)} /></div>
          </div>
        </Section>
        <Section title="Line items">
          <LineItemsEditor products={productsQ.data?.items ?? []} rows={rows} onChange={setRows} mode="po" />
        </Section>
        <div className="flex justify-end gap-2">
          <Button variant="outline" onClick={() => router.back()}>Cancel</Button>
          <Button onClick={() => {
              if (!editing && !vendorId) return toast.error("Choose a vendor");
              if (!rows.some((r) => r.product_id || r.description)) return toast.error("Add at least one line item");
              mut.mutate();
            }}
            disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : editing ? "Save changes" : "Raise purchase order"}
          </Button>
        </div>
      </div>
    </div>
  );
}
