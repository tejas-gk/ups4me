"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Skeleton } from "@/components/ui/skeleton";
import { api } from "@/lib/api/endpoints";
import { fmtDate } from "@/lib/format";
import { qk } from "@/lib/query/keys";

type LineDraft = { months: string; cost: string };

/** Customer support / sales propose an extended-warranty sale across one or more of
 *  a customer's warranties. The request goes to finance for approval. */
export function SellWarrantyExtensionDialog({
  customerId, open, onOpenChange,
}: {
  customerId: string;
  open: boolean;
  onOpenChange: (v: boolean) => void;
}) {
  const qc = useQueryClient();
  const [sel, setSel] = useState<Record<string, LineDraft>>({});
  const [note, setNote] = useState("");

  const warrantiesQ = useQuery({
    queryKey: qk.warranties({ customer_id: customerId }),
    queryFn: () => api.warranties.list({ customer_id: customerId }),
    enabled: open,
  });
  const warranties = warrantiesQ.data?.items ?? [];

  useEffect(() => {
    if (open) { setSel({}); setNote(""); }
  }, [open]);

  const toggle = (id: string, on: boolean) =>
    setSel((prev) => {
      const next = { ...prev };
      if (on) next[id] = prev[id] ?? { months: "", cost: "" };
      else delete next[id];
      return next;
    });
  const setLine = (id: string, patch: Partial<LineDraft>) =>
    setSel((prev) => ({ ...prev, [id]: { ...prev[id], ...patch } }));

  const mut = useMutation({
    mutationFn: () => {
      const lines = Object.entries(sel).map(([warranty_id, d]) => ({
        warranty_id,
        extra_months: parseInt(d.months, 10),
        cost: Number(d.cost || 0),
      }));
      return api.warranties.sellExtension({ customer_id: customerId, lines, note: note.trim() || undefined });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["warranty-extensions"] });
      toast.success("Sent to finance for approval.");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    const entries = Object.entries(sel);
    if (entries.length === 0) { toast.error("Select at least one warranty"); return; }
    for (const [, d] of entries) {
      const m = parseInt(d.months, 10);
      if (!Number.isFinite(m) || m <= 0) { toast.error("Enter extra months for each selected warranty"); return; }
    }
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>Sell extended warranty</DialogTitle>
          <DialogDescription>Propose additional coverage on the customer&apos;s warranties. Finance approves before it takes effect.</DialogDescription>
        </DialogHeader>

        {warrantiesQ.isLoading ? (
          <Skeleton className="h-40 w-full rounded-xl" />
        ) : warranties.length === 0 ? (
          <p className="py-6 text-center text-sm text-muted-foreground">This customer has no warranties to extend.</p>
        ) : (
          <div className="space-y-3">
            {warranties.map((w) => {
              const checked = w.id in sel;
              return (
                <div key={w.id} className="rounded-xl border border-border p-3">
                  <label className="flex items-start gap-2.5">
                    <Checkbox checked={checked} onCheckedChange={(v) => toggle(w.id, !!v)} className="mt-0.5" />
                    <span className="min-w-0 flex-1">
                      <span className="block text-sm font-medium">{w.product_name ?? "—"}</span>
                      <span className="block text-xs text-muted-foreground">
                        {w.ups4me_serial ?? "—"} · {w.total_months} mo · ends {fmtDate(w.end_date)}
                      </span>
                    </span>
                  </label>
                  {checked && (
                    <div className="mt-3 grid gap-3 sm:grid-cols-2">
                      <div className="space-y-1.5">
                        <Label className="text-xs">Extra months</Label>
                        <Input type="number" min={1} value={sel[w.id].months}
                          onChange={(e) => setLine(w.id, { months: e.target.value })} placeholder="e.g. 12" />
                      </div>
                      <div className="space-y-1.5">
                        <Label className="text-xs">Cost (₹)</Label>
                        <Input type="number" min={0} value={sel[w.id].cost}
                          onChange={(e) => setLine(w.id, { cost: e.target.value })} placeholder="0" />
                      </div>
                    </div>
                  )}
                </div>
              );
            })}
            <div className="space-y-1.5">
              <Label>Note (optional)</Label>
              <Textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder="Any context for finance" />
            </div>
          </div>
        )}

        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending || warranties.length === 0}>
            {mut.isPending ? "Sending…" : "Send to finance"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
