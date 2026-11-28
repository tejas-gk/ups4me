"use client";

import { useRouter } from "next/navigation";
import { useEffect, useRef } from "react";
import { toast } from "sonner";

import { useMarkRead, useNotifications } from "@/hooks/useNotifications";
import type { AppNotification } from "@/lib/types";

// Max individual toasts per refresh; the rest collapse into one "+N more".
const MAX_TOASTS_PER_TICK = 5;

// Maps a notification's canonical target entity to a web route. Returns null
// when the target is unknown, or when an id-based route has no target_id.
export function notificationLink(n: AppNotification): string | null {
  const id = n.target_id;
  switch (n.target_type) {
    case "lead":
      return id ? `/leads/${id}` : null;
    case "quotation":
      return id ? `/quotations/${id}` : null;
    case "order":
      return id ? `/orders/${id}` : null;
    case "invoice":
      return id ? `/invoices/${id}` : null;
    case "purchase_order":
      return id ? `/procurement/${id}` : null;
    case "installation":
      return id ? `/installations/${id}` : null;
    case "amc":
      return id ? `/amc/${id}` : null;
    case "service":
      return id ? `/service/${id}` : null;
    case "warranty":
      return id ? `/warranty/${id}` : null;
    case "warranty_approval":
      return "/warranty/approvals";
    case "dispatch":
      return id ? `/dispatch/${id}` : null;
    case "inventory":
      return "/inventory";
    case "customer":
      return id ? `/customers/${id}` : null;
    default:
      return null;
  }
}

/**
 * Pops a toast for every newly-arrived unread notification. Mount once in the
 * authenticated shell. The first load only seeds the "seen" set so existing
 * notifications don't pop; each later refresh toasts every unseen unread item
 * (toast id = notification id, so two arrivals never replace each other).
 */
export function useNewNotificationToasts() {
  const router = useRouter();
  const { mutate: markRead } = useMarkRead();
  const { data } = useNotifications(1);
  const seen = useRef<Set<string> | null>(null);

  useEffect(() => {
    const items = data?.items;
    if (!items) return;
    if (seen.current === null) {
      seen.current = new Set(items.map((n) => n.id));
      return;
    }
    const fresh = items.filter((n) => !n.is_read && !seen.current!.has(n.id));
    for (const n of items) seen.current.add(n.id);
    if (fresh.length === 0) return;

    // Oldest first so the stack reads in arrival order.
    const ordered = [...fresh].reverse();
    for (const n of ordered.slice(0, MAX_TOASTS_PER_TICK)) {
      const href = notificationLink(n);
      toast(n.title, {
        id: n.id,
        description: n.body || undefined,
        duration: 10_000,
        action: {
          label: "View",
          onClick: () => {
            markRead(n.id);
            if (href) router.push(href);
          },
        },
      });
    }
    const extra = ordered.length - MAX_TOASTS_PER_TICK;
    if (extra > 0) {
      toast(`+${extra} more notification${extra === 1 ? "" : "s"}`, {
        id: `notif-more-${ordered[ordered.length - 1].id}`,
        description: "Open the bell to see them all.",
        duration: 10_000,
      });
    }
  }, [data, router, markRead]);
}
