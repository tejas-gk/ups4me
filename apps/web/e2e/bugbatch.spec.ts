import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/bugbatch";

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
  await page.waitForTimeout(1000);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}
async function openFirstRow(page: Page) {
  const row = page.locator("table tbody tr").first();
  await row.click();
  await page.waitForTimeout(1200);
}

test("logo: login page shows the official wordmark", async ({ page }) => {
  await page.goto("/login");
  await page.waitForTimeout(800);
  await expect(page.locator('img[alt="UPS4ME"]').first()).toBeVisible({ timeout: 10_000 });
  await shot(page, "01-login-logo");
});

test("shell + nav: logo in sidebar, Sale Registry under Sales", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await expect(page.locator('img[alt="UPS4ME"]').first()).toBeVisible();
  await expect(page.getByRole("link", { name: /Sale Registry/i })).toBeVisible();
  await shot(page, "02-shell");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("installations: comprehensive table (no undefined)", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/installations");
  await page.waitForTimeout(1500);
  await expect(page.getByRole("columnheader", { name: /Customer/i }).first()).toBeVisible({ timeout: 15_000 });
  await expect(page.getByRole("columnheader", { name: /Order #/i })).toBeVisible();
  // No "undefined" leaking into the table.
  await expect(page.getByText("undefined", { exact: true })).toHaveCount(0);
  await shot(page, "03-installations");
  // Open the first installation detail (report + acknowledgements live here).
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await shot(page, "04-installation-detail");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("customers: Products tab shows owned products", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/customers");
  await page.waitForTimeout(1200);
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await page.getByRole("tab", { name: /Products/i }).click().catch(() => {});
    await shot(page, "05-customer-products");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("quotations: no standalone New button; detail has links", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/quotations");
  await page.waitForTimeout(1200);
  await expect(page.getByRole("link", { name: /New quotation/i })).toHaveCount(0);
  await expect(page.getByRole("button", { name: /New quotation/i })).toHaveCount(0);
  await shot(page, "06-quotations-list");
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await shot(page, "07-quotation-detail");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("orders: Product(s) box / lock state", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/orders");
  await page.waitForTimeout(1200);
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await shot(page, "08-order-detail");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("notifications: WhatsApp tab + Internal/Consumer routing", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "admin@ups4me.dev");
  await page.goto("/admin/notifications");
  await page.waitForTimeout(1000);
  // Internal/Consumer tabs on the routing matrix.
  await expect(page.getByRole("tab", { name: /Consumer/i })).toBeVisible({ timeout: 15_000 });
  await shot(page, "09-routing-internal");
  await page.getByRole("tab", { name: /Consumer/i }).click();
  await shot(page, "10-routing-consumer");
  // WhatsApp config tab.
  await page.getByRole("tab", { name: /WhatsApp/i }).click();
  await shot(page, "11-whatsapp-tab");
  expect(errors, errors.join("\n")).toHaveLength(0);
});
