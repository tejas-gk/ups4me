import type { LucideIcon } from "lucide-react";

import { Card } from "@/components/ui/card";

type Tone = "primary" | "emerald" | "amber" | "rose" | "blue" | "slate";

export interface StatRow {
  value: string | number;
  label: string;
  tone?: Tone;
}

export function StatCard({
  label,
  value,
  icon: Icon,
  hint,
  rows,
}: {
  label: string;
  value?: string | number;
  icon: LucideIcon;
  hint?: string;
  tone?: Tone;
  rows?: StatRow[];
}) {
  return (
    <Card className="gap-3.5 p-4">
      <div className="flex items-center gap-2 text-muted-foreground">
        <Icon className="size-4 text-muted-foreground" />
        <p className="text-[13px] font-medium">{label}</p>
      </div>

      {rows ? (
        <div className="space-y-1.5">
          {rows.map((r) => (
            <div
              key={r.label}
              className="flex items-center justify-between rounded-lg border border-border px-3 py-2"
            >
              <span className="text-base font-semibold tabular-nums tracking-tight">{r.value}</span>
              <span className="text-xs font-medium text-muted-foreground">{r.label}</span>
            </div>
          ))}
        </div>
      ) : (
        <div>
          <p className="text-[26px] font-semibold leading-none tracking-tight tabular-nums">{value}</p>
          {hint && <p className="mt-2 text-xs text-muted-foreground">{hint}</p>}
        </div>
      )}
    </Card>
  );
}
