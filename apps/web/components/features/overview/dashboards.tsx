"use client";

import { useQuery } from "@tanstack/react-query";
import {
  Banknote, Bell, Boxes, Building2, CalendarCheck, ClipboardList, Coins, Contact, FileText,
  Package, PackageSearch, Percent, Receipt, Settings, ShoppingCart, Store, Tag, TrendingUp,
  Truck, UserCog, Users, Wallet, Warehouse, Wrench,
} from "lucide-react";

import { BarSeries, ChartCard, DonutStatus, MeterList } from "@/components/common/charts";
import { QuickLinkCard } from "@/components/common/QuickLinkCard";
import { StatCard } from "@/components/common/StatCard";
import { StatusBadge } from "@/components/common/StatusBadge";
import { Card } from "@/components/ui/card";
import { api } from "@/lib/api/endpoints";
import type { NamedMoneyRow, SeriesPoint } from "@/lib/domain";
import { humanize, money } from "@/lib/format";
import { qk } from "@/lib/query/keys";

/** NamedMoneyRow[] → SeriesPoint[] keyed on revenue, for meters/charts. */
function byRevenue(rows: NamedMoneyRow[] | undefined): SeriesPoint[] {
  return (rows ?? []).map((r) => ({ label: r.name, value: r.revenue }));
}

function SectionTitle({ children }: { children: React.ReactNode }) {
  return <h3 className="mb-3 mt-2 text-sm font-semibold text-muted-foreground">{children}</h3>;
}

function LinkGrid({ children }: { children: React.ReactNode }) {
  return <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-3">{children}</div>;
}

function KpiGrid({ children }: { children: React.ReactNode }) {
  return <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">{children}</div>;
}

// ── Report-enabled roles (HO Exec / Admin / Franchisee) ───────────────────────
export function ExecutiveDashboard() {
  const { data, isLoading } = useQuery({ queryKey: qk.report(), queryFn: () => api.reports.overview() });
  const k = data?.kpis;
  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="Revenue (net)" value={money(k?.total_revenue ?? 0)} icon={Receipt} hint="Taxable, this scope" />
        <StatCard label="Outstanding" value={money(k?.outstanding ?? 0)} icon={Coins} tone="rose" hint={`${money(k?.collected ?? 0)} collected`} />
        <StatCard label="Orders" value={k?.orders ?? 0} icon={ShoppingCart} tone="blue" hint={`${k?.invoices ?? 0} invoices`} />
        <StatCard label="Lead conversion" value={`${Math.round((k?.conversion_rate ?? 0) * 100)}%`} icon={Contact} tone="emerald" hint={`${k?.leads ?? 0} leads`} />
        <StatCard label="Open service" value={k?.open_service ?? 0} icon={Wrench} tone="amber" hint={`${k?.pending_installs ?? 0} installs pending`} />
      </KpiGrid>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Revenue by month" empty={!isLoading && !data?.revenue_by_month.length}>
          <BarSeries data={data?.revenue_by_month ?? []} money />
        </ChartCard>
        <ChartCard title="Payment status" empty={!isLoading && !data?.payment_mix.length}>
          <DonutStatus data={data?.payment_mix ?? []} />
        </ChartCard>
      </div>
      <ChartCard title="Lead funnel" empty={!isLoading && !data?.lead_funnel.length}>
        <MeterList data={data?.lead_funnel ?? []} />
      </ChartCard>

      <div>
        <SectionTitle>Jump to</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/leads" icon={Contact} title="Leads" subtitle="Pipeline & follow-ups" />
          <QuickLinkCard href="/orders" icon={ShoppingCart} title="Orders" subtitle="Fulfilment & billing" />
          <QuickLinkCard href="/finance" icon={FileText} title="Analytics" subtitle="Every metric & export" />
        </LinkGrid>
      </div>
    </div>
  );
}

// ── Finance ───────────────────────────────────────────────────────────────────
export function FinanceDashboard() {
  const { data, isLoading } = useQuery({
    queryKey: qk.financeAnalytics(),
    queryFn: () => api.finance.analytics(),
  });
  const k = data?.kpis;
  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="Net revenue" value={money(k?.net_revenue ?? 0)} icon={Receipt} hint="Taxable, ex-GST" />
        <StatCard label="Gross billed" value={money(k?.gross_billed ?? 0)} icon={Banknote} tone="blue" hint="Incl. GST" />
        <StatCard label="GST billed" value={money(k?.gst_billed ?? 0)} icon={Percent} tone="slate" />
        <StatCard label="Collected" value={money(k?.collected ?? 0)} icon={Wallet} tone="emerald" />
        <StatCard label="Outstanding" value={money(k?.outstanding ?? 0)} icon={Coins} tone="rose" />
        <StatCard label="Discount given" value={money(k?.discount_given ?? 0)} icon={Tag} tone="amber" />
        <StatCard label="Invoices" value={k?.invoices ?? 0} icon={FileText} tone="blue" hint={`${k?.orders ?? 0} orders`} />
        <StatCard label="Avg invoice value" value={money(k?.avg_invoice_value ?? 0)} icon={TrendingUp} />
      </KpiGrid>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Revenue by month" description="Net, taxable" empty={!isLoading && !data?.revenue_by_month.length}>
          <BarSeries data={data?.revenue_by_month ?? []} money />
        </ChartCard>
        <ChartCard title="Revenue by kind" empty={!isLoading && !data?.revenue_by_kind.length}>
          <BarSeries data={data?.revenue_by_kind ?? []} money height={240} />
        </ChartCard>
        <ChartCard title="Receivables aging" description="Outstanding by age bucket" empty={!isLoading && !data?.receivables_aging.length}>
          <BarSeries data={data?.receivables_aging ?? []} money height={240} />
        </ChartCard>
        <ChartCard title="Payment mix (amount)" empty={!isLoading && !data?.payment_amount_mix.length}>
          <DonutStatus data={data?.payment_amount_mix ?? []} />
        </ChartCard>
      </div>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-3">
        <ChartCard title="Top customers" empty={!isLoading && !data?.top_customers.length}>
          <MeterList data={byRevenue(data?.top_customers)} money />
        </ChartCard>
        <ChartCard title="Top products" empty={!isLoading && !data?.top_products.length}>
          <MeterList data={byRevenue(data?.top_products)} money />
        </ChartCard>
        <ChartCard title="Top sales execs" empty={!isLoading && !data?.top_sales_execs.length}>
          <MeterList data={byRevenue(data?.top_sales_execs)} money />
        </ChartCard>
      </div>

      <div>
        <SectionTitle>Jump to</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/finance" icon={TrendingUp} title="Full analytics" subtitle="Filter, drill down & export" />
          <QuickLinkCard href="/invoices" icon={Receipt} title="Invoices" subtitle="Billing & payments" />
          <QuickLinkCard href="/procurement" icon={PackageSearch} title="Procurement" subtitle="Approve purchase orders" />
        </LinkGrid>
      </div>
    </div>
  );
}

// ── Sales Executive ───────────────────────────────────────────────────────────
export function SalesDashboard() {
  const leadsQ = useQuery({ queryKey: qk.leads({ dash: 1 }), queryFn: () => api.leads.list({ page_size: 100 }) });
  const leads = leadsQ.data?.items ?? [];
  const isDone = (s: string) => s === "won" || s === "lost";
  const active = leads.filter((l) => !isDone(l.status)).length;
  const won = leads.filter((l) => l.status === "won").length;
  const funnel = ["new", "contacted", "qualified", "quotation_sent", "negotiation", "won"].map((s) => ({
    label: humanize(s), value: leads.filter((l) => l.status === s).length,
  }));
  const recent = [...leads].slice(0, 6);
  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="New leads" value={leads.filter((l) => l.status === "new").length} icon={Contact} />
        <StatCard label="Active" value={active} icon={ClipboardList} tone="amber" />
        <StatCard label="Won" value={won} icon={ShoppingCart} tone="emerald" />
        <StatCard label="Total leads" value={leads.length} icon={Users} tone="blue" />
      </KpiGrid>
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Pipeline funnel" empty={!leadsQ.isLoading && !leads.length}>
          <MeterList data={funnel} />
        </ChartCard>
        <RecentList title="Recent leads" empty={!leadsQ.isLoading && !recent.length}
          rows={recent.map((l) => ({ id: l.id, href: `/leads/${l.id}`, title: l.customer_name, sub: l.lead_number, status: l.status }))} />
      </div>
      <div>
        <SectionTitle>Jump to</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/leads" icon={Contact} title="Leads" subtitle="Your pipeline" />
          <QuickLinkCard href="/quotations" icon={FileText} title="Quotations" subtitle="Draft & send" />
          <QuickLinkCard href="/customers" icon={Users} title="Customers" subtitle="Accounts & history" />
        </LinkGrid>
      </div>
    </div>
  );
}

// ── Warehouse Manager ─────────────────────────────────────────────────────────
// The manager plans + approves and ASSIGNS warehouse executives to obtain/dispatch;
// the dashboard is the action queue + executive oversight (no low-stock chart —
// low stock is a single stat with a jump link).
export function WarehouseDashboard() {
  const poQ = useQuery({ queryKey: qk.procurement({ dash: 1 }), queryFn: () => api.procurement.list({ page_size: 100 }) });
  const demandQ = useQuery({ queryKey: qk.demand, queryFn: () => api.inventory.demand() });
  const dispQ = useQuery({ queryKey: qk.dispatches({ dash: 1 }), queryFn: () => api.dispatch.list({ page_size: 100 }) });
  const pos = poQ.data?.items ?? [];
  const disp = dispQ.data?.items ?? [];

  const toApprove = pos.filter((p) => p.status === "requested").length;
  const toOrder = pos.filter((p) => p.status === "approved").length;
  // Partially received POs are still with an executive — count them as in obtain.
  const ordered = pos.filter((p) => p.status === "ordered" || p.status === "partially_received");
  const obtainUnassigned = ordered.filter((p) => !p.assigned_executive_id).length;
  const obtainAssigned = ordered.length - obtainUnassigned;

  const dispatchRequests = disp.filter((d) => d.status === "requested").length;
  const approved = disp.filter((d) => d.status === "approved");
  const shipUnassigned = approved.filter((d) => !d.assigned_executive_id).length;
  const inTransit = disp.filter((d) => d.status === "dispatched").length;
  const centralLow = demandQ.data?.central_low ?? [];

  const poQueue = [
    { label: "Awaiting approval", value: toApprove },
    { label: "Approved — to order", value: toOrder },
    { label: "Ordered — assign an executive", value: obtainUnassigned },
    { label: "Ordered — obtain in progress", value: obtainAssigned },
  ];
  const dispatchQueue = [
    { label: "New stock requests", value: dispatchRequests },
    { label: "Locked — assign an executive", value: shipUnassigned },
    { label: "In transit", value: inTransit },
  ];

  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="POs to approve" value={toApprove} icon={PackageSearch} tone="amber" />
        <StatCard label="Obtain to assign" value={obtainUnassigned} icon={Boxes} tone="blue" hint={`${obtainAssigned} in progress`} />
        <StatCard label="Dispatch to assign" value={shipUnassigned} icon={Truck} tone="amber" hint={`${inTransit} in transit`} />
        <StatCard label="Low central stock" value={centralLow.length} icon={Warehouse} tone="rose" hint="Review & reorder" />
      </KpiGrid>
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Procurement queue" description="Purchase orders by stage">
          <MeterList data={poQueue} />
        </ChartCard>
        <ChartCard title="Dispatch queue" description="Outbound stock by stage">
          <MeterList data={dispatchQueue} />
        </ChartCard>
      </div>
      <div>
        <SectionTitle>Jump to</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/procurement" icon={PackageSearch} title="Procurement" subtitle="Approve, order & assign" badge={toApprove + toOrder + obtainUnassigned} />
          <QuickLinkCard href="/dispatch" icon={Truck} title="Dispatch" subtitle="Lock & assign executives" badge={dispatchRequests + shipUnassigned} />
          <QuickLinkCard href="/inventory" icon={Warehouse} title="Inventory" subtitle="Stock, serials & low stock" />
          <QuickLinkCard href="/vendors" icon={Store} title="Vendors" subtitle="Supplier master" />
        </LinkGrid>
      </div>
    </div>
  );
}

// ── Admin (Administration only) ────────────────────────────────────────────────
export function AdminDashboard() {
  const usersQ = useQuery({ queryKey: qk.users({ page_size: 1 }), queryFn: () => api.users.list({ page_size: 1 }) });
  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: api.franchises.list });
  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="Users" value={usersQ.data?.total ?? 0} icon={Users} tone="blue" />
        <StatCard label="Franchises" value={franchisesQ.data?.items.length ?? 0} icon={Building2} tone="emerald" />
      </KpiGrid>
      <div>
        <SectionTitle>Administration</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/admin/users" icon={UserCog} title="Users" subtitle="Accounts & roles" />
          <QuickLinkCard href="/admin/franchises" icon={Building2} title="Franchises" subtitle="Branches" />
          <QuickLinkCard href="/admin/products" icon={Package} title="Products" subtitle="Catalog master" />
          <QuickLinkCard href="/admin/product-types" icon={Boxes} title="Product Types" subtitle="Fields & routing" />
          <QuickLinkCard href="/admin/amc-plans" icon={CalendarCheck} title="AMC Plans" subtitle="Plan catalog" />
          <QuickLinkCard href="/vendors" icon={Store} title="Vendors" subtitle="Supplier master" />
          <QuickLinkCard href="/admin/notifications" icon={Bell} title="Notifications" subtitle="Routing & templates" />
          <QuickLinkCard href="/admin/settings" icon={Settings} title="Settings" subtitle="GST & company" />
        </LinkGrid>
      </div>
    </div>
  );
}

// ── Service Manager ───────────────────────────────────────────────────────────
export function ServiceManagerDashboard() {
  const svcQ = useQuery({ queryKey: qk.services({ dash: 1 }), queryFn: () => api.services.list({ page_size: 100 }) });
  const svc = svcQ.data?.items ?? [];
  const active = svc.filter((s) => !["open", "completed", "closed", "cancelled"].includes(s.status)).length;
  const byStatus = ["open", "assigned", "in_progress", "completed", "closed"].map((s) => ({
    label: humanize(s), value: svc.filter((x) => x.status === s).length,
  }));
  const recent = svc.filter((s) => s.status !== "closed").slice(0, 6);
  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="Open" value={svc.filter((s) => s.status === "open").length} icon={Wrench} tone="amber" />
        <StatCard label="Active" value={active} icon={ClipboardList} tone="blue" />
        <StatCard label="Completed" value={svc.filter((s) => s.status === "completed").length} icon={CalendarCheck} tone="emerald" />
        <StatCard label="Closed" value={svc.filter((s) => s.status === "closed").length} icon={Wrench} />
      </KpiGrid>
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Service requests" empty={!svcQ.isLoading && !svc.length}>
          <MeterList data={byStatus} />
        </ChartCard>
        <RecentList title="Needs attention" empty={!svcQ.isLoading && !recent.length}
          rows={recent.map((s) => ({ id: s.id, href: `/service/${s.id}`, title: s.customer.name, sub: `${s.service_number} · ${humanize(s.service_type)}`, status: s.status }))} />
      </div>
      <div>
        <SectionTitle>Jump to</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/service" icon={Wrench} title="Service requests" subtitle="Assign & review" />
          <QuickLinkCard href="/installations" icon={ClipboardList} title="Installations" subtitle="Schedule & monitor" />
        </LinkGrid>
      </div>
    </div>
  );
}

// ── Customer Support ──────────────────────────────────────────────────────────
export function SupportDashboard() {
  const svcQ = useQuery({ queryKey: qk.services({ dash: 1 }), queryFn: () => api.services.list({ page_size: 100 }) });
  const amcQ = useQuery({ queryKey: qk.amcSummary, queryFn: () => api.amc.summary() });
  const svc = svcQ.data?.items ?? [];
  const open = svc.filter((s) => s.status === "open").length;
  const inProg = svc.filter((s) => !["open", "closed", "cancelled", "completed"].includes(s.status)).length;
  const recent = svc.filter((s) => s.status !== "closed").slice(0, 6);
  return (
    <div className="space-y-6">
      <KpiGrid>
        <StatCard label="Open service" value={open} icon={Wrench} tone="amber" />
        <StatCard label="In progress" value={inProg} icon={ClipboardList} tone="blue" />
        <StatCard label="Active AMCs" value={amcQ.data?.active ?? 0} icon={CalendarCheck} tone="emerald" hint={`${amcQ.data?.expiring_soon ?? 0} expiring`} />
        <StatCard label="Closed" value={svc.filter((s) => s.status === "closed").length} icon={CalendarCheck} />
      </KpiGrid>
      <RecentList title="Needs attention" empty={!svcQ.isLoading && !recent.length}
        rows={recent.map((s) => ({ id: s.id, href: `/service/${s.id}`, title: s.customer.name, sub: `${s.service_number} · ${humanize(s.service_type)}`, status: s.status }))} />
      <div>
        <SectionTitle>Jump to</SectionTitle>
        <LinkGrid>
          <QuickLinkCard href="/service" icon={Wrench} title="Service requests" subtitle="Raise & track" />
          <QuickLinkCard href="/customers" icon={Users} title="Customers" subtitle="Accounts & history" />
          <QuickLinkCard href="/amc" icon={CalendarCheck} title="AMC" subtitle="Contracts & visits" />
        </LinkGrid>
      </div>
    </div>
  );
}

// Shared "recent rows" list.
function RecentList({
  title, rows, empty,
}: {
  title: string; empty?: boolean;
  rows: { id: string; href: string; title: string; sub: string; status: string }[];
}) {
  return (
    <ChartCard title={title} empty={empty}>
      <ul className="-mt-2 divide-y divide-border">
        {rows.map((r) => (
          <li key={r.id}>
            <a href={r.href} className="flex items-center gap-3 py-3 transition-colors hover:text-primary">
              <div className="min-w-0 flex-1">
                <p className="truncate text-sm font-medium">{r.title}</p>
                <p className="truncate text-xs text-muted-foreground">{r.sub}</p>
              </div>
              <StatusBadge status={r.status} />
            </a>
          </li>
        ))}
      </ul>
    </ChartCard>
  );
}

export function EmptyCard({ text }: { text: string }) {
  return (
    <Card className="shadow-card grid h-40 place-items-center text-sm text-muted-foreground">
      {text}
    </Card>
  );
}
