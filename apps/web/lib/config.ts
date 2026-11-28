/** Server-only runtime config (read from the process env by the Next server). */
import "server-only";

export const serverConfig = {
  apiBaseUrl: process.env.API_BASE_URL ?? "http://api:8000",
  apiPrefix: process.env.API_V1_PREFIX ?? "/api/v1",
  cookieSecure: (process.env.SESSION_COOKIE_SECURE ?? "true") === "true",
  accessTtl: Number(process.env.ACCESS_COOKIE_TTL ?? 900),
  refreshTtl: Number(process.env.REFRESH_COOKIE_TTL ?? 1_209_600),
};

export function apiUrl(path: string): string {
  const base = serverConfig.apiBaseUrl.replace(/\/$/, "");
  const prefix = serverConfig.apiPrefix;
  return `${base}${prefix}${path}`;
}
