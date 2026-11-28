import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/gst-finance";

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
  await page.waitForTimeout(1200);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}

test("catalog: MRP renamed to Price (excl. GST) + product type prefix", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "admin@ups4me.dev");
  await page.goto("/admin/products");
  await expect(page.getByRole("columnheader", { name: /Price \(excl\. GST\)/i }).first()).toBeVisible({ timeout: 20_000 });
  await expect(page.getByRole("columnheader", { name: /^MRP$/ })).toHaveCount(0);
  await shot(page, "01-product-ledger");

  await page.goto("/admin/product-types");
  await shot(page, "02-product-types");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("leads: inquiry date field", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "sales@ups4me.dev");
  await page.goto("/leads");
  await page.getByRole("button", { name: /New lead/i }).click().catch(() => {});
  await page.waitForTimeout(600);
  await expect(page.getByText(/Inquiry date/i).first()).toBeVisible({ timeout: 10_000 });
  await shot(page, "03-lead-inquiry-date");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("customers: code column", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/customers");
  await expect(page.getByRole("columnheader", { name: /Code/i }).first()).toBeVisible({ timeout: 20_000 });
  await shot(page, "04-customers-code");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("finance: overhauled dashboard + analytics page", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "finance@ups4me.dev");
  await shot(page, "05-finance-dashboard");
  await page.goto("/finance");
  await shot(page, "06-finance-analytics");
  await expect(page.locator("text=Unhandled Runtime Error")).toHaveCount(0);
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("finance: invoices table with money columns + export", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "finance@ups4me.dev");
  await page.goto("/invoices");
  await shot(page, "07-invoices-finance");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("sale registry: ledger + customer drill-down", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/sale-registry");
  await expect(page.getByRole("heading", { name: /Sale Registry/i }).first()).toBeVisible({ timeout: 20_000 });
  await shot(page, "08-sale-registry");
  // Try to open a customer drill-down if any product row exists.
  const view = page.getByRole("button", { name: /View customers/i }).first();
  if (await view.count()) {
    await view.click();
    await shot(page, "09-registry-drilldown");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("reports: corrected KPIs render for HO", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/reports");
  await shot(page, "10-reports");
  expect(errors, errors.join("\n")).toHaveLength(0);
});
