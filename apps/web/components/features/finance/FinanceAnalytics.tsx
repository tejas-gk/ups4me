"use client";

import { useQuery } from "@tanstack/react-query";
import { useMemo, useState } from "react";
import {
  Award, Banknote, Building2, Coins, Contact, Download, FileText, Package, Percent,
  Receipt, ShieldCheck, ShoppingCart, Star, TrendingUp, Users, Wallet, Wrench,
} from "lucide-react";

import { BarSeries, ChartCard, DonutStatus, LineSeries, MeterList } from "@/components/common/charts";
import { PageHeader } from "@/components/common/PageHeader";
import { StatCard } from "@/components/common/StatCard";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import {
  Select, SelectContent, SelectItem, SelectTrigger, SelectValue,
} from "@/components/ui/select";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { NamedMoneyRow } from "@/lib/domain";
import { saveFile } from "@/lib/download";
import { money } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { isHoRole } from "@/lib/rbac";
import { cn } from "@/lib/utils";

type Range = "month" | "quarter" | "year";

function startOf(range: Range): string {
  const now = new Date();
  const d =
    range === "year" ? new Date(now.getFullYear(), 0, 1)
    : range === "quarter" ? new Date(now.getFullYear(), Math.floor(now.getMonth() / 3) * 3, 1)
    : new Date(now.getFullYear(), now.getMonth(), 1);
  return d.toISOString().slice(0, 10);
}

/** Last day of the selected range (inclusive), mirroring startOf's construction. */
function endOf(range: Range): string {
  const now = new Date();
  const d =
    range === "year" ? new Date(now.getFullYear(), 11, 31)
    : range === "quarter" ? new Date(now.getFullYear(), Math.floor(now.getMonth() / 3) * 3 + 3, 0)
    : new Date(now.getFullYear(), now.getMonth() + 1, 0);
  return d.toISOString().slice(0, 10);
}

const RANGES: { key: Range; label: string }[] = [
  { key: "month", label: "This month" },
  { key: "quarter", label: "This quarter" },
  { key: "year", label: "This year" },
];

const KINDS: { value: string; label: string }[] = [
  { value: "sale", label: "Sale" },
  { value: "warranty", label: "Warranty" },
  { value: "amc", label: "AMC" },
  { value: "service", label: "Service" },
];

/** The single analytics page: finance (revenue/GST/receivables) merged with the
 *  operational/CRM metrics that used to live on the separate Reports page
 *  (batch12). Calls both `finance.analytics` and `reports.overview` — the latter
 *  only needs `report:read`, which every viewer of this page holds. */
export function FinanceAnalytics() {
  const { data: me } = useMe();
  const ho = isHoRole(me?.role);
  const [range, setRange] = useState<Range>("month");
  const [franchiseId, setFranchiseId] = useState<string>("");
  const [source, setSource] = useState<string>("");

  const filters = useMemo(
    () => ({
      start: startOf(range),
      end: endOf(range),
      ...(franchiseId ? { franchise_id: franchiseId } : {}),
      ...(source ? { source } : {}),
    }),
    [range, franchiseId, source],
  );
  // Reports overview ignores the invoice-kind `source` filter — keep it separate.
  const reportFilters = useMemo(
    () => ({ start: startOf(range), end: endOf(range), ...(franchiseId ? { franchise_id: franchiseId } : {}) }),
    [range, franchiseId],
  );

  const { data, isLoading } = useQuery({
    queryKey: qk.financeAnalytics(filters),
    queryFn: () => api.finance.analytics(filters),
  });
  const { data: rep, isLoading: repLoading } = useQuery({
    queryKey: qk.report(reportFilters),
    queryFn: () => api.reports.overview(reportFilters),
  });
  const franchisesQ = useQuery({ queryKey: qk.franchises, queryFn: api.franchises.list, enabled: ho });

  const k = data?.kpis;
  const r = rep?.kpis;

  return (
    <div>
      <PageHeader
        title="Analytics"
        description="Revenue, GST and receivables alongside sales, service and CRM performance."
        actions={
          <>
            <Select value={source || "all"} onValueChange={(v) => setSource(v === "all" ? "" : v)}>
              <SelectTrigger className="w-40"><SelectValue placeholder="All kinds" /></SelectTrigger>
              <SelectContent>
                <SelectItem value="all">All kinds</SelectItem>
                {KINDS.map((kd) => (
                  <SelectItem key={kd.value} value={kd.value}>{kd.label}</SelectItem>
                ))}
              </SelectContent>
            </Select>
            {ho && (
              <Select value={franchiseId || "all"} onValueChange={(v) => setFranchiseId(v === "all" ? "" : v)}>
                <SelectTrigger className="w-52"><SelectValue placeholder="All franchises" /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="all">All franchises</SelectItem>
                  {(franchisesQ.data?.items ?? []).map((f) => (
                    <SelectItem key={f.id} value={f.id}>{f.name}</SelectItem>
                  ))}
                </SelectContent>
              </Select>
            )}
            <Button variant="outline"
              onClick={() => saveFile(() => api.finance.exportAnalytics(filters), "finance-analytics.xlsx", "analytics export")}>
              <Download className="size-4" /> Export Excel
            </Button>
          </>
        }
      />

      {/* Range chips */}
      <div className="mb-6 inline-flex rounded-xl border border-border bg-card p-1 shadow-card">
        {RANGES.map((rg) => (
          <button key={rg.key} onClick={() => setRange(rg.key)}
            className={cn(
              "rounded-lg px-3.5 py-1.5 text-sm font-medium transition-colors",
              range === rg.key ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground",
            )}>
            {rg.label}
          </button>
        ))}
      </div>

      {/* Finance KPI tiles */}
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-3 xl:grid-cols-4">
        <StatCard label="Net revenue" value={money(k?.net_revenue ?? 0)} icon={Receipt} hint="Taxable, ex-GST" />
        <StatCard label="Gross billed" value={money(k?.gross_billed ?? 0)} icon={Banknote} tone="blue" hint="Incl. GST" />
        <StatCard label="GST billed" value={money(k?.gst_billed ?? 0)} icon={Percent} tone="slate" />
        <StatCard label="Collected" value={money(k?.collected ?? 0)} icon={Wallet} tone="emerald" />
        <StatCard label="Outstanding" value={money(k?.outstanding ?? 0)} icon={Coins} tone="rose" />
        <StatCard label="Discount given" value={money(k?.discount_given ?? 0)} icon={TrendingUp} tone="amber" />
        <StatCard label="Invoices" value={k?.invoices ?? 0} icon={FileText} tone="blue" hint={`${k?.orders ?? 0} orders`} />
        <StatCard label="Avg invoice value" value={money(k?.avg_invoice_value ?? 0)} icon={ShoppingCart} />
      </div>

      {/* Operational / CRM KPI tiles (folded in from Reports) */}
      <div className="mt-4 grid grid-cols-2 gap-4 lg:grid-cols-4 xl:grid-cols-7">
        <StatCard label="Leads" value={r?.leads ?? 0} icon={Contact} tone="blue" />
        <StatCard label="Conversion" value={`${Math.round((r?.conversion_rate ?? 0) * 100)}%`} icon={Percent} />
        <StatCard label="Open service" value={r?.open_service ?? 0} icon={Wrench} tone="amber" />
        <StatCard label="Pending installs" value={r?.pending_installs ?? 0} icon={ShoppingCart} tone="blue" />
        <StatCard label="Pending quotes" value={r?.pending_quotations ?? 0} icon={FileText} />
        <StatCard label="Active warranties" value={r?.active_warranties ?? 0} icon={ShieldCheck} tone="emerald" />
        <StatCard label="Avg rating" value={(r?.avg_service_rating ?? 0).toFixed(1)} icon={Star} tone="amber" />
      </div>

      {/* Finance charts */}
      <div className="mt-6 grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Revenue by month" description="Net, taxable" empty={!isLoading && !data?.revenue_by_month.length}>
          <LineSeries data={data?.revenue_by_month ?? []} money />
        </ChartCard>
        <ChartCard title="GST by month" empty={!isLoading && !data?.gst_by_month.length}>
          <BarSeries data={data?.gst_by_month ?? []} money height={288} />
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
        <ChartCard title="Invoices" empty={!repLoading && !rep?.invoice_status_mix.length}>
          <DonutStatus data={rep?.invoice_status_mix ?? []} />
        </ChartCard>
      </div>

      {/* Operational / CRM charts (folded in from Reports) */}
      <div className="mt-6 grid grid-cols-1 gap-4 lg:grid-cols-2">
        <ChartCard title="Lead funnel" empty={!repLoading && !rep?.lead_funnel.length}>
          <MeterList data={rep?.lead_funnel ?? []} />
        </ChartCard>
        <ChartCard title="Lead sources" empty={!repLoading && !rep?.lead_sources.length}>
          <MeterList data={rep?.lead_sources ?? []} />
        </ChartCard>
        <ChartCard title="Service requests" empty={!repLoading && !rep?.service_by_status.length}>
          <MeterList data={rep?.service_by_status ?? []} />
        </ChartCard>
        <ChartCard title="Quotations" empty={!repLoading && !rep?.quotations_by_status.length}>
          <MeterList data={rep?.quotations_by_status ?? []} />
        </ChartCard>
        <ChartCard title="Installations" empty={!repLoading && !rep?.installs_by_status.length}>
          <MeterList data={rep?.installs_by_status ?? []} />
        </ChartCard>
        <ChartCard title="Warranty registrations" empty={!repLoading && !rep?.warranty_registrations.length}>
          <BarSeries data={rep?.warranty_registrations ?? []} height={240} />
        </ChartCard>
      </div>

      {/* Finance tables */}
      <div className="mt-6 grid grid-cols-1 gap-4 lg:grid-cols-2">
        <MoneyTable title="Top customers" icon={Users}
          head={["Customer", "Revenue", "Outstanding"]}
          rows={(data?.top_customers ?? []).map((r) => [r.name, money(r.revenue), money(r.outstanding)])} />
        <MoneyTable title="Top products" icon={Package}
          head={["Product", "Revenue", "Units"]}
          rows={(data?.top_products ?? []).map((r) => [r.name, money(r.revenue), r.units])} />
        <MoneyTable title="Top sales execs" icon={Award}
          head={["Executive", "Revenue", "Orders"]}
          rows={(data?.top_sales_execs ?? []).map((r) => [r.name, money(r.revenue), r.orders])} />
        {ho && (
          <MoneyTable title="By franchise" icon={Building2}
            head={["Franchise", "Revenue", "Outstanding"]}
            rows={(data?.by_franchise ?? []).map((r: NamedMoneyRow) => [r.name, money(r.revenue), money(r.outstanding)])} />
        )}
      </div>

      {/* Performance tables (folded in from Reports) */}
      <div className="mt-6 grid grid-cols-1 gap-4 lg:grid-cols-2">
        <PerfTable title="Executive performance" icon={Award}
          head={["Executive", "Leads", "Won", "Conv."]}
          rows={(rep?.executive_performance ?? []).map((row) => [row.name, row.leads, row.won, `${Math.round(row.conversion * 100)}%`])} />
        {ho && (
          <PerfTable title="Franchise performance" icon={Award}
            head={["Franchise", "Leads", "Orders", "Revenue"]}
            rows={(rep?.franchise_performance ?? []).map((row) => [row.name, row.leads, row.orders, money(row.revenue)])} />
        )}
      </div>
    </div>
  );
}

function MoneyTable({
  title, icon: Icon, head, rows,
}: {
  title: string; icon: typeof Award; head: string[]; rows: (string | number)[][];
}) {
  return <PerfTable title={title} icon={Icon} head={head} rows={rows} />;
}

function PerfTable({
  title, icon: Icon, head, rows,
}: {
  title: string; icon: typeof Award; head: string[]; rows: (string | number)[][];
}) {
  return (
    <Card className="shadow-card">
      <CardHeader className="pb-0">
        <CardTitle className="flex items-center gap-2 text-base">
          <Icon className="size-4 text-muted-foreground" /> {title}
        </CardTitle>
      </CardHeader>
      <CardContent>
        {rows.length === 0 ? (
          <div className="grid h-28 place-items-center text-sm text-muted-foreground">No data.</div>
        ) : (
          <table className="w-full text-sm">
            <thead>
              <tr className="border-b border-border text-left text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                {head.map((h, i) => (
                  <th key={h} className={cn("py-2", i > 0 && "text-right")}>{h}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((row, ri) => (
                <tr key={ri} className="border-b border-border/60 last:border-0">
                  {row.map((c, ci) => (
                    <td key={ci} className={cn("py-2.5 tabular-nums", ci === 0 ? "font-medium" : "text-right text-muted-foreground")}>
                      {c}
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </CardContent>
    </Card>
  );
}
