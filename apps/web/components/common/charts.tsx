"use client";

import {
  Area, AreaChart, Bar, BarChart, CartesianGrid, Cell, Pie, PieChart,
  ResponsiveContainer, Tooltip, XAxis, YAxis,
} from "recharts";

import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import type { SeriesPoint } from "@/lib/domain";
import { moneyCompact, money as fmtMoney } from "@/lib/format";
import { cn } from "@/lib/utils";

export const CHART_COLORS = [
  "var(--chart-1)", "var(--chart-2)", "var(--chart-3)", "var(--chart-4)", "var(--chart-5)",
];

/** A single-hue accent ramp — monochrome categorical fills that read as one system
 *  instead of a rainbow (which looks generic/AI-generated). */
const RAMP = [
  "var(--primary)",
  "color-mix(in oklab, var(--primary) 55%, var(--muted))",
  "color-mix(in oklab, var(--primary) 32%, var(--muted))",
  "var(--muted-foreground)",
  "color-mix(in oklab, var(--muted-foreground) 45%, var(--muted))",
];

const tooltipStyle = {
  borderRadius: 12,
  border: "1px solid var(--border)",
  background: "var(--card)",
  color: "var(--foreground)",
  fontSize: 12,
  boxShadow: "0 8px 24px -12px rgba(16,24,40,0.25)",
} as const;

/** A titled card that frames a chart, with an empty-state fallback. */
export function ChartCard({
  title, description, children, className, empty,
}: {
  title: string;
  description?: string;
  children: React.ReactNode;
  className?: string;
  empty?: boolean;
}) {
  return (
    <Card className={cn("shadow-card", className)}>
      <CardHeader className="pb-0">
        <CardTitle className="text-base">{title}</CardTitle>
        {description && <p className="text-sm text-muted-foreground">{description}</p>}
      </CardHeader>
      <CardContent>
        {empty ? (
          <div className="grid h-56 place-items-center text-sm text-muted-foreground">
            No data for this period.
          </div>
        ) : (
          children
        )}
      </CardContent>
    </Card>
  );
}

export function BarSeries({ data, money = false, height = 288 }: { data: SeriesPoint[]; money?: boolean; height?: number }) {
  return (
    <div style={{ height }} className="w-full">
      <ResponsiveContainer width="100%" height="100%">
        <BarChart data={data} margin={{ left: -12, right: 8, top: 8 }}>
          <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="var(--border)" />
          <XAxis dataKey="label" tick={{ fontSize: 11, fill: "var(--muted-foreground)" }}
            angle={data.length > 6 ? -20 : 0} textAnchor={data.length > 6 ? "end" : "middle"}
            height={data.length > 6 ? 56 : 30} interval={0} />
          <YAxis allowDecimals={false} tick={{ fontSize: 11, fill: "var(--muted-foreground)" }}
            tickFormatter={money ? (v: number) => moneyCompact(v) : undefined} width={money ? 52 : 34} />
          <Tooltip cursor={{ fill: "var(--accent)" }} contentStyle={tooltipStyle}
            formatter={money ? (v) => fmtMoney(Number(v)) : undefined} />
          <Bar dataKey="value" fill="var(--primary)" radius={[6, 6, 0, 0]} maxBarSize={48} />
        </BarChart>
      </ResponsiveContainer>
    </div>
  );
}

export function LineSeries({ data, money = false, height = 288 }: { data: SeriesPoint[]; money?: boolean; height?: number }) {
  return (
    <div style={{ height }} className="w-full">
      <ResponsiveContainer width="100%" height="100%">
        <AreaChart data={data} margin={{ left: -12, right: 8, top: 8 }}>
          <defs>
            <linearGradient id="areaFill" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--primary)" stopOpacity={0.22} />
              <stop offset="100%" stopColor="var(--primary)" stopOpacity={0} />
            </linearGradient>
          </defs>
          <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="var(--border)" />
          <XAxis dataKey="label" tick={{ fontSize: 11, fill: "var(--muted-foreground)" }} />
          <YAxis tick={{ fontSize: 11, fill: "var(--muted-foreground)" }}
            tickFormatter={money ? (v: number) => moneyCompact(v) : undefined} width={money ? 52 : 34} />
          <Tooltip contentStyle={tooltipStyle} formatter={money ? (v) => fmtMoney(Number(v)) : undefined} />
          <Area type="monotone" dataKey="value" stroke="var(--primary)" strokeWidth={2.5}
            fill="url(#areaFill)" />
        </AreaChart>
      </ResponsiveContainer>
    </div>
  );
}

export function DonutStatus({ data, height = 240 }: { data: SeriesPoint[]; height?: number }) {
  const total = data.reduce((s, d) => s + d.value, 0);
  return (
    <div className="flex flex-col items-center gap-4 sm:flex-row" style={{ minHeight: height }}>
      <div style={{ height, width: height }} className="shrink-0">
        <ResponsiveContainer width="100%" height="100%">
          <PieChart>
            <Pie data={data} dataKey="value" nameKey="label" innerRadius="68%" outerRadius="100%"
              paddingAngle={data.length > 1 ? 2 : 0} strokeWidth={0}>
              {data.map((_, i) => (
                <Cell key={i} fill={RAMP[i % RAMP.length]} />
              ))}
            </Pie>
            <Tooltip contentStyle={tooltipStyle} />
          </PieChart>
        </ResponsiveContainer>
      </div>
      <ul className="w-full space-y-2">
        {data.map((d, i) => (
          <li key={d.label} className="flex items-center gap-2.5 text-sm">
            <span className="size-2.5 shrink-0 rounded-full"
              style={{ background: RAMP[i % RAMP.length] }} />
            <span className="flex-1 text-muted-foreground">{d.label}</span>
            <span className="font-semibold tabular-nums">{d.value}</span>
            <span className="w-10 text-right text-xs text-muted-foreground tabular-nums">
              {total ? Math.round((d.value / total) * 100) : 0}%
            </span>
          </li>
        ))}
      </ul>
    </div>
  );
}

/** Horizontal meters — funnels & status mixes read cleaner than tiny bars. */
export function MeterList({ data, money = false }: { data: SeriesPoint[]; money?: boolean }) {
  const max = Math.max(1, ...data.map((d) => d.value));
  return (
    <ul className="space-y-3">
      {data.map((d, i) => (
        <li key={d.label}>
          <div className="mb-1 flex items-center justify-between text-sm">
            <span className="text-muted-foreground">{d.label}</span>
            <span className="font-semibold tabular-nums">{money ? fmtMoney(d.value) : d.value}</span>
          </div>
          <div className="h-2 overflow-hidden rounded-full bg-muted">
            <div className="h-full rounded-full"
              style={{ width: `${(d.value / max) * 100}%`, background: RAMP[i % RAMP.length] }} />
          </div>
        </li>
      ))}
    </ul>
  );
}
