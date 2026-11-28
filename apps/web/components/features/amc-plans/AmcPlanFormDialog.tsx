"use client";

import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Plus, Trash2 } from "lucide-react";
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
import { Switch } from "@/components/ui/switch";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";
import { type AmcPlan } from "@/lib/types";

interface ParamRow {
  key: string;
  value: string;
}

export function AmcPlanFormDialog({
  open,
  onOpenChange,
  plan,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  plan?: AmcPlan | null;
}) {
  const qc = useQueryClient();
  const editing = !!plan;

  const [name, setName] = useState("");
  const [months, setMonths] = useState("12");
  const [visits, setVisits] = useState("0");
  const [cost, setCost] = useState("0");
  const [isActive, setIsActive] = useState(true);
  const [params, setParams] = useState<ParamRow[]>([]);

  useEffect(() => {
    if (!open) return;
    if (plan) {
      setName(plan.name);
      setMonths(String(plan.months));
      setVisits(String(plan.visits_included));
      setCost(String(plan.cost));
      setIsActive(plan.is_active);
      setParams(
        Object.entries(plan.params ?? {}).map(([key, value]) => ({
          key,
          value: typeof value === "string" ? value : JSON.stringify(value),
        })),
      );
    } else {
      setName("");
      setMonths("12");
      setVisits("0");
      setCost("0");
      setIsActive(true);
      setParams([]);
    }
  }, [open, plan]);

  const mut = useMutation({
    mutationFn: () => {
      const paramsObj: Record<string, string> = {};
      for (const p of params) {
        if (p.key.trim()) paramsObj[p.key.trim()] = p.value;
      }
      const body = {
        name: name.trim(),
        months: Number(months) || 12,
        visits_included: Number(visits) || 0,
        cost: Number(cost) || 0,
        params: paramsObj,
        is_active: isActive,
        sort: plan?.sort ?? 0,
      };
      return editing ? api.amcPlans.update(plan!.id, body) : api.amcPlans.create(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.amcPlans });
      toast.success(editing ? "AMC plan updated" : "AMC plan created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (!name.trim()) return toast.error("Name is required");
    if (Number(months) < 1) return toast.error("Duration must be at least 1 month");
    mut.mutate();
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{editing ? "Edit AMC plan" : "New AMC plan"}</DialogTitle>
          <DialogDescription>
            A technician sells this plan to a customer and marks payment complete to raise the
            AMC invoice.
          </DialogDescription>
        </DialogHeader>

        <div className="grid gap-5 py-2">
          <div className="space-y-2">
            <Label>Name</Label>
            <Input
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="Comprehensive (1 yr)"
            />
          </div>

          <div className="grid gap-4 sm:grid-cols-3">
            <div className="space-y-2">
              <Label>Duration (months)</Label>
              <Input
                type="number"
                min={1}
                value={months}
                onChange={(e) => setMonths(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label>Visits included</Label>
              <Input
                type="number"
                min={0}
                value={visits}
                onChange={(e) => setVisits(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label>Cost (₹)</Label>
              <Input
                type="number"
                min={0}
                value={cost}
                onChange={(e) => setCost(e.target.value)}
              />
            </div>
          </div>

          <div className="space-y-3 rounded-xl border border-border/70 bg-muted/20 p-3">
            <div className="flex items-center justify-between">
              <Label>Plan parameters</Label>
              <Button
                type="button"
                variant="outline"
                size="sm"
                onClick={() => setParams((ps) => [...ps, { key: "", value: "" }])}
              >
                <Plus className="size-4" /> Add
              </Button>
            </div>
            <p className="text-xs text-muted-foreground">
              Optional key/value attributes (e.g. “Response SLA” → “48 hours”).
            </p>
            {params.map((p, i) => (
              <div key={i} className="flex items-center gap-2">
                <Input
                  className="flex-1"
                  value={p.key}
                  placeholder="Parameter"
                  onChange={(e) =>
                    setParams((ps) =>
                      ps.map((row, idx) => (idx === i ? { ...row, key: e.target.value } : row)),
                    )
                  }
                />
                <Input
                  className="flex-1"
                  value={p.value}
                  placeholder="Value"
                  onChange={(e) =>
                    setParams((ps) =>
                      ps.map((row, idx) =>
                        idx === i ? { ...row, value: e.target.value } : row,
                      ),
                    )
                  }
                />
                <Button
                  type="button"
                  variant="ghost"
                  size="icon"
                  className="size-8"
                  onClick={() => setParams((ps) => ps.filter((_, idx) => idx !== i))}
                >
                  <Trash2 className="size-4 text-destructive" />
                </Button>
              </div>
            ))}
          </div>

          <label className="flex items-center gap-2 text-sm">
            <Switch checked={isActive} onCheckedChange={setIsActive} />
            Active (available for technicians to sell)
          </label>
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : editing ? "Save changes" : "Create AMC plan"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
