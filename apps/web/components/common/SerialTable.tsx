"use client";

import { Loader2, ScanLine } from "lucide-react";
import { useEffect, useState } from "react";

import { StatusBadge } from "@/components/common/StatusBadge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { OrderSerialSheet } from "@/lib/domain";

interface Unit { ups: string; vendor: string }

/** Per-unit serial capture for an order — the "unskippable checkpoint". Tagged
 * stock auto-fills; typing a serial for an untagged unit tags it system-wide on
 * save. When every own-brand unit has a UPS4ME serial, the invoice generates. */
export function SerialTable({
  sheet, onSave, saving,
}: {
  sheet: OrderSerialSheet;
  onSave: (units: { product_id: string | null; unit_index: number; ups4me_serial: string; vendor_serial: string }[]) => void;
  saving?: boolean;
}) {
  const [state, setState] = useState<Record<string, Unit>>({});

  useEffect(() => {
    const next: Record<string, Unit> = {};
    for (const line of sheet.lines) {
      for (const u of line.units) {
        next[`${line.product_id}:${u.unit_index}`] = {
          ups: u.ups4me_serial ?? "", vendor: u.vendor_serial ?? "",
        };
      }
    }
    setState(next);
  }, [sheet]);

  if (sheet.invoiced) {
    return (
      <p className="text-sm text-muted-foreground">
        The invoice is generated — serial numbers are locked.
      </p>
    );
  }

  function set(key: string, patch: Partial<Unit>) {
    setState((s) => ({ ...s, [key]: { ...s[key], ...patch } }));
  }
  function save() {
    const units = sheet.lines.flatMap((line) =>
      line.units.map((u) => {
        const k = `${line.product_id}:${u.unit_index}`;
        return {
          product_id: line.product_id, unit_index: u.unit_index,
          ups4me_serial: state[k]?.ups.trim() ?? "", vendor_serial: state[k]?.vendor.trim() ?? "",
        };
      }),
    );
    onSave(units);
  }

  return (
    <div className="space-y-5">
      {sheet.lines.map((line) => (
        <div key={`${line.product_id}`} className="rounded-xl border border-border p-4">
          <div className="mb-3 flex items-center justify-between">
            <p className="font-semibold">{line.product_name}</p>
            <StatusBadge status={line.is_own_brand ? "UPS4ME" : "Third-party"}
              tone={line.is_own_brand ? "info" : "neutral"} label={line.is_own_brand ? "UPS4ME" : "Third-party"} />
          </div>
          <div className="space-y-3">
            {line.units.map((u) => {
              const k = `${line.product_id}:${u.unit_index}`;
              const filled = (state[k]?.ups ?? "").length > 0;
              return (
                <div key={k} className="grid grid-cols-1 gap-2 sm:grid-cols-[auto_1fr_1fr]">
                  <div className="flex items-center gap-1.5 text-xs text-muted-foreground sm:w-28">
                    <span>Unit {u.unit_index + 1}</span>
                    {u.auto && filled && <span className="text-primary">· tagged</span>}
                    {!filled && line.is_own_brand && <ScanLine className="size-3" />}
                  </div>
                  <Input value={state[k]?.ups ?? ""} onChange={(e) => set(k, { ups: e.target.value })}
                    placeholder={line.is_own_brand ? "UPS4ME serial *" : "UPS4ME serial"} className="h-10" />
                  <Input value={state[k]?.vendor ?? ""} onChange={(e) => set(k, { vendor: e.target.value })}
                    placeholder="Vendor serial (optional)" className="h-10" />
                </div>
              );
            })}
          </div>
        </div>
      ))}
      <Button onClick={save} disabled={saving}>
        {saving ? <Loader2 className="size-4 animate-spin" /> : <ScanLine className="size-4" />} Save serials
      </Button>
    </div>
  );
}
