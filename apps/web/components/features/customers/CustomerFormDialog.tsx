"use client";

import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { FieldError } from "@/components/ui/field-error";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { PhoneInput } from "@/components/ui/phone-input";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import type { Customer } from "@/lib/domain";
import * as v from "@/lib/validation";

export function CustomerFormDialog({
  open, onOpenChange, customer,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  customer?: Customer;
}) {
  const qc = useQueryClient();
  const [f, setF] = useState({
    name: "", phone: "", email: "", site_address: "", billing_address: "",
    gstin: "", state: "", state_code: "", notes: "",
  });
  const [errors, setErrors] = useState<Record<string, string | null>>({});

  useEffect(() => {
    if (open) {
      setF({
        name: customer?.name ?? "", phone: customer?.phone ?? "", email: customer?.email ?? "",
        site_address: customer?.site_address ?? "", billing_address: customer?.billing_address ?? "",
        gstin: customer?.gstin ?? "", state: customer?.state ?? "", state_code: customer?.state_code ?? "",
        notes: customer?.notes ?? "",
      });
    }
  }, [open, customer]);

  function validate(): boolean {
    const errs: Record<string, string | null> = {
      name: v.required(f.name, "Name"),
      phone: v.phone(f.phone),
      email: v.email(f.email),
      gstin: v.gstin(f.gstin),
      state_code: v.stateCode(f.state_code),
    };
    setErrors(errs);
    return !v.firstError(errs);
  }

  const mut = useMutation({
    mutationFn: () => {
      const body = Object.fromEntries(Object.entries(f).map(([k, v]) => [k, v.trim() || null]));
      return customer ? api.customers.update(customer.id, body) : api.customers.create(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["customers"] });
      if (customer) qc.invalidateQueries({ queryKey: ["customer", customer.id] });
      toast.success(customer ? "Customer updated" : "Customer created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
    setF((s) => ({ ...s, [k]: e.target.value }));

  return (
    <Dialog open={open} onOpenChange={(v) => { if (!v) setErrors({}); onOpenChange(v); }}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{customer ? "Edit customer" : "New customer"}</DialogTitle>
          <DialogDescription>Contact, addresses and tax details.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2 sm:col-span-2">
            <Label>Name</Label>
            <Input value={f.name} onChange={set("name")} placeholder="Customer name" aria-invalid={!!errors.name} />
            <FieldError>{errors.name}</FieldError>
          </div>
          <div className="space-y-2">
            <Label>Phone</Label>
            <PhoneInput value={f.phone} onValueChange={(val) => setF((s) => ({ ...s, phone: val }))} placeholder="10-digit mobile" aria-invalid={!!errors.phone} />
            <FieldError>{errors.phone}</FieldError>
          </div>
          <div className="space-y-2">
            <Label>Email</Label>
            <Input value={f.email} onChange={set("email")} type="email" placeholder="name@example.com" aria-invalid={!!errors.email} />
            <FieldError>{errors.email}</FieldError>
          </div>
          <div className="space-y-2 sm:col-span-2"><Label>Site address</Label><Textarea value={f.site_address} onChange={set("site_address")} /></div>
          <div className="space-y-2 sm:col-span-2"><Label>Billing address</Label><Textarea value={f.billing_address} onChange={set("billing_address")} /></div>
          <div className="space-y-2">
            <Label>GSTIN</Label>
            <Input value={f.gstin} onChange={(e) => setF((s) => ({ ...s, gstin: v.upperAlnum(e.target.value).slice(0, 15) }))} placeholder="22AAAAA0000A1Z5" aria-invalid={!!errors.gstin} />
            <FieldError>{errors.gstin}</FieldError>
          </div>
          <div className="grid grid-cols-2 gap-2">
            <div className="space-y-2"><Label>State</Label><Input value={f.state} onChange={set("state")} /></div>
            <div className="space-y-2">
              <Label>Code</Label>
              <Input value={f.state_code} onChange={(e) => setF((s) => ({ ...s, state_code: v.onlyDigits(e.target.value).slice(0, 2) }))} inputMode="numeric" aria-invalid={!!errors.state_code} />
            </div>
          </div>
          <FieldError>{errors.state_code}</FieldError>
          <div className="space-y-2 sm:col-span-2"><Label>Notes</Label><Textarea value={f.notes} onChange={set("notes")} /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => { if (validate()) mut.mutate(); }} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : customer ? "Save changes" : "Create customer"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
