"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Tag } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { useMe } from "@/hooks/useMe";
import { api } from "@/lib/api/endpoints";
import type { DispatchItem } from "@/lib/domain";
import { qk } from "@/lib/query/keys";
import { can } from "@/lib/rbac";

export function ProductsSummary({ dispatchId }: { dispatchId: string }) {
  const { data: me } = useMe();
  const { data, isLoading } = useQuery({ queryKey: qk.dispatchItems(dispatchId), queryFn: () => api.dispatch.items(dispatchId) });
  const [tagItem, setTagItem] = useState<DispatchItem | null>(null);
  const canTag = can(me?.role, "inventory:manage");

  if (isLoading) return <Skeleton className="h-24 w-full rounded-xl" />;
  const items = data ?? [];
  if (items.length === 0) return <p className="text-sm text-muted-foreground">No units on this dispatch.</p>;

  const groups = new Map<string, DispatchItem[]>();
  for (const it of items) {
    const arr = groups.get(it.product_name) ?? [];
    arr.push(it);
    groups.set(it.product_name, arr);
  }

  return (
    <div className="space-y-4">
      {Array.from(groups.entries()).map(([name, units]) => (
        <div key={name}>
          <p className="mb-2 text-sm font-medium">{name} <span className="text-muted-foreground">×{units.length}</span></p>
          <div className="flex flex-wrap gap-1.5">
            {units.map((u) => u.ups4me_serial ? (
              <span key={u.id} className="inline-flex items-center gap-1.5 rounded-lg border border-border bg-muted/40 px-2 py-1 text-xs">
                <span className="font-medium tabular-nums"><span className="font-normal text-muted-foreground">UPS4ME </span>{u.ups4me_serial}</span>
                {u.vendor_serial && <span className="text-muted-foreground">· Vendor {u.vendor_serial}</span>}
              </span>
            ) : (
              <span key={u.id} className="inline-flex items-center gap-1.5 rounded-lg border border-dashed border-border px-2 py-1 text-xs">
                <span className="italic text-muted-foreground">Untagged</span>
                {canTag && (
                  <button type="button" onClick={() => setTagItem(u)} className="inline-flex items-center gap-1 font-medium text-primary hover:underline">
                    <Tag className="size-3" /> Tag
                  </button>
                )}
              </span>
            ))}
          </div>
        </div>
      ))}
      <TagUnitDialog dispatchId={dispatchId} item={tagItem} onOpenChange={(v) => { if (!v) setTagItem(null); }} />
    </div>
  );
}

function TagUnitDialog({ dispatchId, item, onOpenChange }: { dispatchId: string; item: DispatchItem | null; onOpenChange: (v: boolean) => void }) {
  const qc = useQueryClient();
  const [ups4me, setUps4me] = useState("");
  const [vendor, setVendor] = useState("");
  const mut = useMutation({
    mutationFn: () => api.inventory.tag(item!.id, { ups4me_serial: ups4me.trim(), vendor_serial: vendor.trim() || undefined }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: qk.dispatchItems(dispatchId) });
      toast.success("Unit tagged");
      onOpenChange(false);
      setUps4me(""); setVendor("");
    },
    onError: (e) => toast.error((e as Error).message),
  });

  return (
    <Dialog open={!!item} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-sm">
        <DialogHeader><DialogTitle>Tag unit</DialogTitle></DialogHeader>
        <div className="space-y-4">
          <div className="space-y-2"><Label>UPS4ME serial</Label><Input value={ups4me} onChange={(e) => setUps4me(e.target.value)} /></div>
          <div className="space-y-2"><Label>Vendor serial (optional)</Label><Input value={vendor} onChange={(e) => setVendor(e.target.value)} /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button onClick={() => ups4me.trim() ? mut.mutate() : toast.error("Enter the UPS4ME serial")} disabled={mut.isPending}>Save</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
