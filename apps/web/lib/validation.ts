/**
 * Shared field validators + input sanitizers used across the web forms.
 * Each validator returns an error message string, or null when the value is valid.
 * Empty values pass unless `required` is set — required-ness is validated separately
 * so optional fields don't error when blank.
 */

export const onlyDigits = (v: string): string => v.replace(/\D+/g, "");

/** Uppercase + strip anything that isn't A–Z or 0–9 (GSTIN/PAN). */
export const upperAlnum = (v: string): string => v.toUpperCase().replace(/[^A-Z0-9]/g, "");

export function required(v: string | null | undefined, label = "This field"): string | null {
  return v != null && String(v).trim() !== "" ? null : `${label} is required`;
}

/** Mirrors the server (`app/core/validators.phone`): a 10-digit Indian mobile
 *  starting 6–9, or an international number in +<country><number> form. */
export function phone(v: string, opts: { required?: boolean } = {}): string | null {
  const s = v.trim();
  if (!s) return opts.required ? "Phone number is required" : null;
  const compact = s.replace(/[\s-]/g, "");
  if (/^[6-9][0-9]{9}$/.test(compact)) return null;
  if (/^\+[1-9][0-9]{7,14}$/.test(compact)) return null;
  return "Enter a 10-digit mobile number starting 6-9 (example: 9876543210), or an international number with its country code (example: +14155550123)";
}

export function email(v: string, opts: { required?: boolean } = {}): string | null {
  const s = v.trim();
  if (!s) return opts.required ? "Email is required" : null;
  // Pragmatic RFC-ish check: local@domain.tld
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s) ? null : "Enter a valid email address";
}

export function gstin(v: string, opts: { required?: boolean } = {}): string | null {
  const s = v.trim().toUpperCase();
  if (!s) return opts.required ? "GSTIN is required" : null;
  // 2 state digits + 10-char PAN + entity digit + Z + checksum char
  return /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$/.test(s)
    ? null
    : "GSTIN must be 15 characters — 2-digit state code, 5 letters, 4 digits, 1 letter, 1 letter or digit, 'Z', then 1 letter or digit. Example: 22AAAAA0000A1Z5";
}

export function pan(v: string, opts: { required?: boolean } = {}): string | null {
  const s = v.trim().toUpperCase();
  if (!s) return opts.required ? "PAN is required" : null;
  return /^[A-Z]{5}[0-9]{4}[A-Z]$/.test(s)
    ? null
    : "PAN must be 10 characters — 5 letters, then 4 digits, then 1 letter. Example: AAAAA9999A";
}

export function pincode(v: string, opts: { required?: boolean } = {}): string | null {
  const d = onlyDigits(v);
  if (!d) return opts.required ? "Pincode is required" : null;
  return /^[1-9][0-9]{5}$/.test(d)
    ? null
    : "PIN code must be 6 digits and cannot start with 0. Example: 600001";
}

export function stateCode(v: string, opts: { required?: boolean } = {}): string | null {
  const d = onlyDigits(v);
  if (!d) return opts.required ? "State code is required" : null;
  return /^[0-9]{2}$/.test(d)
    ? null
    : "State code must be exactly 2 digits — the first two of the GSTIN. Example: 33 for Tamil Nadu";
}

/** A numeric amount/quantity. Returns an error for non-numeric, negative, or (optionally)
 *  out-of-range values. Empty passes unless `required`. */
export function number(
  v: string | number,
  opts: { required?: boolean; min?: number; max?: number; integer?: boolean; label?: string } = {},
): string | null {
  const label = opts.label ?? "Value";
  const s = String(v).trim();
  if (s === "") return opts.required ? `${label} is required` : null;
  const n = Number(s);
  if (!Number.isFinite(n)) return `${label} must be a number`;
  if (opts.integer && !Number.isInteger(n)) return `${label} must be a whole number`;
  if (opts.min != null && n < opts.min) return `${label} must be at least ${opts.min}`;
  if (opts.max != null && n > opts.max) return `${label} must be at most ${opts.max}`;
  return null;
}

/** Clamp a numeric string into [min,max] without discarding an in-progress "" or "-". */
export function clampNumberInput(v: string, min?: number, max?: number): string {
  if (v === "" || v === "-") return v;
  const n = Number(v);
  if (!Number.isFinite(n)) return "";
  if (min != null && n < min) return String(min);
  if (max != null && n > max) return String(max);
  return v;
}

/** Collect the first error from a map of {field: message|null}; returns null if all clean. */
export function firstError(errors: Record<string, string | null>): string | null {
  for (const k of Object.keys(errors)) {
    if (errors[k]) return errors[k];
  }
  return null;
}

export function ifsc(v: string, opts: { required?: boolean } = {}): string | null {
  const s = v.trim().toUpperCase();
  if (!s) return opts.required ? "IFSC code is required" : null;
  return /^[A-Z]{4}0[A-Z0-9]{6}$/.test(s)
    ? null
    : "IFSC code must be 11 characters — 4 bank letters, '0', then 6 letters or digits. Example: HDFC0001234";
}

export function hsn(v: string, opts: { required?: boolean } = {}): string | null {
  const d = onlyDigits(v);
  if (!d) return opts.required ? "HSN code is required" : null;
  return /^[0-9]{4,8}$/.test(d)
    ? null
    : "HSN code must be 4 to 8 digits. Example: 8504";
}

/** A short alphanumeric code (franchise code, product-type prefix, …). */
export function code(v: string, label: string, max: number, opts: { required?: boolean } = {}): string | null {
  const s = v.trim();
  if (!s) return opts.required ? `${label} is required` : null;
  if (!/^[A-Za-z0-9]+$/.test(s))
    return `${label} may use letters and digits only — no spaces or punctuation`;
  if (s.length > max) return `${label} must be at most ${max} characters`;
  return null;
}
