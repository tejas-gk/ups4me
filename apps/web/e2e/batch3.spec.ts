import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/batch3";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", PASSWORD);
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}
async function snap(page: Page, name: string) {
  await page.waitForTimeout(900);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}

test("inventory tabs + stock overview", async ({ page }) => {
  await login(page, "admin@ups4me.dev");
  await page.goto("/inventory");
  await page.waitForTimeout(1600);
  await snap(page, "01-stock-overview");

  // Expand a product's units if available.
  const viewBtn = page.getByRole("button", { name: /view units/i }).first();
  if (await viewBtn.count()) { await viewBtn.click(); await snap(page, "02-view-units-dialog"); await page.keyboard.press("Escape"); }

  await page.getByRole("tab", { name: /untagged/i }).click(); await snap(page, "03-untagged");
  const tagBtn = page.getByRole("button", { name: /tag serials/i }).first();
  if (await tagBtn.count()) { await tagBtn.click(); await snap(page, "04-serial-wizard"); await page.keyboard.press("Escape"); }

  await page.getByRole("tab", { name: /faulty/i }).click(); await snap(page, "05-faulty");
  await page.getByRole("tab", { name: /demand/i }).click(); await snap(page, "06-demand-threshold");
});

test("products archive section", async ({ page }) => {
  await login(page, "admin@ups4me.dev");
  await page.goto("/admin/products");
  await page.waitForTimeout(1500);
  const arch = page.getByRole("button", { name: /archived products/i }).first();
  if (await arch.count()) { await arch.click(); await snap(page, "07-products-archived"); }
  else await snap(page, "07-products-no-archive-toggle");
});

test("dispatch ship dialog has photo field", async ({ page }) => {
  await login(page, "admin@ups4me.dev");
  await page.goto("/dispatch");
  await page.waitForTimeout(1500);
  // Open an approved dispatch (row shows "Approved").
  const approved = page.locator("table tbody tr", { hasText: /approved/i }).first();
  if (await approved.count()) {
    await approved.click();
    await page.waitForTimeout(1500);
    const ship = page.getByRole("button", { name: /mark dispatched/i }).first();
    if (await ship.count()) { await ship.click(); await snap(page, "08-dispatch-ship-photos"); }
    else await snap(page, "08-dispatch-detail");
  } else await snap(page, "08-dispatch-list");
});
