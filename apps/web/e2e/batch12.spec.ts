import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/batch12";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", PASSWORD);
  await page.click('button[type="submit"]');
  await page.waitForURL("**/", { timeout: 20_000 });
  await expect(page.getByText(/Welcome back/i)).toBeVisible({ timeout: 20_000 });
}
function trackErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  return errors;
}
async function shot(page: Page, name: string) {
  await page.waitForTimeout(700);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}

test("customer support: orders view-only (no blackout) + support cases", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "support@ups4me.dev");
  // Support Cases nav present.
  await expect(page.getByRole("link", { name: /Support Cases/i })).toBeVisible({ timeout: 15_000 });
  // Orders list renders.
  await page.goto("/orders");
  await page.waitForTimeout(1200);
  await shot(page, "01-cs-orders");
  // Open the first order (if any) — the detail must render a body, not black out.
  const firstOrder = page.locator('a[href^="/orders/"]').first();
  if (await firstOrder.count()) {
    await firstOrder.click();
    await page.waitForTimeout(1500);
    await expect(page.getByText(/Products|Payments|Delivery|Summary/i).first()).toBeVisible({ timeout: 15_000 });
    await shot(page, "02-cs-order-detail");
  }
  // Support cases page renders.
  await page.goto("/support-cases");
  await page.waitForTimeout(1200);
  await shot(page, "03-cs-support-cases");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("admin: Administration-only nav", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "admin@ups4me.dev");
  await shot(page, "04-admin-dashboard");
  // Administration nav present.
  await expect(page.locator('nav a[href="/admin/users"]').first()).toBeVisible({ timeout: 15_000 });
  // Operational nav hidden (admin locked to Administration).
  await expect(page.locator('nav a[href="/leads"]')).toHaveCount(0);
  await expect(page.locator('nav a[href="/orders"]')).toHaveCount(0);
  await expect(page.locator('nav a[href="/finance"]')).toHaveCount(0);
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("ho executive: merged Analytics page renders", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/finance");
  await page.waitForTimeout(1500);
  await shot(page, "05-analytics");
  // Reports page is gone.
  await page.goto("/reports");
  await page.waitForTimeout(800);
  await shot(page, "06-reports-gone");
  expect(errors, errors.join("\n")).toHaveLength(0);
});
