"use client";

import { useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";

import { Dialog, DialogContent, DialogTitle } from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import { humanize } from "@/lib/format";
import type { MediaItem } from "@/lib/domain";

/** One thumbnail: fetches the authenticated bytes via the blob fn, renders an
 *  <img> from an object URL, and revokes it on unmount. */
function Thumb({
  item, blob, onOpen,
}: {
  item: MediaItem;
  blob: (mediaId: string) => Promise<Blob>;
  onOpen: (url: string, item: MediaItem) => void;
}) {
  const [url, setUrl] = useState<string | null>(null);
  useEffect(() => {
    let obj: string | null = null;
    let alive = true;
    blob(item.id)
      .then((b) => { if (!alive) return; obj = URL.createObjectURL(b); setUrl(obj); })
      .catch(() => {});
    return () => { alive = false; if (obj) URL.revokeObjectURL(obj); };
    // blob is a per-render closure over a stable id; refetch only when the item changes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [item.id]);

  if (!url) return <Skeleton className="size-24 rounded-lg" />;
  return (
    <button
      type="button"
      onClick={() => onOpen(url, item)}
      className="group relative size-24 overflow-hidden rounded-lg border border-border bg-muted"
      title={item.caption ?? humanize(item.kind)}
    >
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={url} alt={item.caption ?? item.kind} className="size-full object-cover transition group-hover:scale-105" />
    </button>
  );
}

/**
 * Renders captured proofs (photos + signatures) for an entity, grouped by kind,
 * with a click-to-zoom lightbox. Pass a `list` fn returning the media metadata
 * and a `blob` fn returning the bytes for a given media id (both from the domain
 * endpoints, e.g. `api.orders.media` / `api.orders.mediaBlob`).
 */
export function ProofsViewer({
  queryKey, list, blob, emptyText = "No proofs captured yet.",
}: {
  queryKey: unknown[];
  list: () => Promise<MediaItem[]>;
  blob: (mediaId: string) => Promise<Blob>;
  emptyText?: string;
}) {
  const { data, isLoading } = useQuery({ queryKey, queryFn: list });
  const [zoom, setZoom] = useState<{ url: string; item: MediaItem } | null>(null);

  if (isLoading) {
    return (
      <div className="flex flex-wrap gap-3">
        {Array.from({ length: 3 }).map((_, i) => <Skeleton key={i} className="size-24 rounded-lg" />)}
      </div>
    );
  }

  const items = data ?? [];
  if (items.length === 0) {
    return <p className="text-sm text-muted-foreground">{emptyText}</p>;
  }

  // Group by kind, preserving first-seen order.
  const groups: { kind: string; items: MediaItem[] }[] = [];
  for (const it of items) {
    let g = groups.find((x) => x.kind === it.kind);
    if (!g) { g = { kind: it.kind, items: [] }; groups.push(g); }
    g.items.push(it);
  }

  return (
    <div className="space-y-4">
      {groups.map((g) => (
        <div key={g.kind}>
          <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-muted-foreground">
            {humanize(g.kind)} <span className="tabular-nums text-muted-foreground/70">· {g.items.length}</span>
          </p>
          <div className="flex flex-wrap gap-3">
            {g.items.map((it) => (
              <Thumb key={it.id} item={it} blob={blob} onOpen={(url, item) => setZoom({ url, item })} />
            ))}
          </div>
        </div>
      ))}

      <Dialog open={!!zoom} onOpenChange={(o) => { if (!o) setZoom(null); }}>
        <DialogContent className="max-w-3xl p-3">
          <DialogTitle className="sr-only">{zoom ? humanize(zoom.item.kind) : "Proof"}</DialogTitle>
          {zoom && (
            <div className="space-y-2">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={zoom.url} alt={zoom.item.caption ?? zoom.item.kind} className="max-h-[75vh] w-full rounded-lg object-contain" />
              <p className="text-center text-sm text-muted-foreground">
                {humanize(zoom.item.kind)}{zoom.item.caption ? ` — ${zoom.item.caption}` : ""}
              </p>
            </div>
          )}
        </DialogContent>
      </Dialog>
    </div>
  );
}
