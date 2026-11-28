"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { SearchSelect } from "@/components/common/SearchSelect";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { clampNumberInput } from "@/lib/validation";
import { Label } from "@/components/ui/label";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import { money } from "@/lib/format";
import { qk } from "@/lib/query/keys";

export function AmcFormDialog({ open, onOpenChange }: { open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const [customerId, setCustomerId] = useState<string | null>(null);
  const [planId, setPlanId] = useState<string>("");
  const [amount, setAmount] = useState("");
  const [startDate, setStartDate] = useState(new Date().toISOString().slice(0, 10));
  const [serial, setSerial] = useState("");
  const [note, setNote] = useState("");

  const customersQ = useQuery({ queryKey: qk.customers(), queryFn: () => api.customers.list(), enabled: open });
  const plansQ = useQuery({ queryKey: ["amc-plans", "active"], queryFn: () => api.amcPlans.listActive(), enabled: open });
  const plans = plansQ.data ?? [];
  const selectedPlan = plans.find((p) => p.id === planId);

  useEffect(() => {
    if (open) {
      setCustomerId(null);
      setPlanId("");
      setAmount("");
      setStartDate(new Date().toISOString().slice(0, 10));
      setSerial("");
      setNote("");
    }
  }, [open]);

  // Default the amount to the plan's cost when a plan is chosen (still overridable).
  function pickPlan(id: string) {
    setPlanId(id);
    const p = plans.find((x) => x.id === id);
    if (p) setAmount(String(p.cost));
  }

  const mut = useMutation({
    mutationFn: () => api.amc.create({
      customer_id: customerId,
      amc_plan_id: planId,
      amount: amount === "" ? null : Number(amount),
      start_date: startDate,
      ups4me_serial: serial.trim() || null,
      notes: note.trim() || null,
    }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["amc"] });
      qc.invalidateQueries({ queryKey: qk.amcSummary });
      toast.success("AMC contract created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const options = (customersQ.data?.items ?? []).map((c) => ({ value: c.id, label: c.name, sub: c.phone ?? undefined }));

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>New AMC contract</DialogTitle>
          <DialogDescription>Sell an annual maintenance contract from a configured plan.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2 sm:col-span-2">
            <Label>Customer</Label>
            <SearchSelect options={options} value={customerId} onChange={setCustomerId}
              placeholder="Select customer" searchPlaceholder="Search customers" />
          </div>
          <div className="space-y-2 sm:col-span-2">
            <Label>Plan</Label>
            <Select value={planId} onValueChange={pickPlan}>
              <SelectTrigger><SelectValue placeholder={plans.length ? "Select a plan" : "No active plans configured"} /></SelectTrigger>
              <SelectContent>
                {plans.map((p) => (
                  <SelectItem key={p.id} value={p.id}>
                    {p.name} — {p.months} mo · {p.visits_included} visits · {money(p.cost)}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            {selectedPlan && (
              <p className="text-xs text-muted-foreground">
                {selectedPlan.months} months coverage · {selectedPlan.visits_included} preventive visits
              </p>
            )}
          </div>
          <div className="space-y-2"><Label>Amount</Label><Input type="number" min={0} step="0.01" value={amount} onChange={(e) => setAmount(clampNumberInput(e.target.value, 0))} placeholder={selectedPlan ? String(selectedPlan.cost) : ""} /></div>
          <div className="space-y-2"><Label>Start date</Label><Input type="date" value={startDate} onChange={(e) => setStartDate(e.target.value)} /></div>
          <div className="space-y-2"><Label>UPS4ME serial (optional)</Label><Input value={serial} onChange={(e) => setSerial(e.target.value)} /></div>
          <div className="space-y-2 sm:col-span-2"><Label>Note (optional)</Label><Textarea value={note} onChange={(e) => setNote(e.target.value)} /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => customerId && planId ? mut.mutate() : toast.error("Select a customer and a plan")} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : "Create contract"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
