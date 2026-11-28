"use client";

import { Check, ChevronLeft, ChevronRight, ChevronsUpDown, Search, X } from "lucide-react";
import { useMemo, useState } from "react";

import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";

export interface Option {
  value: string;
  label: string;
  sub?: string;
  /** Optional grouping value a filter can match against. */
  group?: string;
}

/** An optional dropdown filter inside the picker (e.g. by category/type). */
export interface PickerFilter {
  id: string;
  label: string;
  options: { value: string; label: string }[];
  test: (o: Option, value: string) => boolean;
}

const PAGE = 25;
const ALL = "all";

/** A searchable single-select for long lists (products, customers, vendors …).
 *  Opens a page-centered modal with a prominent search, optional filters and a
 *  paginated list — the same API as before, so every call site upgrades. */
export function SearchSelect({
  options, value, onChange, placeholder = "Select…", searchPlaceholder = "Search…",
  className, disabled, title, filters, emptyText = "No matches.",
}: {
  options: Option[];
  value: string | null;
  onChange: (value: string) => void;
  placeholder?: string;
  searchPlaceholder?: string;
  className?: string;
  disabled?: boolean;
  title?: string;
  filters?: PickerFilter[];
  emptyText?: string;
}) {
  const [open, setOpen] = useState(false);
  const [q, setQ] = useState("");
  const [filterState, setFilterState] = useState<Record<string, string>>({});
  const [page, setPage] = useState(0);
  const selected = options.find((o) => o.value === value);

  function openPicker() {
    setQ("");
    setFilterState({});
    setPage(0);
    setOpen(true);
  }

  const filtered = useMemo(() => {
    const s = q.trim().toLowerCase();
    return options.filter((o) => {
      if (s && !(o.label.toLowerCase().includes(s) || (o.sub ?? "").toLowerCase().includes(s))) return false;
      for (const f of filters ?? []) {
        const v = filterState[f.id] ?? ALL;
        if (v !== ALL && !f.test(o, v)) return false;
      }
      return true;
    });
  }, [q, options, filters, filterState]);

  const pageCount = Math.max(1, Math.ceil(filtered.length / PAGE));
  const safePage = Math.min(page, pageCount - 1);
  const paged = filtered.slice(safePage * PAGE, safePage * PAGE + PAGE);

  function pick(v: string) {
    onChange(v);
    setOpen(false);
  }

  return (
    <>
      <Button
        type="button"
        variant="outline"
        role="combobox"
        disabled={disabled}
        onClick={openPicker}
        className={cn("h-11 w-full justify-between font-normal", !selected && "text-muted-foreground", className)}
      >
        <span className="truncate">{selected ? selected.label : placeholder}</span>
        <ChevronsUpDown className="size-4 shrink-0 opacity-50" />
      </Button>

      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="max-w-xl gap-4 p-0">
          <DialogHeader className="px-5 pt-5">
            <DialogTitle>{title ?? placeholder}</DialogTitle>
          </DialogHeader>

          <div className="flex flex-col gap-3 px-5 sm:flex-row sm:items-center">
            <div className="relative flex-1">
              <Search className="pointer-events-none absolute left-3.5 top-1/2 size-4.5 -translate-y-1/2 text-muted-foreground" />
              <Input
                value={q}
                onChange={(e) => { setQ(e.target.value); setPage(0); }}
                placeholder={searchPlaceholder}
                autoFocus
                className="h-11 pl-11 pr-9 text-[15px]"
              />
              {q && (
                <button type="button" onClick={() => setQ("")}
                  className="absolute right-3 top-1/2 -translate-y-1/2 rounded-md p-0.5 text-muted-foreground hover:bg-muted hover:text-foreground"
                  aria-label="Clear search">
                  <X className="size-4" />
                </button>
              )}
            </div>
            {(filters ?? []).map((f) => (
              <Select key={f.id} value={filterState[f.id] ?? ALL}
                onValueChange={(v) => { setFilterState((s) => ({ ...s, [f.id]: v })); setPage(0); }}>
                <SelectTrigger className="h-11 w-full sm:w-44"><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value={ALL}>All {f.label.toLowerCase()}</SelectItem>
                  {f.options.map((o) => <SelectItem key={o.value} value={o.value}>{o.label}</SelectItem>)}
                </SelectContent>
              </Select>
            ))}
          </div>

          <div className="max-h-[50vh] min-h-32 overflow-y-auto border-t border-border px-2 py-1.5">
            {paged.length === 0 ? (
              <p className="px-3 py-10 text-center text-sm text-muted-foreground">{emptyText}</p>
            ) : (
              <div className="divide-y divide-border/60">
                {paged.map((o) => (
                  <button key={o.value} type="button" onClick={() => pick(o.value)}
                    className="flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-left text-sm hover:bg-accent">
                    <Check className={cn("size-4 shrink-0", o.value === value ? "text-primary opacity-100" : "opacity-0")} />
                    <span className="min-w-0 flex-1">
                      <span className="block truncate font-medium">{o.label}</span>
                      {o.sub && <span className="block truncate text-xs text-muted-foreground">{o.sub}</span>}
                    </span>
                  </button>
                ))}
              </div>
            )}
          </div>

          {filtered.length > 0 && (
            <div className="flex items-center justify-between gap-3 border-t border-border px-5 py-3 text-sm text-muted-foreground">
              <span className="tabular-nums">
                {safePage * PAGE + 1}–{Math.min(filtered.length, (safePage + 1) * PAGE)} of {filtered.length}
              </span>
              {pageCount > 1 && (
                <div className="flex items-center gap-1">
                  <Button variant="outline" size="sm" className="h-8 px-2.5" disabled={safePage === 0}
                    onClick={() => setPage(Math.max(0, safePage - 1))}>
                    <ChevronLeft className="size-4" /> Prev
                  </Button>
                  <span className="px-1.5 tabular-nums">{safePage + 1}/{pageCount}</span>
                  <Button variant="outline" size="sm" className="h-8 px-2.5" disabled={safePage >= pageCount - 1}
                    onClick={() => setPage(Math.min(pageCount - 1, safePage + 1))}>
                    Next <ChevronRight className="size-4" />
                  </Button>
                </div>
              )}
            </div>
          )}
        </DialogContent>
      </Dialog>
    </>
  );
}
