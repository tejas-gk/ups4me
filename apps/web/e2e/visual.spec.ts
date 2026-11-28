import { test, expect, type Page } from "@playwright/test";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", "Test@12345");
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}

async function shoot(page: Page, path: string, name: string) {
  await page.goto(path);
  await page.waitForTimeout(1200);
  await page.screenshot({ path: `e2e/__screens__/${name}.png`, fullPage: true });
}

// Open the first row of a list and screenshot the detail.
async function shootFirstDetail(page: Page, listPath: string, name: string) {
  await page.goto(listPath);
  await page.waitForTimeout(1000);
  const row = page.locator("tbody tr.cursor-pointer").first();
  if (await row.count()) {
    await row.click();
    await page.waitForTimeout(1200);
    await page.screenshot({ path: `e2e/__screens__/${name}.png`, fullPage: true });
  }
}

test("visual QA: HO exec new domains", async ({ page }) => {
  await login(page, "hoexec@ups4me.dev");
  for (const [p, n] of [
    ["/procurement", "ho-procurement"], ["/service", "ho-service"], ["/amc", "ho-amc"],
    ["/warranty", "ho-warranty"], ["/installations", "ho-installations"],
    ["/quotations", "ho-quotations"], ["/customers", "ho-customers"],
  ] as const) await shoot(page, p, n);
  await shootFirstDetail(page, "/orders", "ho-order-detail");
  await shootFirstDetail(page, "/leads", "ho-lead-detail");
  await shootFirstDetail(page, "/invoices", "ho-invoice-detail");
});

test("visual QA: warehouse ops", async ({ page }) => {
  await login(page, "warehouse@ups4me.dev");
  await shoot(page, "/inventory", "wh-inventory");
  await shoot(page, "/dispatch", "wh-dispatch");
  await shoot(page, "/vendors", "wh-vendors");
});
