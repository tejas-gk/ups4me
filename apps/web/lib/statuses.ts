import type { TableFilter } from "@/components/common/DataTable";
import { humanize } from "@/lib/format";

/** Build dropdown options from raw status values (label = humanized). */
export const toOptions = (values: readonly string[]) =>
  values.map((v) => ({ value: v, label: humanize(v) }));

/** A plain status-equality dropdown filter over `accessor`. */
export function statusFilter<T>(
  accessor: (row: T) => string | null | undefined,
  values: readonly string[],
  o?: { id?: string; label?: string },
): TableFilter<T> {
  return {
    id: o?.id ?? "status",
    label: o?.label ?? "Status",
    options: toOptions(values),
    test: (row, v) => accessor(row) === v,
  };
}

// Canonical status sets per entity — the full backend enums, so every filter
// dropdown lists every possible value (not the collapsed chip buckets).
export const LEAD_STATUSES = ["new", "contacted", "requirement_collected", "qualified", "quotation_sent", "negotiation", "won", "lost"] as const;
export const TASK_STATUSES = ["open", "in_progress", "done", "cancelled"] as const;
export const TASK_DEPARTMENTS = ["sales", "customer_support", "installation", "warehouse", "finance", "head_office"] as const;
export const INVOICE_STATUSES = ["issued", "paid", "cancelled"] as const;
export const INVOICE_KINDS = ["sale", "warranty", "amc", "service"] as const;
export const DISPATCH_STATUSES = ["requested", "approved", "dispatched", "received", "cancelled"] as const;
export const INSTALL_JOB_STATUSES = ["assigned", "site_verified", "in_progress", "report_submitted", "completed", "on_hold", "cancelled"] as const;
export const AMC_STATUSES = ["active", "expired", "renewed", "cancelled"] as const;
export const PO_STATUSES = ["requested", "approved", "ordered", "partially_received", "received", "rejected", "cancelled"] as const;
export const QUOTATION_STATUSES = ["draft", "submitted", "approved", "rejected", "sent", "converted", "expired"] as const;
export const ORDER_PAYMENT_STATUSES = ["unpaid", "credit", "paid"] as const;
export const ORDER_DISPATCH_STATUSES = ["pending", "dispatched", "in_transit", "delivered"] as const;
export const ORDER_INSTALL_STATUSES = ["not_required", "pending", "scheduled", "completed"] as const;
export const INVENTORY_STATUSES = ["in_stock", "reserved", "in_transit", "allocated", "sold", "returned", "faulty"] as const;
export const SERVICE_STATUSES = ["open", "assigned", "inspection_pending", "waiting_approval", "parts_pending", "in_progress", "completed", "closed", "cancelled"] as const;
export const SERVICE_PRIORITIES = ["low", "medium", "high", "urgent"] as const;
export const WARRANTY_STATUSES = ["active", "expired"] as const;
export const COVERAGE_TYPES = ["onsite", "offsite"] as const;

/** Active / Inactive dropdown for the many `is_active` entities. */
export function activeFilter<T>(accessor: (row: T) => boolean): TableFilter<T> {
  return {
    id: "active",
    label: "Status",
    options: [
      { value: "active", label: "Active" },
      { value: "inactive", label: "Inactive" },
    ],
    test: (row, v) => (v === "active" ? accessor(row) : !accessor(row)),
  };
}
