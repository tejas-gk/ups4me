import "server-only";

import { apiUrl } from "@/lib/config";

/** Low-level call to the FastAPI backend from the Next server. */
export async function upstreamFetch(
  path: string,
  init: RequestInit & { accessToken?: string } = {},
): Promise<Response> {
  const { accessToken, headers, ...rest } = init;
  const h = new Headers(headers);
  if (accessToken) h.set("Authorization", `Bearer ${accessToken}`);
  if (!h.has("Content-Type") && rest.body) h.set("Content-Type", "application/json");
  return fetch(apiUrl(path), { ...rest, headers: h, cache: "no-store" });
}
