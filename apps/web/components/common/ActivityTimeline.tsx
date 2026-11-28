"use client";

import { useQuery } from "@tanstack/react-query";

import { StatusBadge } from "@/components/common/StatusBadge";
import { Skeleton } from "@/components/ui/skeleton";
import { api } from "@/lib/api/endpoints";
import type { AuditResourceType } from "@/lib/domain";
import { humanize } from "@/lib/format";
import { qk } from "@/lib/query/keys";
import { relativeTime } from "@/lib/ui";

/** A reusable newest-first activity feed for a single resource. Reads the backend
 *  audit trail (`GET /audit`) and renders each entry with its actor, status
 *  transition and summary. Wrap it in a `<Section title="Activity">` per page. */
export function ActivityTimeline({ resourceType, resourceId }: {
  resourceType: AuditResourceType;
  resourceId: string;
}) {
  const { data, isLoading } = useQuery({
    queryKey: qk.audit(resourceType, resourceId),
    queryFn: () => api.audit.list({ resource_type: resourceType, resource_id: resourceId }),
  });

  if (isLoading) return <Skeleton className="h-24 w-full rounded-xl" />;
  const entries = data ?? [];
  if (entries.length === 0) return <p className="text-sm text-muted-foreground">No activity recorded yet.</p>;

  return (
    <div>
      {entries.map((e) => {
        const actor = [
          e.actor_name,
          e.actor_role ? humanize(e.actor_role) : null,
          e.actor_email ?? e.actor_phone,
        ].filter(Boolean).join(" · ");
        return (
          <div key={e.id} className="border-b border-border py-3 last:border-0">
            <div className="flex items-start justify-between gap-3">
              <div className="min-w-0 flex-1 space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="text-sm font-medium">{humanize(e.action)}</span>
                  {(e.status_from || e.status_to) && (
                    <span className="flex items-center gap-1.5">
                      {e.status_from && <StatusBadge status={e.status_from} />}
                      {e.status_from && e.status_to && <span className="text-xs text-muted-foreground">→</span>}
                      {e.status_to && <StatusBadge status={e.status_to} />}
                    </span>
                  )}
                </div>
                {e.summary && <p className="text-sm text-muted-foreground">{e.summary}</p>}
                {actor && <p className="text-xs text-muted-foreground">{actor}</p>}
              </div>
              <span className="shrink-0 whitespace-nowrap text-xs text-muted-foreground">{relativeTime(e.created_at)}</span>
            </div>
          </div>
        );
      })}
    </div>
  );
}
