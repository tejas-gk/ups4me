"use client";

import {
  type ColumnDef,
  flexRender,
  getCoreRowModel,
  useReactTable,
} from "@tanstack/react-table";

import { ChevronLeft, ChevronRight, Search, X } from "lucide-react";
import { useRouter } from "next/navigation";
import { useMemo, useState } from "react";

import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";

/** A dropdown filter. `test` is applied only when a concrete value (not "all")
 *  is selected, so derived filters (overdue, due, mine…) work as well as plain
 *  status equality. Option counts are computed automatically over the data. */
export interface TableFilter<T> {
  id: string;
  label: string;
  options: { value: string; label: string }[];
  test: (row: T, value: string) => boolean;
  /** Hide the per-option counts (e.g. very large lists). */
  hideCounts?: boolean;
}

interface DataTableProps<T> {
  columns: ColumnDef<T, unknown>[];
  data: T[];
  isLoading?: boolean;
  emptyText?: string;
  /** When set, the whole row navigates to this href on click. */
  rowHref?: (row: T) => string;
  /** Enables the prominent search box; matches the query against this string. */
  searchAccessor?: (row: T) => string;
  searchPlaceholder?: string;
  /** Dropdown filters rendered in the toolbar. */
  filters?: TableFilter<T>[];
  /** Preselected filter values, keyed by filter id. */
  initialFilters?: Record<string, string>;
  /** Extra toolbar controls, right-aligned (e.g. an HO franchise selector). */
  toolbarExtra?: React.ReactNode;
  /** Trailing per-row action cell (edit / delete / menu). */
  rowActions?: (row: T) => React.ReactNode;
  rowActionsHeader?: string;
  pageSize?: number;
}

const ALL = "all";

export function DataTable<T>({
  columns,
  data,
  isLoading,
  emptyText = "No results.",
  rowHref,
  searchAccessor,
  searchPlaceholder = "Search",
  filters,
  initialFilters,
  toolbarExtra,
  rowActions,
  rowActionsHeader = "",
  pageSize = 50,
}: DataTableProps<T>) {
  const router = useRouter();
  const [q, setQ] = useState("");
  const [filterState, setFilterState] = useState<Record<string, string>>(initialFilters ?? {});
  const [page, setPage] = useState(0);

  const hasToolbar = !!searchAccessor || (filters?.length ?? 0) > 0 || !!toolbarExtra;

  const filtered = useMemo(() => {
    const needle = q.trim().toLowerCase();
    return data.filter((row) => {
      if (needle && searchAccessor && !searchAccessor(row).toLowerCase().includes(needle)) return false;
      for (const f of filters ?? []) {
        const v = filterState[f.id] ?? ALL;
        if (v !== ALL && !f.test(row, v)) return false;
      }
      return true;
    });
  }, [data, q, filterState, filters, searchAccessor]);

  const pageCount = Math.max(1, Math.ceil(filtered.length / pageSize));
  // Derive a valid page instead of an effect: as the result set shrinks the
  // current page clamps on render (search/filter changes already reset to 0).
  const safePage = Math.min(page, pageCount - 1);

  const paged = useMemo(
    () => filtered.slice(safePage * pageSize, safePage * pageSize + pageSize),
    [filtered, safePage, pageSize],
  );

  const table = useReactTable({
    data: paged,
    columns,
    getCoreRowModel: getCoreRowModel(),
  });

  const totalCols = columns.length + (rowActions ? 1 : 0);
  const rangeStart = filtered.length === 0 ? 0 : safePage * pageSize + 1;
  const rangeEnd = Math.min(filtered.length, (safePage + 1) * pageSize);
  const activeFilters = (filters ?? []).filter((f) => (filterState[f.id] ?? ALL) !== ALL).length;
  const searching = q.trim().length > 0;

  function resetAll() {
    setQ("");
    setFilterState({});
    setPage(0);
  }

  return (
    <div className="space-y-3">
      {hasToolbar && (
        <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
          {searchAccessor && (
            <div className="relative flex-1">
              <Search className="pointer-events-none absolute left-3.5 top-1/2 size-4.5 -translate-y-1/2 text-muted-foreground" />
              <Input
                value={q}
                onChange={(e) => { setQ(e.target.value); setPage(0); }}
                placeholder={searchPlaceholder}
                className="h-11 pl-11 pr-9 text-[15px]"
              />
              {q && (
                <button
                  type="button"
                  onClick={() => setQ("")}
                  className="absolute right-3 top-1/2 -translate-y-1/2 rounded-md p-0.5 text-muted-foreground hover:bg-muted hover:text-foreground"
                  aria-label="Clear search"
                >
                  <X className="size-4" />
                </button>
              )}
            </div>
          )}
          {(filters ?? []).map((f) => {
            const value = filterState[f.id] ?? ALL;
            return (
              <Select
                key={f.id}
                value={value}
                onValueChange={(v) => { setFilterState((s) => ({ ...s, [f.id]: v })); setPage(0); }}
              >
                <SelectTrigger className="h-11 w-full sm:w-56">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value={ALL}>All {f.label.toLowerCase()}</SelectItem>
                  {f.options.map((o) => {
                    const count = f.hideCounts ? undefined : data.filter((r) => f.test(r, o.value)).length;
                    return (
                      <SelectItem key={o.value} value={o.value}>
                        {o.label}
                        {count !== undefined && (
                          <span className="ml-1.5 tabular-nums text-muted-foreground">{count}</span>
                        )}
                      </SelectItem>
                    );
                  })}
                </SelectContent>
              </Select>
            );
          })}
          {toolbarExtra}
        </div>
      )}

      <div className="overflow-hidden rounded-xl border border-border bg-card">
        <div className="overflow-x-auto">
          <Table>
            <TableHeader>
              {table.getHeaderGroups().map((hg) => (
                <TableRow key={hg.id} className="border-b border-border bg-muted/40 hover:bg-muted/40">
                  {hg.headers.map((h) => (
                    <TableHead key={h.id} className="h-11 text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                      {h.isPlaceholder ? null : flexRender(h.column.columnDef.header, h.getContext())}
                    </TableHead>
                  ))}
                  {rowActions && (
                    <TableHead className="h-11 w-px whitespace-nowrap text-right text-xs font-semibold uppercase tracking-wide text-muted-foreground">
                      {rowActionsHeader}
                    </TableHead>
                  )}
                </TableRow>
              ))}
            </TableHeader>
            <TableBody className="divide-y divide-border">
              {isLoading ? (
                Array.from({ length: 6 }).map((_, i) => (
                  <TableRow key={i} className="border-0">
                    {Array.from({ length: totalCols }).map((_, j) => (
                      <TableCell key={j} className="py-3.5">
                        <Skeleton className="h-5 w-full" />
                      </TableCell>
                    ))}
                  </TableRow>
                ))
              ) : paged.length === 0 ? (
                <TableRow className="border-0 hover:bg-transparent">
                  <TableCell colSpan={totalCols} className="h-32 text-center text-muted-foreground">
                    {searching || activeFilters > 0 ? (
                      <div className="flex flex-col items-center gap-2">
                        <span>No matches.</span>
                        <Button variant="outline" size="sm" onClick={resetAll}>Clear filters</Button>
                      </div>
                    ) : emptyText}
                  </TableCell>
                </TableRow>
              ) : (
                table.getRowModel().rows.map((row) => {
                  const href = rowHref?.(row.original);
                  return (
                    <TableRow
                      key={row.id}
                      className={cn("border-0 transition-colors", href && "cursor-pointer")}
                      onClick={href ? (e) => {
                        if ((e.target as HTMLElement).closest("button,a,[role='menuitem'],input,[data-no-row-nav]")) return;
                        router.push(href);
                      } : undefined}
                    >
                      {row.getVisibleCells().map((cell) => (
                        <TableCell key={cell.id} className="py-3.5 align-middle">
                          {flexRender(cell.column.columnDef.cell, cell.getContext())}
                        </TableCell>
                      ))}
                      {rowActions && (
                        <TableCell className="py-3.5 text-right" data-no-row-nav>
                          <div className="flex items-center justify-end gap-1">
                            {rowActions(row.original)}
                          </div>
                        </TableCell>
                      )}
                    </TableRow>
                  );
                })
              )}
            </TableBody>
          </Table>
        </div>

        {!isLoading && filtered.length > 0 && (
          <div className="flex items-center justify-between gap-3 border-t border-border px-4 py-2.5 text-sm text-muted-foreground">
            <span className="tabular-nums">
              {rangeStart}–{rangeEnd} of {filtered.length}
            </span>
            {pageCount > 1 && (
              <div className="flex items-center gap-1">
                <Button variant="outline" size="sm" className="h-8 px-2.5" disabled={safePage === 0}
                  onClick={() => setPage(Math.max(0, safePage - 1))}>
                  <ChevronLeft className="size-4" /> Prev
                </Button>
                <span className="px-2 tabular-nums">Page {safePage + 1} of {pageCount}</span>
                <Button variant="outline" size="sm" className="h-8 px-2.5" disabled={safePage >= pageCount - 1}
                  onClick={() => setPage(Math.min(pageCount - 1, safePage + 1))}>
                  Next <ChevronRight className="size-4" />
                </Button>
              </div>
            )}
          </div>
        )}
      </div>
    </div>
  );
}
