import { StatusBadge } from "@/components/common/StatusBadge";

/** Purchase-order status chip — "partially_received" reads as an in-progress
 *  (amber) "Part received" rather than the neutral fallback. */
export function PoStatusBadge({ status }: { status: string }) {
  return status === "partially_received"
    ? <StatusBadge status={status} tone="warning" label="Part received" />
    : <StatusBadge status={status} />;
}
