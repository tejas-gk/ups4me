"use client";

import { Copy, Link as LinkIcon, Loader2, Mail, MessageCircle, Share2 } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import {
  Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import type { ShareResult } from "@/lib/domain";

/** Document "Share" popup for customer-facing documents: shows the shareable link
 *  (minted on open via `loadLink`) with a copy button, plus WhatsApp / Email
 *  buttons that call the server (`onShare`) to send the document to the customer.
 *  Each channel result is surfaced as a success/failure toast. */
export function DocumentShareDialog({
  loadLink,
  onShare,
  size = "default",
}: {
  loadLink: () => Promise<{ url: string }>;
  onShare: (channels: string[]) => Promise<ShareResult>;
  size?: "sm" | "default";
}) {
  const [open, setOpen] = useState(false);
  const [url, setUrl] = useState<string | null>(null);
  const [linkLoading, setLinkLoading] = useState(false);
  const [sending, setSending] = useState<string | null>(null);

  // Mint the shareable link lazily the first time the dialog opens.
  const onOpenChange = (v: boolean) => {
    setOpen(v);
    if (v && url === null && !linkLoading) {
      setLinkLoading(true);
      loadLink()
        .then((r) => setUrl(r.url))
        .catch(() => toast.error("Could not create the link."))
        .finally(() => setLinkLoading(false));
    }
  };

  const copy = async () => {
    if (!url) return;
    try {
      await navigator.clipboard.writeText(url);
      toast.success("Link copied to clipboard");
    } catch {
      toast.error("Could not copy the link.");
    }
  };

  const share = async (channel: "whatsapp" | "email") => {
    setSending(channel);
    try {
      const { results } = await onShare([channel]);
      for (const r of results) {
        const name = r.channel === "whatsapp" ? "WhatsApp" : "email";
        if (r.ok) toast.success(`Sent to customer on ${name}`);
        else toast.error(r.detail || `Could not send on ${name}`);
      }
    } catch (e) {
      toast.error((e as Error).message || "Could not send the document.");
    } finally {
      setSending(null);
    }
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogTrigger asChild>
        <Button variant="outline" size={size}>
          <Share2 className="size-4" /> Share
        </Button>
      </DialogTrigger>
      <DialogContent className="sm:max-w-md">
        <DialogHeader><DialogTitle>Share document</DialogTitle></DialogHeader>
        <div className="space-y-5">
          <div className="space-y-2">
            <p className="text-sm text-muted-foreground">Shareable link</p>
            <div className="flex items-center gap-2">
              <div className="relative flex-1">
                <LinkIcon className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
                <Input readOnly value={linkLoading ? "Generating link…" : url ?? ""} className="pl-9" />
              </div>
              <Button variant="outline" size="icon" onClick={copy} disabled={!url} aria-label="Copy link">
                <Copy className="size-4" />
              </Button>
            </div>
          </div>
          <div className="space-y-2">
            <p className="text-sm text-muted-foreground">Send this document to the customer</p>
            <div className="flex flex-col gap-2 sm:flex-row">
              <Button variant="outline" className="flex-1" onClick={() => share("whatsapp")} disabled={sending !== null}>
                {sending === "whatsapp"
                  ? <Loader2 className="size-4 animate-spin" />
                  : <MessageCircle className="size-4" />}
                Share to WhatsApp
              </Button>
              <Button variant="outline" className="flex-1" onClick={() => share("email")} disabled={sending !== null}>
                {sending === "email"
                  ? <Loader2 className="size-4 animate-spin" />
                  : <Mail className="size-4" />}
                Share via Email
              </Button>
            </div>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
