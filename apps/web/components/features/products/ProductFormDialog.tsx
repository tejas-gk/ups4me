"use client";

import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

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
import { clampNumberInput } from "@/lib/validation";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Switch } from "@/components/ui/switch";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { type Product, type ProductType } from "@/lib/types";

const NONE = "__none__";

export function ProductFormDialog({
  open,
  onOpenChange,
  product,
  productTypes,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  product?: Product | null;
  productTypes: ProductType[];
}) {
  const qc = useQueryClient();
  const editing = !!product;

  const [code, setCode] = useState("");
  const [name, setName] = useState("");
  const [typeId, setTypeId] = useState<string>(NONE);
  const [ownBrand, setOwnBrand] = useState(true);
  const [brand, setBrand] = useState("");
  const [mrp, setMrp] = useState("0");
  const [gst, setGst] = useState("");
  const [stock, setStock] = useState("0");
  const [warranty, setWarranty] = useState("24");
  const [vendorWarranty, setVendorWarranty] = useState("");
  const [coverage, setCoverage] = useState<"onsite" | "offsite">("onsite");
  const [warrantyDisc, setWarrantyDisc] = useState("");
  const [amcDisc, setAmcDisc] = useState("");
  const [values, setValues] = useState<Record<string, string>>({});
  const [isActive, setIsActive] = useState(true);

  useEffect(() => {
    if (!open) return;
    if (product) {
      setCode(product.code);
      setName(product.name);
      setTypeId(product.product_type_id ?? NONE);
      setOwnBrand(product.is_own_brand);
      setBrand(product.brand ?? "");
      setMrp(String(product.mrp));
      setGst(product.gst_percent != null ? String(product.gst_percent) : "");
      setStock(String(product.current_stock));
      setWarranty(String(product.warranty_months));
      setVendorWarranty(
        product.vendor_warranty_months != null ? String(product.vendor_warranty_months) : "",
      );
      setCoverage(product.warranty_coverage === "offsite" ? "offsite" : "onsite");
      setWarrantyDisc(
        product.warranty_discount_percent != null ? String(product.warranty_discount_percent) : "",
      );
      setAmcDisc(
        product.amc_discount_percent != null ? String(product.amc_discount_percent) : "",
      );
      setValues(
        Object.fromEntries(
          Object.entries(product.values ?? {}).map(([k, v]) => [k, v == null ? "" : String(v)]),
        ),
      );
      setIsActive(product.is_active);
    } else {
      setCode("");
      setName("");
      setTypeId(NONE);
      setOwnBrand(true);
      setBrand("");
      setMrp("0");
      setGst("");
      setStock("0");
      setWarranty("24");
      setVendorWarranty("");
      setCoverage("onsite");
      setWarrantyDisc("");
      setAmcDisc("");
      setValues({});
      setIsActive(true);
    }
  }, [open, product]);

  const selectedType = productTypes.find((t) => t.id === typeId);
  const requirementFields = (selectedType?.fields ?? []).filter(
    (f) => (f.group ?? "requirement") === "requirement",
  );

  const mut = useMutation({
    mutationFn: () => {
      const body: Record<string, unknown> = {
        name: name.trim(),
        product_type_id: typeId === NONE ? null : typeId,
        is_own_brand: ownBrand,
        brand: ownBrand ? null : brand.trim() || null,
        mrp: Number(mrp) || 0,
        gst_percent: gst.trim() === "" ? null : Number(gst),
        current_stock: Number(stock) || 0,
        warranty_months: Number(warranty) || 0,
        vendor_warranty_months: vendorWarranty.trim() === "" ? null : Number(vendorWarranty),
        warranty_coverage: coverage,
        warranty_discount_percent: warrantyDisc.trim() === "" ? null : Number(warrantyDisc),
        amc_discount_percent: amcDisc.trim() === "" ? null : Number(amcDisc),
        // Keep only values for the selected type's requirement fields.
        values: Object.fromEntries(
          requirementFields
            .map((f) => [f.name, values[f.name] ?? ""])
            .filter(([, v]) => v !== ""),
        ),
        is_active: isActive,
      };
      return editing ? api.products.update(product!.id, body) : api.products.create(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["admin", "products"] });
      toast.success(editing ? "Product updated" : "Product created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (!name.trim()) return toast.error("Name is required");
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{editing ? "Edit product" : "New product"}</DialogTitle>
          <DialogDescription>
            The product type controls which readings a technician records at commissioning; the
            warranty is the default cover registered per installed unit.
          </DialogDescription>
        </DialogHeader>

        <div className="grid gap-5 py-2">
          <div className="grid gap-4 sm:grid-cols-2">
            {editing && (
              <div className="space-y-2">
                <Label>Code</Label>
                <Input value={code} disabled readOnly />
              </div>
            )}
            <div className="space-y-2">
              <Label>Name</Label>
              <Input
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="UPS 3kVA Online"
              />
            </div>
          </div>

          <div className="space-y-2">
            <Label>Product type</Label>
            <Select value={typeId} onValueChange={(v) => v && setTypeId(v)}>
              <SelectTrigger>
                <SelectValue placeholder="Unassigned" />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value={NONE}>Unassigned</SelectItem>
                {productTypes.map((t) => (
                  <SelectItem key={t.id} value={t.id}>
                    {t.name}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>

          <div className="flex flex-wrap items-center gap-6">
            <label className="flex items-center gap-2 text-sm">
              <Switch checked={ownBrand} onCheckedChange={setOwnBrand} />
              UPS4ME own brand
            </label>
            {!ownBrand && (
              <div className="flex-1 space-y-2">
                <Label className="text-xs">Vendor brand</Label>
                <Input
                  value={brand}
                  onChange={(e) => setBrand(e.target.value)}
                  placeholder="Brand name"
                />
              </div>
            )}
          </div>

          <div className="grid gap-4 sm:grid-cols-3">
            <div className="space-y-2">
              <Label>Price excl. GST (₹)</Label>
              <Input type="number" min={0} step="0.01" value={mrp} onChange={(e) => setMrp(clampNumberInput(e.target.value, 0))} />
            </div>
            <div className="space-y-2">
              <Label>GST %</Label>
              <Input
                type="number"
                min={0}
                max={100}
                value={gst}
                placeholder="Company rate"
                onChange={(e) => setGst(clampNumberInput(e.target.value, 0, 100))}
              />
              <p className="text-xs text-muted-foreground">
                Leave blank to use the company GST rate.
              </p>
            </div>
            <div className="space-y-2">
              <Label>Stock</Label>
              <Input
                type="number"
                min={0}
                value={stock}
                onChange={(e) => setStock(e.target.value)}
              />
            </div>
          </div>

          <div className="grid gap-4 sm:grid-cols-3">
            <div className="space-y-2">
              <Label>UPS4ME warranty (months)</Label>
              <Input
                type="number"
                min={0}
                value={warranty}
                onChange={(e) => setWarranty(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label>Vendor warranty (months)</Label>
              <Input
                type="number"
                min={0}
                value={vendorWarranty}
                placeholder="optional"
                onChange={(e) => setVendorWarranty(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label>Warranty coverage</Label>
              <Select value={coverage} onValueChange={(v) => v && setCoverage(v as "onsite" | "offsite")}>
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="onsite">Onsite</SelectItem>
                  <SelectItem value="offsite">Offsite</SelectItem>
                </SelectContent>
              </Select>
              <p className="text-xs text-muted-foreground">
                Onsite: technician visits. Offsite: unit is brought in.
              </p>
            </div>
          </div>

          <label className="flex items-center gap-2 text-sm">
            <Switch checked={isActive} onCheckedChange={setIsActive} />
            Active
          </label>

          {selectedType?.name === "Spare Part" && (
            <div className="grid gap-4 rounded-xl border border-border/70 bg-muted/20 p-3 sm:grid-cols-2">
              <div className="sm:col-span-2">
                <Label>Spare-part billing discounts</Label>
                <p className="text-xs text-muted-foreground">
                  Percentage of this part&apos;s cost waived when the service is warranty- or
                  AMC-covered (0–100%).
                </p>
              </div>
              <div className="space-y-2">
                <Label className="text-xs">Warranty discount (%)</Label>
                <Input
                  type="number"
                  min={0}
                  max={100}
                  placeholder="0"
                  value={warrantyDisc}
                  onChange={(e) => setWarrantyDisc(e.target.value)}
                />
              </div>
              <div className="space-y-2">
                <Label className="text-xs">AMC discount (%)</Label>
                <Input
                  type="number"
                  min={0}
                  max={100}
                  placeholder="0"
                  value={amcDisc}
                  onChange={(e) => setAmcDisc(e.target.value)}
                />
              </div>
            </div>
          )}

          {requirementFields.length > 0 && (
            <div className="space-y-3 rounded-xl border border-border/70 bg-muted/20 p-3">
              <Label>{selectedType?.name} details</Label>
              <p className="text-xs text-muted-foreground">
                Product specification for this type (same fields as lead capture; stored on the product).
              </p>
              {requirementFields.map((f) => (
                <div key={f.id ?? f.name} className="space-y-1.5">
                  <Label className="text-xs">{f.name}</Label>
                  {f.datatype === "dropdown" ? (
                    <Select
                      value={values[f.name] ?? ""}
                      onValueChange={(v) => setValues((s) => ({ ...s, [f.name]: v }))}
                    >
                      <SelectTrigger>
                        <SelectValue placeholder="Select…" />
                      </SelectTrigger>
                      <SelectContent>
                        {(f.options ?? []).map((opt) => (
                          <SelectItem key={opt} value={opt}>
                            {opt}
                          </SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  ) : (
                    <Input
                      type={f.datatype === "number" ? "number" : "text"}
                      value={values[f.name] ?? ""}
                      onChange={(e) => setValues((s) => ({ ...s, [f.name]: e.target.value }))}
                    />
                  )}
                </div>
              ))}
            </div>
          )}
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : editing ? "Save changes" : "Create product"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
