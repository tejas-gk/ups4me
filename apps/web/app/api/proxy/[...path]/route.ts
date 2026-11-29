import { NextRequest, NextResponse } from "next/server";

import { upstreamFetch } from "@/lib/api/server";
import { apiUrl } from "@/lib/config";
import {
  clearSessionCookies,
  getAccessToken,
  getRefreshToken,
  setSessionCookies,
} from "@/lib/auth/cookies";
import { refreshTokens } from "@/lib/auth/refresh";

export const dynamic = "force-dynamic";

async function handle(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  const { path } = await ctx.params;
  if (path.some((segment) => !segment || segment === "." || segment === ".." || segment.includes("\\"))) {
    return NextResponse.json({ error: "Invalid path" }, { status: 400 });
  }
  const base = new URL(apiUrl("/"));
  const upstreamPath = `/${path.join("/")}`;
  const resolved = new URL(apiUrl(upstreamPath));
  if (!resolved.pathname.startsWith(base.pathname)) {
    return NextResponse.json({ error: "Invalid path" }, { status: 400 });
  }
  const target = `${upstreamPath}${req.nextUrl.search}`;

  if (!["GET", "HEAD", "OPTIONS"].includes(req.method)) {
    const origin = req.headers.get("origin");
    const proto = req.headers.get("x-forwarded-proto") ?? req.nextUrl.protocol.replace(":", "");
    const host = req.headers.get("x-forwarded-host") ?? req.headers.get("host") ?? req.nextUrl.host;
    const forwardedOrigin = `${proto}://${host}`;
    const allowed = new Set([req.nextUrl.origin, forwardedOrigin]);
    const site = process.env.NEXT_PUBLIC_SITE_URL;
    if (site) allowed.add(site.replace(/\/$/, ""));
    if (origin && !allowed.has(origin)) {
      return NextResponse.json({ error: "Invalid origin" }, { status: 403 });
    }
    if (!origin && req.headers.get("sec-fetch-site") === "cross-site") {
      return NextResponse.json({ error: "Invalid origin" }, { status: 403 });
    }
  }

  const body =
    req.method === "GET" || req.method === "HEAD" ? undefined : await req.text();

  const forwardHeaders: HeadersInit = {};
  const ct = req.headers.get("content-type");
  if (ct) (forwardHeaders as Record<string, string>)["Content-Type"] = ct;

  const call = (token?: string) =>
    upstreamFetch(target, {
      method: req.method,
      headers: forwardHeaders,
      body,
      accessToken: token,
    });

  let access = await getAccessToken();
  let res = await call(access);

  // Access token missing/expired -> try a single silent refresh + retry.
  if (res.status === 401) {
    const refresh = await getRefreshToken();
    if (refresh) {
      const pair = await refreshTokens(refresh);
      if (pair) {
        await setSessionCookies(pair.access_token, pair.refresh_token);
        access = pair.access_token;
        res = await call(access);
      } else {
        await clearSessionCookies();
      }
    }
  }

  const respBody = await res.arrayBuffer();
  const out = new NextResponse(respBody, { status: res.status });
  const outCt = res.headers.get("content-type");
  if (outCt) out.headers.set("content-type", outCt);
  return out;
}

export const GET = handle;
export const POST = handle;
export const PATCH = handle;
export const PUT = handle;
export const DELETE = handle;
