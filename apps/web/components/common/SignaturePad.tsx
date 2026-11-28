"use client";

import { Check, Eraser, PenLine, RotateCcw } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";

/**
 * A single-signature capture pad. Draw, then **Capture** to lock it — the pad
 * shows a preview and only a **Redo** button (no second signature can be added).
 * It is controlled: `value` is the captured PNG as base64 (no data: prefix), or
 * null while empty; `onChange` fires on capture (base64) and on redo (null). The
 * parent uploads the value on submit, so redo simply replaces it — nothing is
 * ever uploaded twice.
 */
export function SignaturePad({
  value, onChange, disabled,
}: {
  value: string | null;
  onChange: (base64: string | null) => void;
  disabled?: boolean;
}) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const drawing = useRef(false);
  const last = useRef<{ x: number; y: number } | null>(null);
  const [dirty, setDirty] = useState(false);

  const captured = value != null;

  // Size the canvas backing store to its CSS box × DPR for crisp strokes.
  useEffect(() => {
    if (captured) return; // no canvas while showing the preview
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ratio = window.devicePixelRatio || 1;
    const resize = () => {
      const { width } = canvas.getBoundingClientRect();
      const h = 168;
      canvas.width = width * ratio;
      canvas.height = h * ratio;
      const ctx = canvas.getContext("2d");
      if (!ctx) return;
      ctx.scale(ratio, ratio);
      ctx.fillStyle = "#ffffff";
      ctx.fillRect(0, 0, width, h);
      ctx.lineWidth = 2.2;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";
      ctx.strokeStyle = "#111827";
    };
    resize();
    window.addEventListener("resize", resize);
    return () => window.removeEventListener("resize", resize);
  }, [captured]);

  function pos(e: React.PointerEvent<HTMLCanvasElement>) {
    const rect = e.currentTarget.getBoundingClientRect();
    return { x: e.clientX - rect.left, y: e.clientY - rect.top };
  }
  function start(e: React.PointerEvent<HTMLCanvasElement>) {
    if (disabled) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    drawing.current = true;
    last.current = pos(e);
  }
  function move(e: React.PointerEvent<HTMLCanvasElement>) {
    if (!drawing.current) return;
    const ctx = canvasRef.current?.getContext("2d");
    if (!ctx || !last.current) return;
    const p = pos(e);
    ctx.beginPath();
    ctx.moveTo(last.current.x, last.current.y);
    ctx.lineTo(p.x, p.y);
    ctx.stroke();
    last.current = p;
    if (!dirty) setDirty(true);
  }
  function end() {
    drawing.current = false;
    last.current = null;
  }

  function clear() {
    const canvas = canvasRef.current;
    const ctx = canvas?.getContext("2d");
    if (!canvas || !ctx) return;
    const { width, height } = canvas.getBoundingClientRect();
    ctx.fillStyle = "#ffffff";
    ctx.fillRect(0, 0, width, height);
    setDirty(false);
  }

  function capture() {
    const canvas = canvasRef.current;
    if (!canvas || !dirty) { toast.error("Draw a signature first."); return; }
    const b64 = canvas.toDataURL("image/png").split(",")[1] ?? "";
    onChange(b64);
    setDirty(false);
  }

  function redo() {
    onChange(null);
    setDirty(false);
  }

  if (captured) {
    return (
      <div className="space-y-2">
        <div className="relative overflow-hidden rounded-xl border border-border bg-white">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={`data:image/png;base64,${value}`} alt="Captured signature" className="block h-[168px] w-full object-contain" />
          <span className="absolute left-3 top-3 inline-flex items-center gap-1 rounded-full bg-emerald-500/10 px-2 py-0.5 text-xs font-medium text-emerald-600 dark:text-emerald-400">
            <Check className="size-3.5" /> Captured
          </span>
        </div>
        {!disabled && (
          <Button type="button" variant="outline" size="sm" onClick={redo}>
            <RotateCcw className="size-4" /> Redo
          </Button>
        )}
      </div>
    );
  }

  return (
    <div className="space-y-2">
      <div className="relative overflow-hidden rounded-xl border border-border bg-white">
        <canvas
          ref={canvasRef}
          onPointerDown={start}
          onPointerMove={move}
          onPointerUp={end}
          onPointerLeave={end}
          className="block h-[168px] w-full touch-none"
          style={{ cursor: disabled ? "not-allowed" : "crosshair" }}
        />
        {!dirty && (
          <span className="pointer-events-none absolute inset-0 flex items-center justify-center gap-2 text-sm text-muted-foreground">
            <PenLine className="size-4" /> Draw signature here
          </span>
        )}
      </div>
      <div className="flex items-center gap-3">
        <Button type="button" variant="outline" size="sm" onClick={clear} disabled={disabled || !dirty}>
          <Eraser className="size-4" /> Clear
        </Button>
        <Button type="button" size="sm" onClick={capture} disabled={disabled || !dirty}>
          <Check className="size-4" /> Capture signature
        </Button>
      </div>
    </div>
  );
}
