"use client";

export class ApiError extends Error {
  status: number;
  code?: string;
  constructor(status: number, message: string, code?: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

async function parse(res: Response) {
  const text = await res.text();
  if (!text) return undefined;
  try {
    return JSON.parse(text);
  } catch {
    return text;
  }
}

/** Turn one FastAPI 422 detail item into "Field: message". */
function fieldError(item: unknown): string | undefined {
  if (!item || typeof item !== "object") return undefined;
  const it = item as { loc?: unknown[]; msg?: string };
  const msg = typeof it.msg === "string" ? it.msg.replace(/^Value error,\s*/i, "") : undefined;
  if (!msg) return undefined;
  // loc is like ["body", "phone"] — take the last string segment as the field name.
  const seg = Array.isArray(it.loc)
    ? [...it.loc].reverse().find((s) => typeof s === "string" && s !== "body")
    : undefined;
  const label =
    typeof seg === "string"
      ? seg.replace(/_/g, " ").replace(/^\w/, (c) => c.toUpperCase())
      : undefined;
  return label ? `${label}: ${msg}` : msg;
}

/** Normalize an error body (proxy `error`, string `detail`, or FastAPI 422 `detail[]`)
 *  into a single human-readable message. Central so every call site gets real text. */
function extractMessage(data: unknown, fallback: string): { message: string; code?: string } {
  const d = data as { error?: { code?: string; message?: string }; detail?: unknown } | undefined;
  if (d?.error?.message) return { message: d.error.message, code: d.error.code };
  const detail = d?.detail;
  if (typeof detail === "string" && detail.trim()) return { message: detail };
  if (Array.isArray(detail) && detail.length) {
    const parts = detail.map(fieldError).filter(Boolean) as string[];
    if (parts.length) return { message: parts.join("; ") };
  }
  if (typeof data === "string" && data.trim()) return { message: data };
  return { message: fallback };
}

/** Same-origin call to the BFF proxy, which injects the bearer token + refresh. */
export async function apiFetch<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(`/api/proxy${path}`, {
    ...init,
    headers: {
      ...(init?.body ? { "Content-Type": "application/json" } : {}),
      ...init?.headers,
    },
    credentials: "same-origin",
  });
  const data = await parse(res);
  if (!res.ok) {
    const { message, code } = extractMessage(data, res.statusText || "Request failed");
    throw new ApiError(res.status, message, code);
  }
  return data as T;
}

/** Fetch a binary resource (PDF / image) through the proxy as a Blob. */
export async function apiBlob(path: string): Promise<Blob> {
  const res = await fetch(`/api/proxy${path}`, { credentials: "same-origin" });
  if (!res.ok) {
    throw new ApiError(res.status, res.statusText || "Could not load file");
  }
  return res.blob();
}

/** Same-origin call to a BFF auth route (login/logout/etc.). */
export async function authFetch<T>(path: string, body?: unknown): Promise<T> {
  const res = await fetch(`/api/auth/${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: body ? JSON.stringify(body) : undefined,
    credentials: "same-origin",
  });
  const data = await parse(res);
  if (!res.ok) {
    const { message, code } = extractMessage(data, "Request failed");
    throw new ApiError(res.status, message, code);
  }
  return data as T;
}
