"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useRouter, useSearchParams } from "next/navigation";
import { useEffect, useMemo, useState } from "react";
import { toast } from "sonner";

import { DetailHeader, Section } from "@/components/common/DetailLayout";
import { SearchSelect } from "@/components/common/SearchSelect";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { Textarea } from "@/components/ui/textarea";
import { api } from "@/lib/api/endpoints";
import { money } from "@/lib/format";
import { qk } from "@/lib/query/keys";

interface Picked { checked: boolean; qty: number }

export function ServiceCreate() {
  const router = useRouter();
  const qc = useQueryClient();
  const params = useSearchParams();
  const presetCustomer = params.get("customer") ?? "";

  const [customerId, setCustomerId] = useState(presetCustomer);
  const [orderId, setOrderId] = useState("");
  const [picked, setPicked] = useState<Record<string, Picked>>({});
  const [serviceType, setServiceType] = useState("repair");
  const [priority, setPriority] = useState("medium");
  const [source, setSource] = useState("call");
  const [category, setCategory] = useState("");
  const [complaint, setComplaint] = useState("");
  const [address, setAddress] = useState("");
  const [contactName, setContactName] = useState("");
  const [contactPhone, setContactPhone] = useState("");

  const customersQ = useQuery({ queryKey: qk.customers(), queryFn: () => api.customers.list() });
  const ordersQ = useQuery({ queryKey: qk.orders({ customer_id: customerId }), queryFn: () => api.orders.list({ customer_id: customerId }), enabled: !!customerId });
  const serialsQ = useQuery({ queryKey: qk.orderSerials(orderId), queryFn: () => api.orders.serials(orderId), enabled: !!orderId });
  const chargeQ = useQuery({ queryKey: qk.serviceChargeConfig, queryFn: () => api.services.serviceCharge() });

  const customers = customersQ.data?.items ?? [];
  const selectedCustomer = customers.find((c) => c.id === customerId);

  // Prefill contact from the chosen customer.
  useEffect(() => {
    if (!selectedCustomer) return;
    setContactName(selectedCustomer.name);
    setContactPhone(selectedCustomer.phone ?? "");
    setAddress(selectedCustomer.site_address ?? "");
  }, [selectedCustomer]);

  // Reset order + product picks when the customer changes.
  useEffect(() => { setOrderId(""); setPicked({}); }, [customerId]);
  useEffect(() => { setPicked({}); }, [orderId]);

  const productLines = useMemo(
    () => (serialsQ.data?.lines ?? []).filter((l) => l.product_id),
    [serialsQ.data],
  );

  // Live coverage for the picked units — tells support whether a warranty is onsite
  // (send a technician) or offsite (have the unit brought in).
  const pickedIds = useMemo(
    () => productLines.filter((l) => l.product_id && picked[l.product_id]?.checked).map((l) => l.product_id!),
    [productLines, picked],
  );
  const coverageQ = useQuery({
    queryKey: ["service-coverage-preview", customerId, pickedIds],
    queryFn: () => api.services.coveragePreview(customerId, pickedIds),
    enabled: !!customerId && pickedIds.length > 0,
  });
  const coverage = pickedIds.length > 0 ? coverageQ.data : undefined;

  const mut = useMutation({
    mutationFn: () => {
      const items = productLines
        .filter((l) => l.product_id && picked[l.product_id]?.checked)
        .map((l) => ({ product_id: l.product_id, quantity: picked[l.product_id!]?.qty || 1 }));
      return api.services.create({
        customer_id: customerId,
        ...(orderId ? { order_id: orderId } : {}),
        items,
        service_type: serviceType,
        service_category: category.trim() || null,
        request_source: source,
        priority,
        complaint: complaint.trim(),
        service_address: address.trim() || null,
        contact_name: contactName.trim() || null,
        contact_phone: contactPhone.trim() || null,
      });
    },
    onSuccess: (s) => {
      qc.invalidateQueries({ queryKey: ["services"] });
      toast.success("Service request created");
      router.push(`/service/${s.id}`);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  const submit = () => {
    if (!customerId) return toast.error("Select a customer");
    if (!complaint.trim()) return toast.error("Describe the complaint");
    mut.mutate();
  };

  return (
    <div>
      <DetailHeader backHref="/service" title="New service request" subtitle={selectedCustomer?.name} />
      <div className="space-y-5">
        <Section title="Customer">
          <SearchSelect
            options={customers.map((c) => ({ value: c.id, label: c.name, sub: c.phone ?? undefined }))}
            value={customerId || null} onChange={setCustomerId}
            placeholder="Select customer" searchPlaceholder="Search name or phone" />
        </Section>

        <Section title="Product">
          {!customerId ? (
            <p className="text-sm text-muted-foreground">Select a customer first.</p>
          ) : (
            <div className="space-y-4">
              <div className="space-y-2">
                <Label>Related order (optional)</Label>
                <Select value={orderId || "none"} onValueChange={(v) => setOrderId(v === "none" ? "" : v)}>
                  <SelectTrigger><SelectValue placeholder="No linked order" /></SelectTrigger>
                  <SelectContent>
                    <SelectItem value="none">No linked order</SelectItem>
                    {(ordersQ.data?.items ?? []).map((o) => (
                      <SelectItem key={o.id} value={o.id}>{o.order_number} · {money(o.total_amount)}</SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
              {orderId && (
                <div className="space-y-2">
                  <Label>Units under service</Label>
                  {productLines.length === 0
                    ? <p className="text-sm text-muted-foreground">No products on this order.</p>
                    : productLines.map((l) => {
                      const pid = l.product_id!;
                      const p = picked[pid];
                      return (
                        <div key={pid} className="flex items-center justify-between gap-3 border-b border-border py-2 last:border-0">
                          <label className="flex items-center gap-2 text-sm">
                            <Checkbox checked={!!p?.checked}
                              onCheckedChange={(v) => setPicked((s) => ({ ...s, [pid]: { checked: !!v, qty: s[pid]?.qty || 1 } }))} />
                            {l.product_name} <span className="text-muted-foreground">×{l.quantity}</span>
                          </label>
                          {p?.checked && (
                            <Input type="number" min={1} max={l.quantity} value={p.qty} className="h-9 w-20"
                              onChange={(e) => setPicked((s) => ({ ...s, [pid]: { checked: true, qty: Number(e.target.value) || 1 } }))} />
                          )}
                        </div>
                      );
                    })}
                </div>
              )}
            </div>
          )}
        </Section>

        <Section title="Coverage & charge">
          {coverage ? (
            <div className="rounded-xl bg-muted/40 p-4">
              <p className="text-xs text-muted-foreground">Coverage</p>
              <p className="text-lg font-bold">
                {coverage.coverage_type === "warranty"
                  ? `Warranty – ${coverage.warranty_coverage === "offsite" ? "Offsite" : "Onsite"}`
                  : coverage.coverage_type === "amc" ? "AMC" : "Not covered"}
              </p>
              {coverage.coverage_type === "warranty" && (
                <p className="mt-1 text-sm text-muted-foreground">
                  {coverage.warranty_coverage === "offsite"
                    ? "Offsite warranty — ask the customer to bring the unit in."
                    : "Onsite warranty — a technician visits the site."}
                </p>
              )}
              <p className="mt-2 text-xs text-muted-foreground">Service charge</p>
              <p className="font-semibold">{money(coverage.service_charge)}</p>
            </div>
          ) : (
            <div className="rounded-xl bg-muted/40 p-4">
              <p className="text-xs text-muted-foreground">Standard service charge</p>
              <p className="text-lg font-bold">{chargeQ.data ? money(chargeQ.data.service_charge) : "—"}</p>
            </div>
          )}
          <p className="mt-3 text-sm text-muted-foreground">Final charge is confirmed on creation, based on the unit&apos;s warranty or AMC coverage.</p>
        </Section>

        <Section title="Request">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2"><Label>Service type</Label>
              <Select value={serviceType} onValueChange={setServiceType}><SelectTrigger><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="repair">Repair</SelectItem>
                  <SelectItem value="warranty_claim">Warranty claim</SelectItem>
                  <SelectItem value="spare_part">Spare part</SelectItem>
                  <SelectItem value="inspection">Inspection</SelectItem>
                  <SelectItem value="other">Other</SelectItem>
                </SelectContent></Select>
            </div>
            <div className="space-y-2"><Label>Priority</Label>
              <Select value={priority} onValueChange={setPriority}><SelectTrigger><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="low">Low</SelectItem>
                  <SelectItem value="medium">Medium</SelectItem>
                  <SelectItem value="high">High</SelectItem>
                  <SelectItem value="urgent">Urgent</SelectItem>
                </SelectContent></Select>
            </div>
            <div className="space-y-2"><Label>Source</Label>
              <Select value={source} onValueChange={setSource}><SelectTrigger><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="call">Call</SelectItem>
                  <SelectItem value="whatsapp">WhatsApp</SelectItem>
                  <SelectItem value="email">Email</SelectItem>
                  <SelectItem value="walk_in">Walk-in</SelectItem>
                </SelectContent></Select>
            </div>
            <div className="space-y-2"><Label>Category</Label>
              <Input value={category} onChange={(e) => setCategory(e.target.value)} placeholder="e.g. battery, display" /></div>
          </div>
          <div className="mt-4 space-y-2"><Label>Complaint</Label>
            <Textarea value={complaint} onChange={(e) => setComplaint(e.target.value)} placeholder="Describe the reported fault" /></div>
        </Section>

        <Section title="Contact">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2 sm:col-span-2"><Label>Service address</Label>
              <Textarea value={address} onChange={(e) => setAddress(e.target.value)} /></div>
            <div className="space-y-2"><Label>Contact name</Label>
              <Input value={contactName} onChange={(e) => setContactName(e.target.value)} /></div>
            <div className="space-y-2"><Label>Contact phone</Label>
              <Input value={contactPhone} onChange={(e) => setContactPhone(e.target.value)} /></div>
          </div>
        </Section>

        <div className="flex justify-end gap-2">
          <Button variant="outline" onClick={() => router.back()}>Cancel</Button>
          <Button onClick={submit} disabled={mut.isPending}>{mut.isPending ? "Creating…" : "Create request"}</Button>
        </div>
      </div>
    </div>
  );
}
