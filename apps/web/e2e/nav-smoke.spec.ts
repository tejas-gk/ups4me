import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", PASSWORD);
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}

const ROLES = [
  "hoexec", "finance", "warehouse", "franchisee", "sales", "svcmgr", "support",
].map((k) => ({ key: k, email: `${k}@ups4me.dev` }));

for (const r of ROLES) {
  test(`${r.key}: every nav page loads without error`, async ({ page }) => {
    const errors: string[] = [];
    page.on("pageerror", (e) => errors.push(`[${page.url()}] ${e.message}`));
    await login(page, r.email);

    // Collect the sidebar links this role actually sees.
    const hrefs = await page.locator("aside nav a").evaluateAll((els) =>
      Array.from(new Set(els.map((e) => (e as HTMLAnchorElement).getAttribute("href")).filter(Boolean) as string[])),
    );
    expect(hrefs.length).toBeGreaterThan(1);

    for (const href of hrefs) {
      await page.goto(href);
      // Give queries a moment; then assert no Next error overlay and no page errors so far.
      await page.waitForTimeout(700);
      await expect(page.locator("text=Unhandled Runtime Error")).toHaveCount(0);
      await expect(page.locator("text=Application error")).toHaveCount(0);
    }
    expect(errors, `${r.key} runtime errors:\n${errors.join("\n")}`).toHaveLength(0);
  });
}
