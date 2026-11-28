"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Lock, LockKeyhole, Search } from "lucide-react";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import { Section } from "@/components/common/DetailLayout";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { api } from "@/lib/api/endpoints";
import type { OrderSerialSheet, StockSerialOption } from "@/lib/domain";
import { money } from "@/lib/format";
import { qk } from "@/lib/query/keys";

type UnitDraft = { ups4me: string; vendor: string };

const unitKey = (productId: string | null, unitIndex: number) => `${productId ?? ""}:${unitIndex}`;

/** Seed the editable draft from the serial sheet (auto-filled serials included). */
function seedDraft(sheet: OrderSerialSheet): Record<string, UnitDraft> {
  const draft: Record<string, UnitDraft> = {};
  for (const line of sheet.lines) {
    for (const u of line.units) {
      draft[unitKey(line.product_id, u.unit_index)] = {
        ups4me: u.ups4me_serial ?? "",
        vendor: u.vendor_serial ?? "",
      };
    }
  }
  return draft;
}

/**
 * The order's Product(s) box. Sits at the top of the order and drives the rest of
 * the screen: once products are locked the invoice is generated and payments,
 * delivery and installation unlock. Prices/GST come from the approved quotation.
 */
export function ProductsBox({ id, canEdit }: { id: string; canEdit: boolean }) {
  const qc = useQueryClient();
  const { data: sheet, isLoading } = useQuery({ queryKey: qk.orderSerials(id), queryFn: () => api.orders.serials(id) });
  const [draft, setDraft] = useState<Record<string, UnitDraft> | null>(null);

  const save = useMutation({
    mutationFn: (units: Parameters<typeof api.orders.setSerials>[1]) => api.orders.setSerials(id, units),
    onSuccess: (updated) => {
      qc.invalidateQueries({ queryKey: qk.orderSerials(id) });
      qc.invalidateQueries({ queryKey: qk.order(id) });
      qc.invalidateQueries({ queryKey: qk.invoices({ order_id: id }) });
      toast.success(updated.locked ? "Products locked — invoice generated" : "Products saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading) return <Section title="Product(s)"><Skeleton className="h-40 w-full rounded-xl" /></Section>;
  // Tolerate a viewer without serial access (or a transient error): render the box
  // gracefully instead of blacking out the whole order page.
  if (!sheet) return <Section title="Product(s)"><p className="text-sm text-muted-foreground">Products are unavailable to view.</p></Section>;

  const readOnly = sheet.locked || !canEdit;
  const values = draft ?? seedDraft(sheet);
  const setUnit = (key: string, patch: Partial<UnitDraft>) =>
    setDraft((prev) => {
      const base = prev ?? seedDraft(sheet);
      return { ...base, [key]: { ...base[key], ...patch } };
    });

  // Ready to lock only when every OWN-BRAND unit carries a serial (matches the quotation).
  const missingOwnBrand = sheet.lines.some((line) =>
    line.is_own_brand
    && line.units.some((u) => !(values[unitKey(line.product_id, u.unit_index)]?.ups4me ?? "").trim()));

  const lock = () => {
    const units = sheet.lines.flatMap((line) =>
      line.units.map((u) => {
        const v = values[unitKey(line.product_id, u.unit_index)] ?? { ups4me: "", vendor: "" };
        return {
          product_id: line.product_id ?? "",
          unit_index: u.unit_index,
          ups4me_serial: v.ups4me.trim() || null,
          vendor_serial: v.vendor.trim() || null,
        };
      }));
    save.mutate(units);
  };

  return (
    <Section
      title="Product(s)"
      actions={sheet.locked && <Badge variant="outline" className="gap-1"><Lock className="size-3" /> Locked</Badge>}
    >
      {!readOnly && (
        <p className="mb-4 text-sm text-muted-foreground">
          Assign a serial to each unit, then lock to freeze the products and generate the invoice.
          Payments, delivery and installation unlock after locking.
        </p>
      )}

      <div className="space-y-4">
        {sheet.lines.map((line, li) => (
          <div key={`${unitKey(line.product_id, li)}:${line.product_name}`} className="rounded-xl border border-border p-3">
            <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
              <div className="flex items-center gap-2 font-medium">
                {line.product_name}
                <span className="text-sm text-muted-foreground">×{line.quantity}</span>
                {!line.is_own_brand && <Badge variant="secondary">Third-party</Badge>}
              </div>
              <div className="text-sm text-muted-foreground">
                {money(line.unit_price)} · GST {line.gst_percent}%
                {line.discount_percent ? ` · −${line.discount_percent}%` : ""}
                {" · "}<span className="font-medium text-foreground">{money(line.line_total)}</span>
              </div>
            </div>

            <div className="mt-3 space-y-2">
              {line.units.map((u) => {
                const key = unitKey(line.product_id, u.unit_index);
                const v = values[key] ?? { ups4me: "", vendor: "" };
                return (
                  <div key={key} className="space-y-1">
                    <div className="grid gap-2 sm:grid-cols-[3.5rem_1fr_1fr] sm:items-center">
                      <span className="text-xs text-muted-foreground tabular-nums">Unit {u.unit_index + 1}</span>
                      {readOnly ? (
                        <>
                          <span className="text-sm">
                            <span className="text-muted-foreground">UPS4ME: </span>
                            {v.ups4me || <span className="text-muted-foreground">— no serial —</span>}
                          </span>
                          <span className="text-sm text-muted-foreground">Vendor: {v.vendor || "—"}</span>
                        </>
                      ) : (
                        <>
                          <div className="flex items-center gap-1.5">
                            <Input
                              value={v.ups4me}
                              placeholder="UPS4ME serial"
                              onChange={(e) => setUnit(key, { ups4me: e.target.value })}
                            />
                            {line.available_tagged.length > 0 && (
                              <TaggedSerialPicker
                                options={line.available_tagged}
                                onPick={(opt) => setUnit(key, {
                                  ups4me: opt.ups4me_serial ?? "",
                                  ...(opt.vendor_serial ? { vendor: opt.vendor_serial } : {}),
                                })}
                              />
                            )}
                          </div>
                          <Input
                            value={v.vendor}
                            placeholder="Vendor serial (optional)"
                            onChange={(e) => setUnit(key, { vendor: e.target.value })}
                          />
                        </>
                      )}
                    </div>
                    {!readOnly && u.auto && u.ups4me_serial && (
                      <p className="text-xs text-muted-foreground sm:pl-[3.5rem]">Auto-filled from stock</p>
                    )}
                  </div>
                );
              })}
              {!readOnly && line.available_tagged.length === 0 && line.untagged_available > 0 && (
                <p className="text-xs text-muted-foreground">
                  {line.untagged_available} untagged in stock — type a serial to stamp one.
                </p>
              )}
            </div>
          </div>
        ))}
      </div>

      {!readOnly && (
        <div className="mt-4 flex flex-wrap items-center gap-3">
          <Button onClick={lock} disabled={save.isPending || missingOwnBrand}>
            <LockKeyhole className="size-4" /> Lock products &amp; generate invoice
          </Button>
          {missingOwnBrand && (
            <span className="text-sm text-muted-foreground">Enter a serial for every product to lock</span>
          )}
        </div>
      )}
      {!sheet.locked && !canEdit && (
        <p className="mt-4 text-sm text-muted-foreground">Awaiting product lock by the order owner.</p>
      )}
    </Section>
  );
}

/** A searchable modal picker over a line's tagged stock. The product is fixed by
 *  the quotation line — this only chooses which serialised unit is assigned.
 *  Untagged units are still handled by free-typing into the serial input. */
function TaggedSerialPicker({ options, onPick }: { options: StockSerialOption[]; onPick: (opt: StockSerialOption) => void }) {
  const [open, setOpen] = useState(false);
  const [q, setQ] = useState("");
  const filtered = useMemo(() => {
    const s = q.trim().toLowerCase();
    if (!s) return options;
    return options.filter((o) =>
      (o.ups4me_serial ?? "").toLowerCase().includes(s) || (o.vendor_serial ?? "").toLowerCase().includes(s));
  }, [q, options]);
  return (
    <>
      <Button type="button" variant="outline" size="icon-sm" title="Pick from tagged stock"
        onClick={() => { setQ(""); setOpen(true); }}>
        <Search className="size-4" />
      </Button>
      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="max-w-md gap-4 p-0">
          <DialogHeader className="px-5 pt-5"><DialogTitle>Pick a tagged serial</DialogTitle></DialogHeader>
          <div className="px-5">
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
              <Input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search serials…" autoFocus className="pl-9" />
            </div>
          </div>
          <div className="max-h-[50vh] min-h-24 overflow-y-auto border-t border-border px-2 py-1.5">
            {filtered.length === 0 ? (
              <p className="px-3 py-10 text-center text-sm text-muted-foreground">No matching serials.</p>
            ) : (
              <div className="divide-y divide-border/60">
                {filtered.map((opt, i) => (
                  <button key={`${opt.ups4me_serial ?? ""}:${i}`} type="button"
                    onClick={() => { onPick(opt); setOpen(false); }}
                    className="flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-left text-sm hover:bg-accent">
                    <span className="min-w-0 flex-1">
                      <span className="block truncate font-medium tabular-nums">
                        <span className="font-normal text-muted-foreground">UPS4ME: </span>{opt.ups4me_serial ?? "—"}
                      </span>
                      {opt.vendor_serial && <span className="block truncate text-xs text-muted-foreground">Vendor: {opt.vendor_serial}</span>}
                    </span>
                  </button>
                ))}
              </div>
            )}
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}
