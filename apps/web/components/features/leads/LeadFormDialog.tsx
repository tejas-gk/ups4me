"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { AlertTriangle, Plus, Trash2 } from "lucide-react";
import { useRouter } from "next/navigation";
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
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { Textarea } from "@/components/ui/textarea";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { humanize, todayISO } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";
import type { ProductType } from "@/lib/types";
import * as v from "@/lib/validation";

const SOURCES = ["direct_call", "reference", "digital_ad", "dealer", "existing_customer", "social_media", "website_form", "whatsapp", "email", "sms", "walk_in"];
const APPS = ["home", "industrial", "commercial", "office", "amc", "other"];

interface Req { product_type_id: string; quantity: number; values: Record<string, unknown> }

/** Requirement fields configured on a product type, in display order. */
const reqFields = (pt?: ProductType) =>
  (pt?.fields ?? [])
    .filter((fld) => (fld.group ?? "requirement") === "requirement")
    .sort((a, b) => a.sort - b.sort);

export function LeadFormDialog({ open, onOpenChange }: { open: boolean; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const router = useRouter();
  const { data: me } = useMe();
  const ho = isHoRole(me?.role);
  const [f, setF] = useState({ customer_name: "", phone: "", city: "", taluk: "", address: "", pincode: "", email: "", source: "", application_type: "", next_follow_up: "", inquiry_date: new Date().toISOString().slice(0, 10), notes: "", franchise_id: "" });
  const [reqs, setReqs] = useState<Req[]>([]);

  const typesQ = useQuery({ queryKey: qk.productTypes, queryFn: () => api.productTypes.list() });
  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: api.franchises.list, enabled: open && ho });

  // Debounced duplicate-phone lookup: warn (never block) when a customer with
  // the same number already exists.
  const [debouncedPhone, setDebouncedPhone] = useState("");
  const [dupDismissed, setDupDismissed] = useState(false);
  useEffect(() => {
    const t = setTimeout(() => setDebouncedPhone(f.phone.trim()), 400);
    return () => clearTimeout(t);
  }, [f.phone]);
  useEffect(() => { setDupDismissed(false); }, [debouncedPhone]);
  const dupTarget = debouncedPhone.replace(/\D/g, "");
  const dupQ = useQuery({
    queryKey: qk.customers({ search: debouncedPhone }),
    queryFn: () => api.customers.list({ search: debouncedPhone }),
    enabled: open && dupTarget.length >= 6,
  });
  const dupCustomer = dupTarget.length >= 6
    ? (dupQ.data?.items ?? []).find((c) => c.phone && c.phone.replace(/\D/g, "").includes(dupTarget))
    : undefined;
  const showDup = !!dupCustomer && !dupDismissed;

  const mut = useMutation({
    mutationFn: () => api.leads.create({
      customer_name: f.customer_name.trim(),
      phone: f.phone.trim() || null,
      city: f.city.trim() || null,
      taluk: f.taluk.trim() || null,
      address: f.address.trim() || null,
      pincode: f.pincode.trim() || null,
      email: f.email.trim() || null,
      source: f.source || null,
      application_type: f.application_type || null,
      next_follow_up: f.next_follow_up || null,
      inquiry_date: f.inquiry_date ? new Date(f.inquiry_date).toISOString() : null,
      notes: f.notes.trim() || null,
      requirements: reqs.filter((r) => r.product_type_id).map((r) => {
        const pt = (typesQ.data ?? []).find((t) => t.id === r.product_type_id);
        const values: Record<string, unknown> = {};
        for (const fld of reqFields(pt)) {
          const raw = r.values[fld.name];
          if (raw === undefined || raw === null || `${raw}`.trim() === "") continue;
          values[fld.name] = fld.datatype === "number" ? Number(raw) : raw;
        }
        return { product_type_id: r.product_type_id, quantity: pt?.qty_enabled ? r.quantity : 1, values };
      }),
      ...(ho && f.franchise_id ? { franchise_id: f.franchise_id } : {}),
    }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["leads"] });
      toast.success("Lead created");
      onOpenChange(false);
      setF({ customer_name: "", phone: "", city: "", taluk: "", address: "", pincode: "", email: "", source: "", application_type: "", next_follow_up: "", inquiry_date: new Date().toISOString().slice(0, 10), notes: "", franchise_id: "" });
      setReqs([]);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => setF((s) => ({ ...s, [k]: e.target.value }));
  const typeOptions = (typesQ.data ?? []).map((t) => ({ value: t.id, label: t.name }));

  const setReqValue = (i: number, name: string, value: unknown) =>
    setReqs((rs) => rs.map((x, idx) => idx === i ? { ...x, values: { ...x.values, [name]: value } } : x));

  const submit = () => {
    if (!f.customer_name.trim()) { toast.error("Customer name is required"); return; }
    // Address + pincode are reused as the billing address at quote → order convert.
    const contactErr = v.required(f.address, "Address") ?? v.pincode(f.pincode, { required: true }) ?? v.email(f.email);
    if (contactErr) { toast.error(contactErr); return; }
    for (const r of reqs) {
      if (!r.product_type_id) continue;
      const pt = (typesQ.data ?? []).find((t) => t.id === r.product_type_id);
      for (const fld of reqFields(pt)) {
        const raw = r.values[fld.name];
        if (fld.required && (raw === undefined || raw === null || `${raw}`.trim() === "")) {
          toast.error(`${fld.name} is required`);
          return;
        }
      }
    }
    mut.mutate();
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>New lead</DialogTitle>
          <DialogDescription>Capture the enquiry and its requirements.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-4 sm:grid-cols-2">
          {ho && (
            <div className="space-y-2 sm:col-span-2">
              <Label>Franchise</Label>
              <SearchSelect options={(franchisesQ.data?.items ?? []).map((fr) => ({ value: fr.id, label: fr.name }))}
                value={f.franchise_id || null} onChange={(v) => setF((s) => ({ ...s, franchise_id: v }))}
                placeholder="Assign to franchise (optional)" />
            </div>
          )}
          <div className="space-y-2 sm:col-span-2"><Label>Customer name</Label><Input value={f.customer_name} onChange={set("customer_name")} /></div>
          <div className="space-y-2"><Label>Phone</Label><PhoneInput value={f.phone} onValueChange={(val) => setF((s) => ({ ...s, phone: val }))} placeholder="10-digit mobile" /></div>
          <div className="space-y-2"><Label>City</Label><Input value={f.city} onChange={set("city")} /></div>
          {showDup && dupCustomer && (
            <div className="sm:col-span-2 flex items-start gap-3 rounded-lg border border-amber-500/40 bg-amber-500/10 p-3 text-sm">
              <AlertTriangle className="mt-0.5 size-4 shrink-0 text-amber-600 dark:text-amber-400" />
              <div className="flex-1 space-y-1">
                <p className="font-medium text-amber-700 dark:text-amber-300">A customer with this number already exists</p>
                <p className="text-muted-foreground">
                  {dupCustomer.name}
                  {dupCustomer.phone ? ` · ${dupCustomer.phone}` : ""}
                  {dupCustomer.state ? ` · ${dupCustomer.state}` : ""}
                </p>
                <div className="flex flex-wrap gap-2 pt-1">
                  <Button type="button" variant="outline" size="sm"
                    onClick={() => { onOpenChange(false); router.push(`/customers/${dupCustomer.id}`); }}>
                    View customer
                  </Button>
                  <Button type="button" variant="ghost" size="sm" onClick={() => setDupDismissed(true)}>
                    Proceed anyway
                  </Button>
                </div>
              </div>
            </div>
          )}
          <div className="space-y-2">
            <Label>Source</Label>
            <Select value={f.source} onValueChange={(v) => setF((s) => ({ ...s, source: v }))}>
              <SelectTrigger><SelectValue placeholder="Source" /></SelectTrigger>
              <SelectContent>{SOURCES.map((s) => <SelectItem key={s} value={s}>{humanize(s)}</SelectItem>)}</SelectContent>
            </Select>
          </div>
          <div className="space-y-2">
            <Label>Application</Label>
            <Select value={f.application_type} onValueChange={(v) => setF((s) => ({ ...s, application_type: v }))}>
              <SelectTrigger><SelectValue placeholder="Application" /></SelectTrigger>
              <SelectContent>{APPS.map((s) => <SelectItem key={s} value={s}>{humanize(s)}</SelectItem>)}</SelectContent>
            </Select>
          </div>
          <div className="space-y-2"><Label>Inquiry date</Label><Input type="date" value={f.inquiry_date} onChange={set("inquiry_date")} /></div>
          <div className="space-y-2"><Label>Next follow-up</Label><Input type="date" min={todayISO()} value={f.next_follow_up} onChange={set("next_follow_up")} /></div>
          <div className="space-y-2"><Label>Taluk</Label><Input value={f.taluk} onChange={set("taluk")} /></div>
          <div className="space-y-2 sm:col-span-2"><Label>Address <span className="text-destructive">*</span></Label><Textarea value={f.address} onChange={set("address")} placeholder="Door no., street, area" maxLength={500} /></div>
          <div className="space-y-2"><Label>Pincode <span className="text-destructive">*</span></Label><Input value={f.pincode} onChange={(e) => setF((s) => ({ ...s, pincode: v.onlyDigits(e.target.value).slice(0, 6) }))} inputMode="numeric" maxLength={6} placeholder="6-digit pincode" /></div>
          <div className="space-y-2"><Label>Email</Label><Input type="email" value={f.email} onChange={set("email")} placeholder="Optional" /></div>

          <div className="space-y-2 sm:col-span-2">
            <div className="flex items-center justify-between">
              <Label>Requirements</Label>
              <Button type="button" variant="ghost" size="sm" onClick={() => setReqs((r) => [...r, { product_type_id: "", quantity: 1, values: {} }])}>
                <Plus className="size-4" /> Add
              </Button>
            </div>
            {reqs.map((r, i) => {
              const pt = (typesQ.data ?? []).find((t) => t.id === r.product_type_id);
              const fields = reqFields(pt);
              return (
                <div key={i} className="space-y-3 rounded-lg border border-border p-3">
                  <div className="flex items-center gap-2">
                    <div className="flex-1">
                      <SearchSelect options={typeOptions} value={r.product_type_id || null}
                        onChange={(v) => setReqs((rs) => rs.map((x, idx) => idx === i ? { ...x, product_type_id: v, values: {} } : x))}
                        placeholder="Product type" />
                    </div>
                    {pt?.qty_enabled && (
                      <Input type="number" min={1} value={r.quantity} className="w-20"
                        onChange={(e) => setReqs((rs) => rs.map((x, idx) => idx === i ? { ...x, quantity: Math.max(1, Number(e.target.value) || 1) } : x))} />
                    )}
                    <Button type="button" variant="ghost" size="icon" onClick={() => setReqs((rs) => rs.filter((_, idx) => idx !== i))}>
                      <Trash2 className="size-4 text-muted-foreground" />
                    </Button>
                  </div>
                  {fields.length > 0 && (
                    <div className="grid gap-3 sm:grid-cols-2">
                      {fields.map((fld) => (
                        <div key={fld.name} className="space-y-1.5">
                          <Label className="text-xs">{fld.name}{fld.required && <span className="text-destructive"> *</span>}</Label>
                          {fld.datatype === "dropdown" ? (
                            <Select value={(r.values[fld.name] as string) ?? ""} onValueChange={(v) => setReqValue(i, fld.name, v)}>
                              <SelectTrigger><SelectValue placeholder={`Select ${fld.name.toLowerCase()}`} /></SelectTrigger>
                              <SelectContent>{fld.options.map((o) => <SelectItem key={o} value={o}>{o}</SelectItem>)}</SelectContent>
                            </Select>
                          ) : (
                            <Input type={fld.datatype === "number" ? "number" : "text"}
                              value={(r.values[fld.name] as string) ?? ""} placeholder={fld.name}
                              onChange={(e) => setReqValue(i, fld.name, e.target.value)} />
                          )}
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
          <div className="space-y-2 sm:col-span-2"><Label>Notes</Label><Textarea value={f.notes} onChange={set("notes")} /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending}>
            {mut.isPending ? "Creating…" : "Create lead"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
