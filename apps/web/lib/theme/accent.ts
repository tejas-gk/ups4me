export const DEFAULT_ACCENT = "#0E8C7F";

export const ACCENT_PRESETS: { name: string; value: string }[] = [
  { name: "Teal", value: "#0E8C7F" },
  { name: "Emerald", value: "#10B981" },
  { name: "Blue", value: "#3B82F6" },
  { name: "Indigo", value: "#4F46E5" },
  { name: "Violet", value: "#7A5AF8" },
  { name: "Amber", value: "#F59E0B" },
  { name: "Rose", value: "#F43F5E" },
  { name: "Slate", value: "#475569" },
];

function isValidHex(hex: string): boolean {
  return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(hex);
}

// Primary is graphite (theme-aware, defined in globals.css) and deliberately NOT
// driven by the user accent. The accent now only tints small highlights.
const ACCENT_VARS = [
  "--ring",
  "--sidebar-ring",
  "--chart-1",
] as const;

/** CSS that overrides the accent-derived tokens with a per-user hex color. */
export function accentStyle(hex: string): string {
  const color = isValidHex(hex) ? hex : DEFAULT_ACCENT;
  return ACCENT_VARS.map((v) => `${v}:${color}`).join(";");
}

/** Apply an accent live in the browser and persist it to the SSR cookie. */
export function applyAccent(hex: string) {
  if (typeof document === "undefined") return;
  const color = isValidHex(hex) ? hex : DEFAULT_ACCENT;
  for (const v of ACCENT_VARS) document.documentElement.style.setProperty(v, color);
  const maxAge = 60 * 60 * 24 * 365;
  document.cookie = `ups_accent=${encodeURIComponent(color)};path=/;max-age=${maxAge};samesite=lax`;
}
