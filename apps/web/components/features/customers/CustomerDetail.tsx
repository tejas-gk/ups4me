"use client";

import { useQuery } from "@tanstack/react-query";
import { Pencil, Plus, ShieldPlus, Wrench } from "lucide-react";
import Link from "next/link";
import { useState } from "react";

import { ActivityDialog } from "@/components/common/ActivityDialog";
import { DetailHeader, Field, Section } from "@/components/common/DetailLayout";
import { EmptyState } from "@/components/common/EmptyState";
import { PdfActions } from "@/components/common/PdfActions";
import { StatusBadge } from "@/components/common/StatusBadge";
import { CustomerFormDialog } from "@/components/features/customers/CustomerFormDialog";
import { SellWarrantyExtensionDialog } from "@/components/features/warranties/SellWarrantyExtensionDialog";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import { fmtDate, humanize, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function CustomerDetail({ id }: { id: string }) {
  const { data: me } = useMe();
  const [edit, setEdit] = useState(false);
  const { data: c, isLoading } = useQuery({ queryKey: qk.customer(id), queryFn: () => api.customers.get(id) });

  const canOrder = can(me?.role, "quote:manage");
  const canService = can(me?.role, "service:assign");

  if (isLoading || !c) return <Skeleton className="h-72 w-full rounded-2xl" />;

  return (
    <div>
      <DetailHeader backHref="/customers" title={c.name} subtitle={c.phone ?? undefined}
        pills={c.code && <span className="rounded-md bg-muted px-2 py-0.5 font-mono text-xs text-muted-foreground">{c.code}</span>}
        actions={
          <>
            {canOrder && <Button asChild><Link href={`/quotations/new?customer=${c.id}`}><Plus className="size-4" /> New order</Link></Button>}
            {canService && <Button variant="outline" asChild><Link href={`/service/new?customer=${c.id}`}><Wrench className="size-4" /> New service</Link></Button>}
            <ActivityDialog resourceType="customer" resourceId={id} />
            <Button variant="ghost" size="icon" onClick={() => setEdit(true)}><Pencil className="size-4" /></Button>
          </>
        } />

      <Tabs defaultValue="overview">
        <TabsList className="mb-4">
          <TabsTrigger value="overview">Overview</TabsTrigger>
          <TabsTrigger value="orders">Orders</TabsTrigger>
          <TabsTrigger value="invoices">Invoices</TabsTrigger>
          <TabsTrigger value="warranties">Warranties</TabsTrigger>
          <TabsTrigger value="amcs">AMCs</TabsTrigger>
          <TabsTrigger value="products">Products</TabsTrigger>
          <TabsTrigger value="service">Service</TabsTrigger>
          <TabsTrigger value="installations">Installations</TabsTrigger>
        </TabsList>

        <TabsContent value="overview">
          <Section>
            <Field label="Phone" value={c.phone} />
            <Field label="Email" value={c.email} />
            <Field label="Site address" value={c.site_address} />
            <Field label="Billing address" value={c.billing_address} />
            <Field label="GSTIN" value={c.gstin} />
            <Field label="State" value={c.state ? `${c.state}${c.state_code ? ` (${c.state_code})` : ""}` : "—"} />
            <Field label="Customer since" value={fmtDate(c.created_at)} />
            {c.notes && <Field label="Notes" value={c.notes} />}
          </Section>
        </TabsContent>

        <TabsContent value="orders"><OrdersTab id={id} /></TabsContent>
        <TabsContent value="invoices"><InvoicesTab id={id} /></TabsContent>
        <TabsContent value="warranties"><WarrantiesTab id={id} /></TabsContent>
        <TabsContent value="amcs"><AmcsTab id={id} /></TabsContent>
        <TabsContent value="products"><ProductsTab id={id} /></TabsContent>
        <TabsContent value="service"><ServiceTab id={id} /></TabsContent>
        <TabsContent value="installations"><InstallationsTab id={id} /></TabsContent>
      </Tabs>

      <CustomerFormDialog open={edit} onOpenChange={setEdit} customer={c} />
    </div>
  );
}

function RowLink({ href, title, sub, right }: { href: string; title: string; sub?: string; right?: React.ReactNode }) {
  return (
    <Link href={href} className="flex items-center gap-3 border-b border-border py-3 last:border-0 hover:text-primary">
      <div className="min-w-0 flex-1">
        <p className="truncate text-sm font-medium">{title}</p>
        {sub && <p className="truncate text-xs text-muted-foreground">{sub}</p>}
      </div>
      {right}
    </Link>
  );
}

function OrdersTab({ id }: { id: string }) {
  const { data, isLoading } = useQuery({ queryKey: qk.orders({ customer_id: id }), queryFn: () => api.orders.list({ customer_id: id }) });
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data?.items ?? [];
  if (!items.length) return <EmptyState title="No orders" />;
  return <Section>{items.map((o) => (
    <RowLink key={o.id} href={`/orders/${o.id}`} title={`${o.order_number} · ${money(o.total_amount)}`}
      sub={fmtDate(o.created_at)} right={<StatusBadge status={o.payment_status} />} />
  ))}</Section>;
}

function InvoicesTab({ id }: { id: string }) {
  const { data, isLoading } = useQuery({ queryKey: qk.invoices({ customer_id: id }), queryFn: () => api.invoices.list({ customer_id: id }) });
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data?.items ?? [];
  if (!items.length) return <EmptyState title="No invoices" />;
  return <Section>{items.map((inv) => (
    <div key={inv.id} className="flex items-center gap-3 border-b border-border py-3 last:border-0">
      <div className="min-w-0 flex-1">
        <p className="text-sm font-medium">{inv.invoice_number} · {money(inv.total)}</p>
        <p className="text-xs text-muted-foreground">{fmtDate(inv.issued_at)}</p>
      </div>
      <StatusBadge status={inv.status} />
      <PdfActions loadPdf={() => api.invoices.pdf(inv.id)} loadLink={() => api.invoices.link(inv.id)} loadShare={(ch) => api.invoices.share(inv.id, ch)} />
    </div>
  ))}</Section>;
}

function WarrantiesTab({ id }: { id: string }) {
  const { data: me } = useMe();
  const [sellOpen, setSellOpen] = useState(false);
  const { data, isLoading } = useQuery({ queryKey: qk.warranties({ customer_id: id }), queryFn: () => api.warranties.list({ customer_id: id }) });
  const canSell = can(me?.role, "warranty_ext:sell");
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data?.items ?? [];
  return (
    <div className="space-y-4">
      {canSell && (
        <div className="flex justify-end">
          <Button size="sm" onClick={() => setSellOpen(true)}><ShieldPlus className="size-4" /> Sell extended warranty</Button>
        </div>
      )}
      {items.length === 0 ? (
        <EmptyState title="No warranties" />
      ) : (
        <Section>{items.map((w) => (
          <div key={w.id} className="flex items-center gap-3 border-b border-border py-3 last:border-0">
            <div className="min-w-0 flex-1">
              <p className="text-sm font-medium">{w.product_name ?? "—"}</p>
              <p className="text-xs text-muted-foreground">{w.total_months} mo · {fmtDate(w.start_date)} – {fmtDate(w.end_date)}</p>
            </div>
            <StatusBadge status={w.status} />
            <PdfActions label="Certificate" loadPdf={() => api.warranties.certificatePdf(w.id)} loadLink={() => api.warranties.certificateLink(w.id)} loadShare={(ch) => api.warranties.certificateShare(w.id, ch)} />
          </div>
        ))}</Section>
      )}
      <SellWarrantyExtensionDialog customerId={id} open={sellOpen} onOpenChange={setSellOpen} />
    </div>
  );
}

function AmcsTab({ id }: { id: string }) {
  const { data, isLoading } = useQuery({ queryKey: qk.amc({ customer_id: id }), queryFn: () => api.amc.list({ customer_id: id }) });
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data?.items ?? [];
  if (!items.length) return <EmptyState title="No AMC contracts" />;
  return <Section>{items.map((a) => (
    <RowLink key={a.id} href={`/amc/${a.id}`} title={`${a.contract_number} · ${a.plan}`}
      sub={`${a.visits_remaining}/${a.visits_included} visits left`} right={<StatusBadge status={a.status} />} />
  ))}</Section>;
}

function ProductsTab({ id }: { id: string }) {
  const { data, isLoading } = useQuery({ queryKey: qk.customerProducts(id), queryFn: () => api.customers.products(id) });
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  if (!data?.length) return <EmptyState title="No products yet." />;
  return <Section>{data.map((p, i) => (
    <div key={i} className="border-b border-border py-3 last:border-0">
      <div className="flex items-center justify-between gap-3">
        <p className="text-sm font-medium">{p.product_name}</p>
        <span className="text-xs text-muted-foreground tabular-nums">×{p.quantity}</span>
      </div>
      <dl className="mt-1.5 grid gap-1 text-xs text-muted-foreground sm:grid-cols-2">
        <div className="flex gap-1.5"><dt className="shrink-0">UPS4ME serials:</dt><dd className="font-mono text-foreground/80 break-all">{p.ups4me_serials.length ? p.ups4me_serials.join(", ") : "—"}</dd></div>
        <div className="flex gap-1.5"><dt className="shrink-0">Vendor serials:</dt><dd className="font-mono text-foreground/80 break-all">{p.vendor_serials.length ? p.vendor_serials.join(", ") : "—"}</dd></div>
        <div className="flex gap-1.5"><dt className="shrink-0">Invoice #:</dt><dd className="font-mono text-foreground/80">{p.invoice_number ?? "—"}</dd></div>
        <div className="flex gap-1.5"><dt className="shrink-0">Order #:</dt><dd className="font-mono text-foreground/80">{p.order_number ?? "—"}</dd></div>
      </dl>
    </div>
  ))}</Section>;
}

function ServiceTab({ id }: { id: string }) {
  const { data, isLoading } = useQuery({ queryKey: qk.services({ customer_id: id }), queryFn: () => api.services.list({ customer_id: id }) });
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data?.items ?? [];
  if (!items.length) return <EmptyState title="No service requests" />;
  return <Section>{items.map((s) => (
    <RowLink key={s.id} href={`/service/${s.id}`} title={`${s.service_number} · ${humanize(s.service_type)}`}
      sub={fmtDate(s.created_at)} right={<StatusBadge status={s.status} />} />
  ))}</Section>;
}

function InstallationsTab({ id }: { id: string }) {
  const { data, isLoading } = useQuery({ queryKey: qk.installations({ customer_id: id }), queryFn: () => api.installations.list({ customer_id: id }) });
  if (isLoading) return <Skeleton className="h-40 w-full rounded-2xl" />;
  const items = data?.items ?? [];
  if (!items.length) return <EmptyState title="No installations" />;
  return <Section>{items.map((j) => (
    <RowLink key={j.id} href={`/installations/${j.id}`} title={j.order_number ?? j.product_name ?? "Installation"}
      sub={`${fmtDate(j.created_at)}${j.technician_name ? ` · ${j.technician_name}` : ""}`}
      right={<StatusBadge status={j.status} />} />
  ))}</Section>;
}
