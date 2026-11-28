"use client";

import { Download, Share2 } from "lucide-react";

import { DocumentShareDialog } from "@/components/common/DocumentShareDialog";
import { Button } from "@/components/ui/button";
import { copyLink, openPdf } from "@/lib/download";
import type { ShareResult } from "@/lib/domain";

/** Open-PDF + share buttons, used on every document entity.
 *  Download is the primary filled action; Share is a clear outline beside it.
 *  When `loadShare` is supplied (the 5 customer-facing documents) the Share
 *  button opens the DocumentShareDialog popup (link + copy + send-to-customer).
 *  Without it (dispatch note, purchase order) Share stays copy-link-only. */
export function PdfActions({
  label = "Download PDF",
  loadPdf,
  loadLink,
  loadShare,
  size = "default",
}: {
  label?: string;
  loadPdf: () => Promise<Blob>;
  loadLink?: () => Promise<{ url: string }>;
  loadShare?: (channels: string[]) => Promise<ShareResult>;
  size?: "sm" | "default";
}) {
  return (
    <div className="flex items-center gap-2">
      <Button variant="default" size={size} onClick={() => openPdf(loadPdf, label)}>
        <Download className="size-4" /> {label}
      </Button>
      {loadShare && loadLink ? (
        <DocumentShareDialog loadLink={loadLink} onShare={loadShare} size={size} />
      ) : loadLink ? (
        <Button variant="outline" size={size} onClick={() => copyLink(loadLink)}>
          <Share2 className="size-4" /> Share
        </Button>
      ) : null}
    </div>
  );
}
