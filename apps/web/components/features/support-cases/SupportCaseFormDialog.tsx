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
import { PhoneInput } from "@/components/ui/phone-input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

/** Raise a new support case. HO / all-franchises users pick a franchise; a
 *  franchise-bound agent's case is scoped to their own franchise. The assignee is
 *  chosen from that franchise's customer-support pool (empty = auto-assign). */
export function SupportCaseFormDialog({ open, onOpenChange }: { open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const { data: me } = useMe();
  const needsFranchise = !me?.franchise_id;

  const [subject, setSubject] = useState("");
  const [details, setDetails] = useState("");
  const [customerName, setCustomerName] = useState("");
  const [customerPhone, setCustomerPhone] = useState("");
  const [refOrderId, setRefOrderId] = useState("");
  const [franchiseId, setFranchiseId] = useState<string | null>(null);
  const [assignTo, setAssignTo] = useState<string | null>(null);

  useEffect(() => {
    if (open) {
      setSubject(""); setDetails(""); setCustomerName(""); setCustomerPhone("");
      setRefOrderId(""); setFranchiseId(null); setAssignTo(null);
    }
  }, [open]);

  const effectiveFranchise = needsFranchise ? franchiseId : (me?.franchise_id ?? null);

  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: () => api.franchises.list(), enabled: open && needsFranchise });
  const supportQ = useQuery({
    queryKey: ["support-case-support", effectiveFranchise],
    queryFn: () => api.supportCases.customerSupport(effectiveFranchise!),
    enabled: open && !!effectiveFranchise,
  });

  // Reset the chosen assignee when the franchise changes (pool differs).
  useEffect(() => { setAssignTo(null); }, [effectiveFranchise]);

  const mut = useMutation({
    mutationFn: () => api.supportCases.create({
      subject: subject.trim(),
      details: details.trim(),
      customer_name: customerName.trim() || null,
      customer_phone: customerPhone.trim() || null,
      ref_order_id: refOrderId.trim() || null,
      ...(needsFranchise && franchiseId ? { franchise_id: franchiseId } : {}),
      ...(assignTo ? { assigned_to_id: assignTo } : {}),
    }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["support-cases"] });
      toast.success("Support case created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  function submit() {
    if (!subject.trim()) { toast.error("A subject is required"); return; }
    if (!details.trim()) { toast.error("Case details are required"); return; }
    if (needsFranchise && !franchiseId) { toast.error("Select a franchise"); return; }
    mut.mutate();
  }

  const franchiseOptions = (franchisesQ.data?.items ?? []).map((f) => ({ value: f.id, label: f.name, sub: f.code }));
  const supportOptions = (supportQ.data ?? []).map((s) => ({ value: s.id, label: s.full_name, sub: `${s.workload} active` }));

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>New support case</DialogTitle>
          <DialogDescription>Log a customer query or complaint and route it to an agent.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2 sm:col-span-2"><Label>Subject</Label>
            <Input value={subject} onChange={(e) => setSubject(e.target.value)} placeholder="Short summary" /></div>
          <div className="space-y-2 sm:col-span-2"><Label>Details</Label>
            <Textarea value={details} onChange={(e) => setDetails(e.target.value)} placeholder="What is the customer reporting?" /></div>
          <div className="space-y-2"><Label>Customer name</Label>
            <Input value={customerName} onChange={(e) => setCustomerName(e.target.value)} /></div>
          <div className="space-y-2"><Label>Customer phone</Label>
            <PhoneInput value={customerPhone} onValueChange={setCustomerPhone} placeholder="10-digit mobile" /></div>
          <div className="space-y-2 sm:col-span-2"><Label>Reference order ID (optional)</Label>
            <Input value={refOrderId} onChange={(e) => setRefOrderId(e.target.value)} placeholder="Order UUID, if related" /></div>
          {needsFranchise && (
            <div className="space-y-2 sm:col-span-2"><Label>Franchise</Label>
              <SearchSelect options={franchiseOptions} value={franchiseId} onChange={setFranchiseId}
                placeholder="Select franchise" searchPlaceholder="Search franchises" /></div>
          )}
          <div className="space-y-2 sm:col-span-2"><Label>Assign to (optional)</Label>
            <SearchSelect options={supportOptions} value={assignTo} onChange={setAssignTo}
              placeholder={effectiveFranchise ? "Auto-assign least-loaded" : "Select a franchise first"}
              searchPlaceholder="Search agents" disabled={!effectiveFranchise} />
            <p className="text-xs text-muted-foreground">Leave empty to auto-assign the least-loaded agent.</p>
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending}>{mut.isPending ? "Saving…" : "Create case"}</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
