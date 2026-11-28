"use client";

import { AlertTriangle, Plus, Trash2 } from "lucide-react";

import { SearchSelect } from "@/components/common/SearchSelect";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { Product } from "@/lib/types";
import { money } from "@/lib/format";
import { cn } from "@/lib/utils";

export interface LineRow {
  product_id: string;
  description: string;
  quantity: number;
  price: number;          // unit_price (quote) or unit_cost (po)
  discount_percent: number;
  gst_percent: number;
}

export function emptyRow(): LineRow {
  return { product_id: "", description: "", quantity: 1, price: 0, discount_percent: 0, gst_percent: 18 };
}

export function lineNet(r: LineRow): number {
  return r.quantity * r.price * (1 - r.discount_percent / 100);
}

/** Editable product line items for quotations (discount + qty; the price is
 * READ-ONLY and comes from the product ledger — the server re-reads it anyway)
 * and purchase orders (vendor unit cost + GST %, both editable). Emits rows; the
 * caller maps to the API. */
export function LineItemsEditor({
  products, rows, onChange, mode = "quote", stock,
}: {
  products: Product[];
  rows: LineRow[];
  onChange: (rows: LineRow[]) => void;
  mode?: "quote" | "po";
  stock?: Record<string, number>;
}) {
  const isQuote = mode === "quote";
  // Total quantity of each product already added across the current line items —
  // recomputed every render so the "in quote" figures stay live as rows change.
  const inQuote = rows.reduce<Record<string, number>>((acc, r) => {
    if (r.product_id) acc[r.product_id] = (acc[r.product_id] ?? 0) + r.quantity;
    return acc;
  }, {});
  const options = products.map((p) => ({
    value: p.id, label: p.name,
    sub: `${p.code} · ${money(p.mrp)}${stock ? ` · ${stock[p.id] ?? 0} in stock · ${inQuote[p.id] ?? 0} in quote` : ""}`,
  }));

  function update(i: number, patch: Partial<LineRow>) {
    onChange(rows.map((r, idx) => (idx === i ? { ...r, ...patch } : r)));
  }
  function pickProduct(i: number, id: string) {
    const p = products.find((x) => x.id === id);
    update(i, {
      product_id: id,
      description: p?.name ?? "",
      price: isQuote ? (p?.mrp ?? 0) : (rows[i].price || 0),
      gst_percent: p?.gst_percent ?? 18,
    });
  }

  const subtotal = rows.reduce((s, r) => s + lineNet(r), 0);
  // Quotes: GST from the product. POs: per-line editable input GST % (excl. cost).
  const gst = rows.reduce((s, r) => s + lineNet(r) * (r.gst_percent / 100), 0);

  return (
    <div className="space-y-3">
      <div className="overflow-x-auto rounded-xl border border-border">
        <table className="w-full min-w-[640px] text-sm">
          <thead className="bg-muted/40 text-xs font-semibold uppercase tracking-wide text-muted-foreground">
            <tr>
              <th className="px-3 py-2 text-left">Product</th>
              <th className="w-20 px-2 py-2 text-right">Qty</th>
              <th className="w-28 px-2 py-2 text-right">{isQuote ? "Price (excl. GST)" : "Unit cost"}</th>
              {isQuote && <th className="w-24 px-2 py-2 text-right">Disc %</th>}
              {!isQuote && <th className="w-24 px-2 py-2 text-right">GST %</th>}
              <th className="w-28 px-2 py-2 text-right">Amount</th>
              <th className="w-10" />
            </tr>
          </thead>
          <tbody>
            {rows.map((r, i) => {
              const avail = stock && r.product_id ? stock[r.product_id] : undefined;
              // Flag when this product's TOTAL across all lines goes under stock.
              const totalInQuote = r.product_id ? (inQuote[r.product_id] ?? 0) : 0;
              const over = avail !== undefined && totalInQuote > avail;
              return (
              <tr key={i} className="border-t border-border">
                <td className="px-3 py-2">
                  <SearchSelect options={options} value={r.product_id || null}
                    onChange={(id) => pickProduct(i, id)} placeholder="Choose product"
                    searchPlaceholder="Search products…" className="h-9" />
                  {over && (
                    <p className="mt-1.5 flex items-center gap-1 text-xs font-medium text-amber-600 dark:text-amber-400">
                      <AlertTriangle className="size-3.5 shrink-0" /> {totalInQuote} in quote exceeds {avail} in stock
                    </p>
                  )}
                </td>
                <td className="px-2 py-2">
                  <Input type="number" min={1} value={r.quantity} className="h-9 text-right"
                    onChange={(e) => update(i, { quantity: Math.max(1, Number(e.target.value) || 1) })} />
                </td>
                <td className="px-2 py-2 text-right">
                  {isQuote ? (
                    // Ledger price — not editable, so a quotation can never be
                    // used to alter prices (only qty + discount are negotiable).
                    <span className="block tabular-nums text-muted-foreground" title="Set in the product ledger">
                      {r.product_id ? money(r.price) : "—"}
                    </span>
                  ) : (
                    <Input type="number" min={0} value={r.price} className="h-9 text-right"
                      onChange={(e) => update(i, { price: Math.max(0, Number(e.target.value) || 0) })} />
                  )}
                </td>
                {isQuote && (
                  <td className="px-2 py-2">
                    <Input type="number" min={0} max={100} value={r.discount_percent} className="h-9 text-right"
                      onChange={(e) => update(i, { discount_percent: Math.min(100, Math.max(0, Number(e.target.value) || 0)) })} />
                  </td>
                )}
                {!isQuote && (
                  <td className="px-2 py-2">
                    <Input type="number" min={0} max={100} step="0.01" value={r.gst_percent} className="h-9 text-right"
                      aria-label="GST %"
                      onChange={(e) => update(i, { gst_percent: Math.min(100, Math.max(0, Number(e.target.value) || 0)) })} />
                  </td>
                )}
                <td className="px-2 py-2 text-right font-medium tabular-nums">{money(lineNet(r), true)}</td>
                <td className="px-1 py-2 text-center">
                  <Button variant="ghost" size="icon-sm" onClick={() => onChange(rows.filter((_, idx) => idx !== i))}
                    disabled={rows.length === 1}>
                    <Trash2 className="size-4 text-muted-foreground" />
                  </Button>
                </td>
              </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      <div className="flex items-center justify-between">
        <Button variant="outline" size="sm" onClick={() => onChange([...rows, emptyRow()])}>
          <Plus className="size-4" /> Add line
        </Button>
        <div className={cn("space-y-0.5 text-right text-sm")}>
          <div className="flex justify-end gap-8 text-muted-foreground">
            <span>Subtotal</span><span className="w-28 tabular-nums">{money(subtotal, true)}</span>
          </div>
          <div className="flex justify-end gap-8 text-muted-foreground">
            <span>GST</span><span className="w-28 tabular-nums">{money(gst, true)}</span>
          </div>
          <div className="flex justify-end gap-8 text-base font-bold">
            <span>{isQuote ? "Total" : "Grand total"}</span><span className="w-28 tabular-nums">{money(subtotal + gst, true)}</span>
          </div>
        </div>
      </div>
    </div>
  );
}
