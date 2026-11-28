const INR = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  maximumFractionDigits: 0,
});
const INR2 = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

/** ₹1,23,456 */
/** Coerce an API money value to a number for ARITHMETIC.
 *  The API serialises `Decimal` columns as JSON strings (Pydantic), so doing
 *  `a + b` on them silently concatenates ("300.00" + 54 === "300.0054").
 *  Always wrap such fields in `num()` before any maths. */
export function num(v: number | string | null | undefined): number {
  const n = typeof v === "string" ? Number(v) : v ?? 0;
  return isFinite(n as number) ? (n as number) : 0;
}

export function money(v: number | string | null | undefined, decimals = false): string {
  const n = typeof v === "string" ? Number(v) : v ?? 0;
  if (!isFinite(n as number)) return "—";
  return (decimals ? INR2 : INR).format(n as number);
}

/** Compact ₹ for chart axes/labels — ₹6.8L, ₹1.2Cr. */
export function moneyCompact(v: number): string {
  if (v >= 1e7) return `₹${(v / 1e7).toFixed(1).replace(/\.0$/, "")}Cr`;
  if (v >= 1e5) return `₹${(v / 1e5).toFixed(1).replace(/\.0$/, "")}L`;
  if (v >= 1e3) return `₹${(v / 1e3).toFixed(1).replace(/\.0$/, "")}k`;
  return `₹${Math.round(v)}`;
}

const DATE = new Intl.DateTimeFormat("en-IN", { day: "numeric", month: "short", year: "numeric" });
const DATETIME = new Intl.DateTimeFormat("en-IN", {
  day: "numeric", month: "short", year: "numeric", hour: "numeric", minute: "2-digit",
});

export function fmtDate(iso: string | null | undefined): string {
  if (!iso) return "—";
  const d = new Date(iso);
  return isNaN(d.getTime()) ? "—" : DATE.format(d);
}
export function fmtDateTime(iso: string | null | undefined): string {
  if (!iso) return "—";
  const d = new Date(iso);
  return isNaN(d.getTime()) ? "—" : DATETIME.format(d);
}

/** Humanize a snake_case status/enum for display: "quotation_sent" → "Quotation sent". */
export function humanize(s: string | null | undefined): string {
  if (!s) return "—";
  const t = s.replace(/_/g, " ");
  return t.charAt(0).toUpperCase() + t.slice(1);
}

/** Today as `yyyy-mm-dd` — the `min` for any date input that must not look back. */
export function todayISO(): string {
  const d = new Date();
  return new Date(d.getTime() - d.getTimezoneOffset() * 60_000).toISOString().slice(0, 10);
}
