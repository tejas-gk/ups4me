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
import { PhoneInput } from "@/components/ui/phone-input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import type { Vendor } from "@/lib/domain";
import * as v from "@/lib/validation";

export function VendorFormDialog({
  open, onOpenChange, vendor,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  vendor?: Vendor;
}) {
  const qc = useQueryClient();
  const [f, setF] = useState({
    name: "", contact_person: "", phone: "", email: "", address: "", gstin: "", pan: "",
  });
  const [errors, setErrors] = useState<Record<string, string | null>>({});

  useEffect(() => {
    if (open) {
      setF({
        name: vendor?.name ?? "",
        contact_person: vendor?.contact_person ?? "", phone: vendor?.phone ?? "",
        email: vendor?.email ?? "", address: vendor?.address ?? "",
        gstin: vendor?.gstin ?? "", pan: vendor?.pan ?? "",
      });
    }
  }, [open, vendor]);

  const mut = useMutation({
    mutationFn: () => {
      const body = Object.fromEntries(Object.entries(f).map(([k, v]) => [k, v.trim() || null]));
      return vendor ? api.vendors.update(vendor.id, body) : api.vendors.create(body);
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["vendors"] });
      toast.success(vendor ? "Vendor updated" : "Vendor created");
      onOpenChange(false);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const set = (k: keyof typeof f) =>
    (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
    setF((s) => ({ ...s, [k]: e.target.value }));

  const submit = () => {
    const errs: Record<string, string | null> = {
      name: v.required(f.name, "Name"),
      phone: v.phone(f.phone),
      email: v.email(f.email),
      gstin: v.gstin(f.gstin),
      pan: v.pan(f.pan),
    };
    setErrors(errs);
    if (v.firstError(errs)) return;
    mut.mutate();
  };

  return (
    <Dialog open={open} onOpenChange={(o) => { if (!o) setErrors({}); onOpenChange(o); }}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{vendor ? "Edit vendor" : "New vendor"}</DialogTitle>
          <DialogDescription>Supplier contact and tax details.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2 sm:col-span-2"><Label>Name</Label><Input value={f.name} onChange={set("name")} placeholder="Vendor name" aria-invalid={!!errors.name} /><FieldError>{errors.name}</FieldError></div>
          <div className="space-y-2"><Label>Contact person</Label><Input value={f.contact_person} onChange={set("contact_person")} /></div>
          <div className="space-y-2"><Label>Phone</Label><PhoneInput value={f.phone} onValueChange={(val) => setF((s) => ({ ...s, phone: val }))} placeholder="10-digit mobile" aria-invalid={!!errors.phone} /><FieldError>{errors.phone}</FieldError></div>
          <div className="space-y-2 sm:col-span-2"><Label>Email</Label><Input value={f.email} onChange={set("email")} type="email" placeholder="name@example.com" aria-invalid={!!errors.email} /><FieldError>{errors.email}</FieldError></div>
          <div className="space-y-2 sm:col-span-2">
            <Label>Address</Label>
            <Textarea value={f.address} onChange={set("address")} placeholder="Address here..." />
          </div>
          <div className="space-y-2"><Label>GSTIN</Label><Input value={f.gstin} onChange={(e) => setF((s) => ({ ...s, gstin: v.upperAlnum(e.target.value).slice(0, 15) }))} placeholder="22AAAAA0000A1Z5" aria-invalid={!!errors.gstin} /><FieldError>{errors.gstin}</FieldError></div>
          <div className="space-y-2"><Label>PAN</Label><Input value={f.pan} onChange={(e) => setF((s) => ({ ...s, pan: v.upperAlnum(e.target.value).slice(0, 10) }))} placeholder="AAAAA9999A" aria-invalid={!!errors.pan} /><FieldError>{errors.pan}</FieldError></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Saving…" : vendor ? "Save changes" : "Create vendor"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
