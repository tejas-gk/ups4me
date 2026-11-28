"use client";

import { History } from "lucide-react";
import { useState } from "react";

import { ActivityTimeline } from "@/components/common/ActivityTimeline";
import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogHeader, DialogTitle,
} from "@/components/ui/dialog";
import type { AuditResourceType } from "@/lib/domain";

/** An outline "Activity" button that opens the resource's audit timeline in a
 *  dialog. Replaces the old bottom "Activity" section card across detail pages. */
export function ActivityDialog({ resourceType, resourceId }: {
  resourceType: AuditResourceType;
  resourceId: string;
}) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <Button variant="outline" onClick={() => setOpen(true)}>
        <History className="size-4" /> Activity
      </Button>
      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="max-h-[85vh] overflow-y-auto sm:max-w-lg">
          <DialogHeader><DialogTitle>Activity</DialogTitle></DialogHeader>
          <ActivityTimeline resourceType={resourceType} resourceId={resourceId} />
        </DialogContent>
      </Dialog>
    </>
  );
}
