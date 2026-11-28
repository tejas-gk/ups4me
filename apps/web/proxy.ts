import { NextRequest, NextResponse } from "next/server";

import { COOKIE_REFRESH } from "@/lib/auth/cookies";

/**
 * Route protection (Next 16 "proxy", formerly middleware).
 * Gates the dashboard on the presence of a refresh cookie; real authorization
 * is always enforced by the backend. Auth pages redirect to the dashboard when
 * already signed in.
 */
export function proxy(req: NextRequest) {
  const { pathname } = req.nextUrl;
  const hasSession = Boolean(req.cookies.get(COOKIE_REFRESH)?.value);

  const isAuthPage =
    pathname === "/login" ||
    pathname === "/forgot-password" ||
    pathname === "/reset-password" ||
    pathname === "/verify-email" ||
    pathname === "/set-password";

  if (isAuthPage) {
    if (hasSession && (pathname === "/login" || pathname === "/forgot-password")) {
      return NextResponse.redirect(new URL("/", req.url));
    }
    return NextResponse.next();
  }

  if (!hasSession) {
    const url = new URL("/login", req.url);
    if (pathname !== "/") url.searchParams.set("next", pathname);
    return NextResponse.redirect(url);
  }
  return NextResponse.next();
}

export const config = {
  // Run on everything except static assets and the API routes.
  matcher: ["/((?!api|_next/static|_next/image|favicon.ico|.*\\.).*)"],
};
