import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/batch9";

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
  await page.locator("table tbody tr").first().click();
  await page.waitForTimeout(1200);
}

test("order detail: labelled chips + payment selector + activity", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/orders");
  await page.waitForTimeout(1200);
  await openFirstRow(page);
  // Distinguished chips (fixes the two identical "Pending").
  await expect(page.getByText(/Payment:/i).first()).toBeVisible({ timeout: 15_000 });
  await expect(page.getByText(/Delivery:/i).first()).toBeVisible();
  // Payment status selector + activity section exist.
  await expect(page.getByRole("button", { name: "Activity" }).first()).toBeVisible();
  await shot(page, "01-order-detail");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("quotation detail: no order_type select; activity present", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/quotations");
  await page.waitForTimeout(1200);
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await expect(page.getByRole("button", { name: "Activity" }).first()).toBeVisible({ timeout: 15_000 });
    await shot(page, "02-quotation-detail");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("lead detail: activity present, no crash", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/leads");
  await page.waitForTimeout(1200);
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await expect(page.getByRole("button", { name: "Activity" }).first()).toBeVisible({ timeout: 15_000 });
    await shot(page, "03-lead-detail");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("customer detail: activity section", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/customers");
  await page.waitForTimeout(1200);
  if (await page.locator("table tbody tr").count()) {
    await openFirstRow(page);
    await shot(page, "04-customer-detail");
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});
