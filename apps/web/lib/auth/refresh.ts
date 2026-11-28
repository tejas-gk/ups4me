import "server-only";

import { upstreamFetch } from "@/lib/api/server";
import type { TokenPair } from "@/lib/types";

// Coalesce concurrent refreshes for the same token within this process.
const inflight = new Map<string, Promise<TokenPair | null>>();

async function doRefresh(refreshToken: string): Promise<TokenPair | null> {
  const res = await upstreamFetch("/auth/refresh", {
    method: "POST",
    body: JSON.stringify({ refresh_token: refreshToken }),
  });
  if (!res.ok) return null;
  return (await res.json()) as TokenPair;
}

export function refreshTokens(refreshToken: string): Promise<TokenPair | null> {
  const existing = inflight.get(refreshToken);
  if (existing) return existing;
  const p = doRefresh(refreshToken).finally(() => inflight.delete(refreshToken));
  inflight.set(refreshToken, p);
  return p;
}
