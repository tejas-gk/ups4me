import "server-only";
import { cookies } from "next/headers";

import { serverConfig } from "@/lib/config";

export const COOKIE_ACCESS = "ups_at";
export const COOKIE_REFRESH = "ups_rt";
export const COOKIE_ACCENT = "ups_accent";
export const COOKIE_THEME = "ups_theme";

const baseOpts = {
  httpOnly: true,
  secure: serverConfig.cookieSecure,
  sameSite: "lax" as const,
  path: "/",
};

export async function setSessionCookies(access: string, refresh: string) {
  const store = await cookies();
  store.set(COOKIE_ACCESS, access, { ...baseOpts, maxAge: serverConfig.accessTtl });
  // Path "/" so both the proxy route handler and route-protection can read it.
  store.set(COOKIE_REFRESH, refresh, { ...baseOpts, maxAge: serverConfig.refreshTtl });
}

export async function clearSessionCookies() {
  const store = await cookies();
  store.delete(COOKIE_ACCESS);
  store.delete(COOKIE_REFRESH);
}

export async function getAccessToken(): Promise<string | undefined> {
  return (await cookies()).get(COOKIE_ACCESS)?.value;
}

export async function getRefreshToken(): Promise<string | undefined> {
  return (await cookies()).get(COOKIE_REFRESH)?.value;
}

/** Non-httpOnly preference cookies so SSR can paint theme/accent with no flash. */
export async function setPreferenceCookies(accent?: string, theme?: string) {
  const store = await cookies();
  const opts = { httpOnly: false, secure: serverConfig.cookieSecure, sameSite: "lax" as const, path: "/", maxAge: serverConfig.refreshTtl };
  if (accent) store.set(COOKIE_ACCENT, accent, opts);
  if (theme) store.set(COOKIE_THEME, theme, opts);
}
