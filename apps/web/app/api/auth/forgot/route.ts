import { NextRequest, NextResponse } from "next/server";

import { upstreamFetch } from "@/lib/api/server";

export async function POST(req: NextRequest) {
  const res = await upstreamFetch("/auth/forgot-password", {
    method: "POST",
    body: await req.text(),
  });
  return NextResponse.json(await res.json(), { status: res.status });
}
