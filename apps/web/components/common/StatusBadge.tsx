import { humanize } from "@/lib/format";
import { cn } from "@/lib/utils";

export type Tone = "neutral" | "info" | "success" | "warning" | "danger";

const TONE: Record<Tone, string> = {
  neutral: "bg-muted text-muted-foreground border-border",
  info: "bg-blue-500/8 text-blue-600 border-blue-500/15 dark:text-blue-400",
  success: "bg-emerald-500/8 text-emerald-600 border-emerald-500/15 dark:text-emerald-400",
  warning: "bg-amber-500/8 text-amber-700 border-amber-500/15 dark:text-amber-400",
  danger: "bg-rose-500/8 text-rose-600 border-rose-500/15 dark:text-rose-400",
};

// Canonical status → tone across the whole domain. Any status not listed
// falls back to neutral. Keep aligned with mobile status tones.
const STATUS_TONE: Record<string, Tone> = {
  // generic
  active: "success", completed: "success", paid: "success", approved: "success",
  received: "success", delivered: "success", done: "success", won: "success",
  accepted: "success", fulfilled: "success", closed: "neutral", sold: "neutral",
  pending: "warning", partial: "warning", requested: "warning", draft: "neutral",
  unpaid: "warning", credit: "info",
  submitted: "info", in_progress: "warning", in_transit: "info", dispatched: "info",
  ordered: "info", assigned: "info", sent: "info", issued: "info", reserved: "info",
  open: "info", new: "info", contacted: "info", qualified: "info", negotiation: "warning",
  quotation_sent: "info", requirement_collected: "info",
  rejected: "danger", cancelled: "danger", lost: "danger", expired: "danger",
  faulty: "danger", overdue: "danger", returned: "neutral", not_required: "neutral",
  scheduled: "info", converted: "success", renewed: "success", allocated: "info",
  in_stock: "success", inspection_pending: "warning", waiting_approval: "warning",
  parts_pending: "warning",
  // priority
  low: "neutral", medium: "info", high: "warning", urgent: "danger",
};

export function StatusBadge({
  status, tone, label, className,
}: {
  status: string;
  tone?: Tone;
  label?: string;
  className?: string;
}) {
  const t = tone ?? STATUS_TONE[status] ?? "neutral";
  return (
    <span className={cn(
      "inline-flex items-center gap-1.5 rounded-full border px-2 py-0.5 text-[11.5px] font-medium whitespace-nowrap",
      TONE[t], className,
    )}>
      <span className="size-1.5 rounded-full bg-current" />
      {label ?? humanize(status)}
    </span>
  );
}
