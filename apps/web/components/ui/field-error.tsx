/** Inline, field-level error text. Renders nothing when there's no error. */
export function FieldError({ children }: { children?: string | null }) {
  if (!children) return null;
  return <p className="text-xs font-medium text-destructive">{children}</p>;
}
