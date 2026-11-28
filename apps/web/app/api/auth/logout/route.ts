import { NextResponse } from "next/server";

import { upstreamFetch } from "@/lib/api/server";
import { clearSessionCookies, getRefreshToken } from "@/lib/auth/cookies";

export async function POST() {
  const refresh = await getRefreshToken();
  if (refresh) {
    await upstreamFetch("/auth/logout", {
      method: "POST",
      body: JSON.stringify({ refresh_token: refresh }),
    }).catch(() => null);
  }
  await clearSessionCookies();
  return NextResponse.json({ ok: true });
}
