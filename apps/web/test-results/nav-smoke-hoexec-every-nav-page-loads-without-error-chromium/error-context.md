# Instructions

- Following Playwright test failed.
- Explain why, be concise, respect Playwright best practices.
- Provide a snippet of code with the fix, if possible.

# Test info

- Name: nav-smoke.spec.ts >> hoexec: every nav page loads without error
- Location: e2e/nav-smoke.spec.ts:19:7

# Error details

```
Error: page.waitForTimeout: Target page, context or browser has been closed
```

# Test source

```ts
  1  | import { test, expect, type Page } from "@playwright/test";
  2  | 
  3  | const PASSWORD = "Test@12345";
  4  | 
  5  | async function login(page: Page, email: string) {
  6  |   await page.goto("/login");
  7  |   await page.fill("#email", email);
  8  |   await page.fill("#password", PASSWORD);
  9  |   await page.click('button[type="submit"]');
  10 |   await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  11 |   await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
  12 | }
  13 | 
  14 | const ROLES = [
  15 |   "hoexec", "finance", "warehouse", "franchisee", "sales", "svcmgr", "support",
  16 | ].map((k) => ({ key: k, email: `${k}@ups4me.dev` }));
  17 | 
  18 | for (const r of ROLES) {
  19 |   test(`${r.key}: every nav page loads without error`, async ({ page }) => {
  20 |     const errors: string[] = [];
  21 |     page.on("pageerror", (e) => errors.push(`[${page.url()}] ${e.message}`));
  22 |     await login(page, r.email);
  23 | 
  24 |     // Collect the sidebar links this role actually sees.
  25 |     const hrefs = await page.locator("aside nav a").evaluateAll((els) =>
  26 |       Array.from(new Set(els.map((e) => (e as HTMLAnchorElement).getAttribute("href")).filter(Boolean) as string[])),
  27 |     );
  28 |     expect(hrefs.length).toBeGreaterThan(1);
  29 | 
  30 |     for (const href of hrefs) {
  31 |       await page.goto(href);
  32 |       // Give queries a moment; then assert no Next error overlay and no page errors so far.
> 33 |       await page.waitForTimeout(700);
     |                  ^ Error: page.waitForTimeout: Target page, context or browser has been closed
  34 |       await expect(page.locator("text=Unhandled Runtime Error")).toHaveCount(0);
  35 |       await expect(page.locator("text=Application error")).toHaveCount(0);
  36 |     }
  37 |     expect(errors, `${r.key} runtime errors:\n${errors.join("\n")}`).toHaveLength(0);
  38 |   });
  39 | }
  40 | 
```