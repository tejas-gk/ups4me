"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { LockKeyhole, Search } from "lucide-react";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import { Section } from "@/components/common/DetailLayout";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { api } from "@/lib/api/endpoints";
import type { DispatchSerialSheet, StockSerialOption } from "@/lib/domain";
import { qk } from "@/lib/query/keys";

type UnitDraft = { ups4me: string; vendor: string };
const unitKey = (productId: string | null, unitIndex: number) => `${productId ?? ""}:${unitIndex}`;

function seedDraft(sheet: DispatchSerialSheet): Record<string, UnitDraft> {
  const draft: Record<string, UnitDraft> = {};
  for (const line of sheet.lines)
    for (const u of line.units)
      draft[unitKey(line.product_id, u.unit_index)] = { ups4me: u.ups4me_serial ?? "", vendor: u.vendor_serial ?? "" };
  return draft;
}

/**
 * Dispatch Product(s) box — the warehouse assigns a specific HO serial-tracked unit
 * to every requested unit (a tagged pick, or a serial typed onto an untagged unit),
 * then locks the dispatch (reserving those exact units and approving it). Mirrors the
 * order Products box.
 */
export function DispatchProductsBox({ id, canEdit }: { id: string; canEdit: boolean }) {
  const qc = useQueryClient();
  const { data: sheet, isLoading } = useQuery({ queryKey: ["dispatch-serials", id], queryFn: () => api.dispatch.serials(id) });
  const [draft, setDraft] = useState<Record<string, UnitDraft> | null>(null);

  const save = useMutation({
    mutationFn: (units: Parameters<typeof api.dispatch.setSerials>[1]) => api.dispatch.setSerials(id, units),
    onSuccess: (updated) => {
      qc.invalidateQueries({ queryKey: ["dispatch-serials", id] });
      qc.invalidateQueries({ queryKey: qk.dispatch(id) });
      toast.success(updated.locked ? "Dispatch locked — units reserved" : "Serials saved");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  if (isLoading) return <Section title="Product(s)"><Skeleton className="h-40 w-full rounded-xl" /></Section>;
  if (!sheet) return null;

  const readOnly = sheet.locked || !canEdit;
  const values = draft ?? seedDraft(sheet);
  const setUnit = (key: string, patch: Partial<UnitDraft>) =>
    setDraft((prev) => {
      const base = prev ?? seedDraft(sheet);
      return { ...base, [key]: { ...base[key], ...patch } };
    });

  // Every requested unit needs a serial before the dispatch can lock.
  const missing = sheet.lines.some((line) =>
    line.units.some((u) => !(values[unitKey(line.product_id, u.unit_index)]?.ups4me ?? "").trim()));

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
    <Section title="Product(s)">
      {!readOnly && (
        <p className="mb-4 text-sm text-muted-foreground">
          Assign a serialised HO unit to each unit — pick a tagged serial or type one onto untagged stock — then
          lock to reserve the exact units and approve the dispatch.
        </p>
      )}
      <div className="space-y-4">
        {sheet.lines.map((line, li) => (
          <div key={`${unitKey(line.product_id, li)}:${line.product_name}`} className="rounded-xl border border-border p-3">
            <div className="flex items-center gap-2 font-medium">
              {line.product_name}
              <span className="text-sm text-muted-foreground">×{line.requested_qty}</span>
            </div>
            <div className="mt-3 space-y-2">
              {line.units.map((u) => {
                const key = unitKey(line.product_id, u.unit_index);
                const v = values[key] ?? { ups4me: "", vendor: "" };
                return (
                  <div key={key} className="grid gap-2 sm:grid-cols-[3.5rem_1fr_1fr] sm:items-center">
                    <span className="text-xs text-muted-foreground tabular-nums">Unit {u.unit_index + 1}</span>
                    {readOnly ? (
                      <>
                        <span className="text-sm"><span className="text-muted-foreground">UPS4ME: </span>{v.ups4me || <span className="text-muted-foreground">— no serial —</span>}</span>
                        <span className="text-sm text-muted-foreground">Vendor: {v.vendor || "—"}</span>
                      </>
                    ) : (
                      <>
                        <div className="flex items-center gap-1.5">
                          <Input value={v.ups4me} placeholder="UPS4ME serial" onChange={(e) => setUnit(key, { ups4me: e.target.value })} />
                          {line.available_tagged.length > 0 && (
                            <TaggedSerialPicker options={line.available_tagged}
                              onPick={(opt) => setUnit(key, { ups4me: opt.ups4me_serial ?? "", ...(opt.vendor_serial ? { vendor: opt.vendor_serial } : {}) })} />
                          )}
                        </div>
                        <Input value={v.vendor} placeholder="Vendor serial (optional)" onChange={(e) => setUnit(key, { vendor: e.target.value })} />
                      </>
                    )}
                  </div>
                );
              })}
              {!readOnly && line.available_tagged.length === 0 && line.untagged_available > 0 && (
                <p className="text-xs text-muted-foreground">{line.untagged_available} untagged in HO stock — type a serial to stamp one.</p>
              )}
            </div>
          </div>
        ))}
      </div>
      {!readOnly && (
        <div className="mt-4 flex flex-wrap items-center gap-3">
          <Button onClick={lock} disabled={save.isPending || missing}>
            <LockKeyhole className="size-4" /> Lock &amp; approve dispatch
          </Button>
          {missing && <span className="text-sm text-muted-foreground">Assign a serial to every unit to lock</span>}
        </div>
      )}
    </Section>
  );
}

function TaggedSerialPicker({ options, onPick }: { options: StockSerialOption[]; onPick: (opt: StockSerialOption) => void }) {
  const [open, setOpen] = useState(false);
  const [q, setQ] = useState("");
  const filtered = useMemo(() => {
    const s = q.trim().toLowerCase();
    if (!s) return options;
    return options.filter((o) => (o.ups4me_serial ?? "").toLowerCase().includes(s) || (o.vendor_serial ?? "").toLowerCase().includes(s));
  }, [q, options]);
  return (
    <>
      <Button type="button" variant="outline" size="icon-sm" title="Pick from tagged HO stock" onClick={() => { setQ(""); setOpen(true); }}>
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
                      <span className="block truncate font-medium tabular-nums"><span className="font-normal text-muted-foreground">UPS4ME: </span>{opt.ups4me_serial ?? "—"}</span>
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
