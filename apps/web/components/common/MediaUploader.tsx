"use client";

import { ImagePlus, Loader2, X } from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";

const MAX_BYTES = 6 * 1024 * 1024;
const ALLOWED = ["image/png", "image/jpeg", "image/webp"];

/** A picked-but-not-yet-uploaded image (buffered mode). The parent POSTs these
 *  as part of its own submit mutation and drops them on cancel. */
export interface BufferedMedia {
  id: string;
  dataBase64: string;
  contentType: string;
}

/**
 * Reads an image file to base64 (png/jpeg/webp, ≤6 MB).
 *
 * Two modes:
 *  - default (immediate): hands each file to `onUpload` right away — the parent
 *    persists it to the server per-pick. Behaviour unchanged for existing callers.
 *  - buffered (`buffered`): holds picked files in a controlled `items` buffer and
 *    reports changes via `onBufferChange` instead of calling `onUpload`; nothing
 *    is persisted until the parent submits. This avoids hitting per-kind server
 *    caps when a dialog is opened/closed repeatedly, since a cancel simply drops
 *    the buffer. Renders removable previews of the buffered images.
 *
 * On failure the real server error message is surfaced (falls back to a generic
 * string only when none is available).
 */
export function MediaUploader({
  onUpload, label = "Add photo", count, min, max, disabled,
  buffered = false, items, onBufferChange,
}: {
  onUpload?: (dataBase64: string, contentType: string) => Promise<void>;
  label?: string;
  count?: number;
  min?: number;
  max?: number;
  disabled?: boolean;
  /** Buffer picks in the parent instead of uploading immediately. */
  buffered?: boolean;
  /** Controlled buffer (buffered mode). */
  items?: BufferedMedia[];
  /** Called with the next buffer whenever the parent should update it. */
  onBufferChange?: (items: BufferedMedia[]) => void;
}) {
  const ref = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);

  const buf = items ?? [];
  // In buffered mode the buffer length is the authoritative count.
  const effectiveCount = buffered ? buf.length : (count ?? 0);
  const atCap = max !== undefined && effectiveCount >= max;

  async function handle(files: FileList | null) {
    if (!files?.length) return;
    // Enforce the per-field cap: only accept up to the remaining allowance.
    let remaining = max !== undefined ? Math.max(0, max - effectiveCount) : Infinity;
    if (max !== undefined && files.length > remaining) {
      toast.error(remaining === 0 ? `Limit of ${max} reached.` : `Only ${remaining} more allowed (limit ${max}).`);
    }
    setBusy(true);
    try {
      const picked: BufferedMedia[] = [];
      for (const file of Array.from(files)) {
        if (remaining <= 0) break;
        if (!ALLOWED.includes(file.type)) { toast.error(`${file.name}: only PNG, JPEG or WEBP.`); continue; }
        if (file.size > MAX_BYTES) { toast.error(`${file.name}: over 6 MB.`); continue; }
        const b64 = await new Promise<string>((res, rej) => {
          const r = new FileReader();
          r.onload = () => res(String(r.result).split(",")[1] ?? "");
          r.onerror = rej;
          r.readAsDataURL(file);
        });
        if (buffered) {
          picked.push({ id: crypto.randomUUID(), dataBase64: b64, contentType: file.type });
        } else {
          await onUpload?.(b64, file.type);
        }
        remaining -= 1;
      }
      if (buffered && picked.length) onBufferChange?.([...buf, ...picked]);
    } catch (e) {
      toast.error((e as Error)?.message || "Upload failed.");
    } finally {
      setBusy(false);
      if (ref.current) ref.current.value = "";
    }
  }

  const removeBuffered = (id: string) => onBufferChange?.(buf.filter((it) => it.id !== id));

  const short = min !== undefined && effectiveCount < min;
  const showCount = buffered ? true : count !== undefined;
  return (
    <div className="space-y-3">
      <div className="flex items-center gap-3">
        <input ref={ref} type="file" accept={ALLOWED.join(",")} multiple hidden
          onChange={(e) => handle(e.target.files)} />
        <Button type="button" variant="outline" size="sm" disabled={busy || disabled || atCap}
          onClick={() => ref.current?.click()}>
          {busy ? <Loader2 className="size-4 animate-spin" /> : <ImagePlus className="size-4" />} {label}
        </Button>
        {showCount && (
          <span className={cn("text-sm", short ? "text-amber-600 dark:text-amber-400" : "text-muted-foreground")}>
            {effectiveCount}{max !== undefined ? ` / ${max}` : min !== undefined ? ` / ${min}` : ""} {buffered ? "selected" : "uploaded"}
          </span>
        )}
      </div>
      {buffered && buf.length > 0 && (
        <div className="flex flex-wrap gap-2">
          {buf.map((it) => (
            <div key={it.id} className="relative size-16 overflow-hidden rounded-lg border border-border">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={`data:${it.contentType};base64,${it.dataBase64}`} alt="Selected"
                className="size-full object-cover" />
              <button type="button" onClick={() => removeBuffered(it.id)}
                className="absolute right-0.5 top-0.5 grid size-5 place-items-center rounded-full bg-background/80 text-muted-foreground hover:text-foreground">
                <X className="size-3" />
              </button>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
