import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", PASSWORD);
  await page.click('button[type="submit"]');
  await page.waitForURL("**/", { timeout: 20_000 });
  // Dashboard welcome header
  await expect(page.getByText(/Welcome back/i)).toBeVisible({ timeout: 20_000 });
}

// batch12: Reports was merged into Finance Analytics (/finance, titled "Analytics")
// and the standalone /reports page removed. `analytics` = roles that see it.
const ROLES: { key: string; email: string; analytics: boolean }[] = [
  { key: "hoexec", email: "hoexec@ups4me.dev", analytics: true },
  { key: "finance", email: "finance@ups4me.dev", analytics: true },
  // franchisee@ is now the franchise_manager account.
  { key: "franchisee", email: "franchisee@ups4me.dev", analytics: true },
  { key: "sales", email: "sales@ups4me.dev", analytics: false },
  // warehouse@ is now the warehouse_manager account.
  { key: "warehouse", email: "warehouse@ups4me.dev", analytics: false },
  { key: "svcmgr", email: "svcmgr@ups4me.dev", analytics: false },
  { key: "support", email: "support@ups4me.dev", analytics: false },
];

for (const r of ROLES) {
  test(`${r.key}: dashboard renders`, async ({ page }) => {
    const errors: string[] = [];
    page.on("pageerror", (e) => errors.push(String(e)));
    await login(page, r.email);
    await page.waitForTimeout(1500); // let queries settle
    await page.screenshot({ path: `e2e/__screens__/${r.key}-dashboard.png`, fullPage: true });
    // no runtime errors, no Next error overlay
    expect(errors, errors.join("\n")).toHaveLength(0);
    await expect(page.locator("text=Unhandled Runtime Error")).toHaveCount(0);

    if (r.analytics) {
      await page.goto("/finance");
      await expect(page.getByRole("heading", { name: "Analytics", level: 2 })).toBeVisible({ timeout: 20_000 });
      await page.waitForTimeout(1500);
      await page.screenshot({ path: `e2e/__screens__/${r.key}-analytics.png`, fullPage: true });
      expect(errors, errors.join("\n")).toHaveLength(0);
    }
  });
}
