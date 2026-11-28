"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useRouter, useSearchParams } from "next/navigation";
import { useEffect, useState } from "react";
import { toast } from "sonner";

import { DetailHeader } from "@/components/common/DetailLayout";
import { emptyRow, LineItemsEditor, type LineRow } from "@/components/common/LineItemsEditor";
import { Section } from "@/components/common/DetailLayout";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { api } from "@/lib/api/endpoints";
import { qk } from "@/lib/query/keys";

/** Create a new quotation, or amend an existing one into a new revision. */
export function QuotationForm({ amendId }: { amendId?: string }) {
  const router = useRouter();
  const qc = useQueryClient();
  const params = useSearchParams();
  const leadId = params.get("lead") ?? undefined;
  const customerId = params.get("customer") ?? undefined;
  // The customer is a fixed reference derived from the lead / customer (or the
  // chain being amended) — never free-text. Without any reference the backend
  // rejects the quote, so we block submission and prompt the user.
  const hasReference = !!leadId || !!customerId || !!amendId;

  const [name, setName] = useState("");
  const [days, setDays] = useState("7");
  const [rows, setRows] = useState<LineRow[]>([emptyRow()]);

  const productsQ = useQuery({ queryKey: qk.productsFull({ active: 1 }), queryFn: () => api.productsFull.list({ active_only: true, page_size: 100 }) });
  const leadQ = useQuery({ queryKey: qk.lead(leadId ?? ""), queryFn: () => api.leads.get(leadId!), enabled: !!leadId });
  const customerQ = useQuery({ queryKey: qk.customer(customerId ?? ""), queryFn: () => api.customers.get(customerId!), enabled: !!customerId });
  const existingQ = useQuery({ queryKey: qk.quotation(amendId ?? ""), queryFn: () => api.quotations.get(amendId!), enabled: !!amendId });
  const franchiseId = leadQ.data?.franchise_id ?? existingQ.data?.franchise_id
    ?? (customerQ.data as { franchise_id?: string } | undefined)?.franchise_id;
  const stockQ = useQuery({ queryKey: qk.quoteStock(franchiseId ?? ""), queryFn: () => api.quotations.stock(franchiseId!), enabled: !!franchiseId });

  useEffect(() => { if (leadQ.data) setName(leadQ.data.customer_name); }, [leadQ.data]);
  useEffect(() => { if (customerQ.data) setName(customerQ.data.name); }, [customerQ.data]);
  useEffect(() => {
    const q = existingQ.data;
    if (q) {
      setName(q.customer_name);
      setDays(String(q.delivery_within_days ?? 7));
      setRows(q.lines.map((l) => ({
        product_id: l.product_id ?? "", description: l.description, quantity: l.quantity,
        price: l.unit_price, discount_percent: l.discount_percent, gst_percent: l.gst_percent,
      })));
    }
  }, [existingQ.data]);

  const mut = useMutation({
    mutationFn: () => {
      const lines = rows.filter((r) => r.product_id).map((r) => ({
        // No unit_price: the server reads it from the product ledger.
        product_id: r.product_id, quantity: r.quantity, discount_percent: r.discount_percent,
      }));
      const body = { customer_name: name.trim(), delivery_within_days: Number(days) || null, lines,
        ...(leadId ? { lead_id: leadId } : {}), ...(customerId ? { customer_id: customerId } : {}) };
      return amendId ? api.quotations.amend(amendId, { ...body, reason: "Amendment" }) : api.quotations.create(body);
    },
    onSuccess: (q) => {
      qc.invalidateQueries({ queryKey: ["quotations"] });
      if (leadId) qc.invalidateQueries({ queryKey: qk.leadQuotations(leadId) });
      toast.success(amendId ? "Revision created" : "Quotation created");
      router.push(`/quotations/${q.id}`);
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <div>
      <DetailHeader backHref={amendId ? `/quotations/${amendId}` : "/quotations"}
        title={amendId ? "Amend quotation" : "New quotation"} subtitle={name || undefined} />
      <div className="space-y-5">
        {!hasReference && (
          <p className="rounded-lg border border-border bg-muted/40 p-3 text-sm text-muted-foreground">
            Open a quotation from a lead or a customer.
          </p>
        )}
        <Section title="Details">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2"><Label>Customer</Label><Input value={name} disabled readOnly /></div>
            <div className="space-y-2"><Label>Deliver within (days)</Label><Input type="number" min={0} value={days} onChange={(e) => setDays(e.target.value)} /></div>
          </div>
        </Section>
        <Section title="Line items">
          <LineItemsEditor products={productsQ.data?.items ?? []} rows={rows} onChange={setRows}
            mode="quote" stock={stockQ.data} />
        </Section>
        <div className="flex justify-end gap-2">
          <Button variant="outline" onClick={() => router.back()}>Cancel</Button>
          <Button onClick={() => rows.some((r) => r.product_id) ? mut.mutate() : toast.error("Add at least one product")}
            disabled={mut.isPending || !hasReference}>
            {mut.isPending ? "Saving…" : amendId ? "Save revision" : "Create quotation"}
          </Button>
        </div>
      </div>
    </div>
  );
}
