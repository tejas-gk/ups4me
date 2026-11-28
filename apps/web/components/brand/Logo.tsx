import { cn } from "@/lib/utils";

/**
 * The official UPS4ME wordmark (public/ups4me-logo.png, 242×100 ≈ 2.42:1).
 * Rendered at a fixed height with width:auto so the proportions never distort.
 * `showText` is kept for API compatibility (the wordmark already includes the
 * name); it is not used to toggle anything now.
 */
export function Logo({
  className,
  showText = true, // eslint-disable-line @typescript-eslint/no-unused-vars
}: {
  className?: string;
  showText?: boolean;
}) {
  return (
    <img
      src="/ups4me-logo.png"
      alt="UPS4ME"
      className={cn("h-8 w-auto select-none", className)}
    />
  );
}
