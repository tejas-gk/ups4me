"use client";

import { Check, ChevronLeft, ChevronRight, WandSparkles } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { toast } from "sonner";

import {
  Dialog, DialogContent, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { cn } from "@/lib/utils";

/** One unit to serialise. `itemId` is present in "tag" mode (the existing
 *  InventoryItem committed per step); absent in "draft" mode (units created on
 *  final submit by the parent). */
export interface SerialSlot {
  key: string;
  productId: string;
  productName: string;
  unitIndex: number;
  itemId?: string;
  /** Optional per-unit note shown under the product name (e.g. auto-filled
   *  from tagged stock). Purely informational. */
  hint?: string;
}

export interface SerialUnitValue {
  product_id: string;
  unit_index: number;
  ups4me_serial: string | null;
  vendor_serial: string | null;
}

type Draft = Record<string, { ups4me: string; vendor: string }>;

function draftLoad(key: string): Draft {
  try {
    const raw = localStorage.getItem(`serial-draft:${key}`);
    return raw ? (JSON.parse(raw) as Draft) : {};
  } catch { return {}; }
}
function draftSave(key: string, d: Draft) {
  try { localStorage.setItem(`serial-draft:${key}`, JSON.stringify(d)); } catch { /* private mode */ }
}
function draftClear(key: string) {
  try { localStorage.removeItem(`serial-draft:${key}`); } catch { /* ignore */ }
}

/**
 * One-unit-at-a-time serial entry (mirrors the mobile wizard). Every keystroke is
 * persisted to a local draft keyed by `draftKey`, so a network drop or a closed
 * tab never loses entered serials.
 *
 * - **tag** mode: `onTag(itemId, body)` commits each unit to the server *before*
 *   advancing; `requireUps` forces a UPS4ME serial per unit.
 * - **draft** mode: serials are optional and collected locally; `onComplete(units)`
 *   fires at the end (the parent submits + we clear the draft). `allowSkip` lets
 *   the operator leave the remaining units untagged.
 */
export function SerialWizard({
  open, onOpenChange, slots, title, mode, draftKey,
  requireUps = false, allowSkip = false, initialValues, onTag, onComplete,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  slots: SerialSlot[];
  title: string;
  mode: "tag" | "draft";
  draftKey: string;
  requireUps?: boolean;
  allowSkip?: boolean;
  /** Seed values (e.g. serials already on the order) used only when no crash
   *  draft exists — a saved draft always wins so recovery isn't clobbered. */
  initialValues?: Draft;
  onTag?: (itemId: string, body: { ups4me_serial: string; vendor_serial?: string }) => Promise<void>;
  onComplete?: (units: SerialUnitValue[]) => void | Promise<void>;
}) {
  const [i, setI] = useState(0);
  const [values, setValues] = useState<Draft>({});
  const [committed, setCommitted] = useState<Record<string, boolean>>({});
  const [busy, setBusy] = useState(false);
  // Load the persisted draft once per open.
  const loadedFor = useRef<string | null>(null);
  useEffect(() => {
    if (open && loadedFor.current !== draftKey) {
      const saved = draftLoad(draftKey);
      setValues(Object.keys(saved).length ? saved : (initialValues ?? {}));
      setCommitted({});
      setI(0);
      loadedFor.current = draftKey;
    }
    if (!open) loadedFor.current = null;
  }, [open, draftKey, initialValues]);

  const total = slots.length;
  const slot = slots[i];
  const cur = (slot && values[slot.key]) || { ups4me: "", vendor: "" };

  function patch(next: Partial<{ ups4me: string; vendor: string }>) {
    if (!slot) return;
    setValues((s) => {
      const merged = { ...s, [slot.key]: { ...cur, ...next } };
      draftSave(draftKey, merged);
      return merged;
    });
  }

  const collectUnits = (v: Draft): SerialUnitValue[] =>
    slots.map((s) => ({
      product_id: s.productId,
      unit_index: s.unitIndex,
      ups4me_serial: (v[s.key]?.ups4me || "").trim() || null,
      vendor_serial: (v[s.key]?.vendor || "").trim() || null,
    }));

  async function finish(v: Draft) {
    setBusy(true);
    try {
      await onComplete?.(collectUnits(v));
      draftClear(draftKey);
      onOpenChange(false);
    } catch (e) {
      toast.error((e as Error).message);
    } finally {
      setBusy(false);
    }
  }

  // Client-side duplicate guard (UAT): the same serial may not be entered twice in
  // one wizard. UPS4ME serials are unique across all slots; vendor serials only
  // within the same product. The server re-checks against existing stock.
  const norm = (v: string | undefined) => (v || "").trim().toLowerCase();
  const dupUps = !!slot && !!norm(cur.ups4me) && slots.some(
    (s) => s.key !== slot.key && norm(values[s.key]?.ups4me) === norm(cur.ups4me),
  );
  const dupVendor = !!slot && !!norm(cur.vendor) && slots.some(
    (s) => s.key !== slot.key && s.productId === slot.productId
      && norm(values[s.key]?.vendor) === norm(cur.vendor),
  );

  async function next() {
    if (!slot) return;
    const ups = (cur.ups4me || "").trim();
    if (dupUps) { toast.error(`Duplicate serial ${ups}`); return; }
    if (dupVendor) { toast.error(`Duplicate vendor serial ${cur.vendor.trim()}`); return; }
    if (mode === "tag") {
      if (requireUps && !ups) { toast.error("Enter the UPS4ME serial to continue"); return; }
      if (ups && slot.itemId) {
        setBusy(true);
        try {
          await onTag!(slot.itemId, { ups4me_serial: ups, vendor_serial: cur.vendor?.trim() || undefined });
          setCommitted((c) => ({ ...c, [slot.key]: true }));
        } catch (e) {
          toast.error((e as Error).message);
          setBusy(false);
          return;
        }
        setBusy(false);
      }
    }
    if (i < total - 1) setI(i + 1);
    else if (mode === "tag") { draftClear(draftKey); toast.success("Serials tagged"); onOpenChange(false); }
    else await finish(values);
  }

  const progress = total > 0 ? ((i + 1) / total) * 100 : 0;
  const isLast = i === total - 1;
  const tagged = mode === "tag" && !!committed[slot?.key ?? ""];
  const doneCount = useMemo(
    () => slots.filter((s) => (values[s.key]?.ups4me || "").trim()).length,
    [slots, values],
  );

  return (
    <Dialog open={open} onOpenChange={(v) => { if (busy) return; onOpenChange(v); }}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>{title}</DialogTitle>
        </DialogHeader>

        {!slot ? (
          <p className="py-8 text-center text-sm text-muted-foreground">Nothing to serialise.</p>
        ) : (
          <div className="space-y-5">
            <div className="space-y-2">
              <div className="flex items-center justify-between text-xs text-muted-foreground">
                <span>Unit {i + 1} of {total}</span>
                <span className="tabular-nums">{doneCount}/{total} entered</span>
              </div>
              <div className="h-1.5 w-full overflow-hidden rounded-full bg-muted">
                <div className="h-full rounded-full bg-primary transition-all" style={{ width: `${progress}%` }} />
              </div>
            </div>

            <div>
              <p className="font-medium">{slot.productName}</p>
              {tagged && (
                <span className="mt-1 inline-flex items-center gap-1 text-xs font-medium text-emerald-600 dark:text-emerald-400">
                  <Check className="size-3.5" /> Tagged
                </span>
              )}
              {slot.hint && (
                <span className="mt-1 inline-flex items-center gap-1 text-xs text-muted-foreground">
                  <WandSparkles className="size-3.5" /> {slot.hint}
                </span>
              )}
            </div>

            <div className="space-y-3">
              <div className="space-y-1.5">
                <Label>UPS4ME serial{mode === "tag" && requireUps ? "" : " (optional)"}</Label>
                <Input
                  autoFocus
                  value={cur.ups4me}
                  onChange={(e) => patch({ ups4me: e.target.value })}
                  placeholder="Scan or type"
                  aria-invalid={dupUps || undefined}
                  onKeyDown={(e) => { if (e.key === "Enter") next(); }}
                />
                {dupUps && <p className="text-xs text-destructive">Duplicate serial</p>}
              </div>
              <div className="space-y-1.5">
                <Label>Vendor serial (optional)</Label>
                <Input
                  value={cur.vendor}
                  onChange={(e) => patch({ vendor: e.target.value })}
                  placeholder="Optional"
                  aria-invalid={dupVendor || undefined}
                  onKeyDown={(e) => { if (e.key === "Enter") next(); }}
                />
                {dupVendor && <p className="text-xs text-destructive">Duplicate vendor serial</p>}
              </div>
            </div>

            <div className="flex items-center justify-between gap-2">
              <Button variant="ghost" size="sm" disabled={i === 0 || busy} onClick={() => setI(i - 1)}>
                <ChevronLeft className="size-4" /> Back
              </Button>
              <div className="flex items-center gap-2">
                {mode === "draft" && allowSkip && !isLast && (
                  <Button variant="outline" size="sm" disabled={busy} onClick={() => finish(values)}>
                    Skip rest — leave untagged
                  </Button>
                )}
                <Button size="sm" disabled={busy} onClick={next} className={cn(busy && "opacity-70")}>
                  {isLast
                    ? (mode === "tag" ? "Tag & finish" : "Finish")
                    : (mode === "tag" ? "Tag & next" : "Next")}
                  {!isLast && <ChevronRight className="size-4" />}
                </Button>
              </div>
            </div>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
