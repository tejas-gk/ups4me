import { NextRequest, NextResponse } from "next/server";

import { upstreamFetch } from "@/lib/api/server";
import { setSessionCookies } from "@/lib/auth/cookies";
import type { TokenPair } from "@/lib/types";

export async function POST(req: NextRequest) {
  const body = await req.text();
  const res = await upstreamFetch("/auth/login", { method: "POST", body });
  const data = await res.json();
  if (!res.ok) {
    return NextResponse.json(data, { status: res.status });
  }
  const pair = data as TokenPair;
  await setSessionCookies(pair.access_token, pair.refresh_token);
  return NextResponse.json({ ok: true });
}
