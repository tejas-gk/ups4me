import { test, expect, type Page } from "@playwright/test";

const PW = "Test@12345";
const DIR = "e2e/__screens__/batch4";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", PW);
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}
async function snap(page: Page, name: string) { await page.waitForTimeout(1200); await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true }); }

test("franchisee: no procurement nav, demand franchise-only", async ({ page }) => {
  await login(page, "franchisee@ups4me.dev");
  // Procurement must NOT be in the sidebar.
  await expect(page.locator('aside nav a[href="/procurement"]')).toHaveCount(0);
  await snap(page, "01-franchisee-nav");
  await page.goto("/inventory");
  await page.waitForTimeout(1200);
  await page.getByRole("tab", { name: /demand/i }).click();
  await snap(page, "02-franchisee-demand");
  // "Central low stock" must not appear for a franchisee.
  await expect(page.getByText(/central low stock/i)).toHaveCount(0);
});

test("admin: AMC uses admin plans", async ({ page }) => {
  await login(page, "admin@ups4me.dev");
  await page.goto("/amc");
  await page.waitForTimeout(1200);
  await snap(page, "03-amc-list");
  const newBtn = page.getByRole("button", { name: /new amc/i }).first();
  if (await newBtn.count()) { await newBtn.click(); await page.waitForTimeout(800); await snap(page, "04-amc-new-dialog"); }
});

test("admin: proofs + customer tabs", async ({ page }) => {
  await login(page, "admin@ups4me.dev");
  // Order detail proofs
  await page.goto("/orders");
  await page.waitForTimeout(1200);
  const row = page.locator("table tbody tr").first();
  if (await row.count()) { await row.click(); await snap(page, "05-order-detail"); }
  // Installation detail (report + proofs)
  await page.goto("/installations");
  await page.waitForTimeout(1200);
  const irow = page.locator("table tbody tr").first();
  if (await irow.count()) { await irow.click(); await snap(page, "06-installation-detail"); }
  // Customer 360 tabs
  await page.goto("/customers");
  await page.waitForTimeout(1200);
  const crow = page.locator("table tbody tr").first();
  if (await crow.count()) {
    await crow.click();
    await page.waitForTimeout(1400);
    await snap(page, "07-customer-detail");
    const instTab = page.getByRole("tab", { name: /installations/i }).first();
    if (await instTab.count()) { await instTab.click(); await snap(page, "08-customer-installations-tab"); }
  }
});
