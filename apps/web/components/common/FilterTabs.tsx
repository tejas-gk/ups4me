"use client";

import { cn } from "@/lib/utils";

export interface FilterTab<K extends string> {
  key: K;
  label: string;
  count?: number;
}

/** Chip-style segmented filter with optional counts. Consistent across lists. */
export function FilterTabs<K extends string>({
  tabs, value, onChange, className,
}: {
  tabs: FilterTab<K>[];
  value: K;
  onChange: (k: K) => void;
  className?: string;
}) {
  return (
    <div className={cn("flex flex-wrap gap-2", className)}>
      {tabs.map((t) => {
        const active = t.key === value;
        return (
          <button
            key={t.key}
            onClick={() => onChange(t.key)}
            className={cn(
              "rounded-full border px-3.5 py-1.5 text-sm font-medium transition-colors",
              active
                ? "border-primary bg-primary/10 text-primary"
                : "border-border bg-card text-muted-foreground hover:text-foreground",
            )}
          >
            {t.label}
            {t.count !== undefined && (
              <span className={cn("ml-1.5 tabular-nums", active ? "text-primary" : "text-muted-foreground/70")}>
                {t.count}
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}
