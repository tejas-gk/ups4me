import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/uifix";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", PASSWORD);
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}

async function shot(page: Page, path: string, name: string) {
  await page.goto(path);
  await page.waitForTimeout(1600);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}

test("admin: table + picker + pdf screens", async ({ page }) => {
  const errors: string[] = [];
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });

  await login(page, "admin@ups4me.dev");

  // Ledger: dropdown Status + Type filters, prominent search, row edit/delete, pagination.
  await shot(page, "/admin/products", "products-ledger");
  // Dense tables previously flagged as sparse.
  await shot(page, "/procurement", "procurement");
  await shot(page, "/dispatch", "dispatch");
  // Multi-filter (status + priority).
  await shot(page, "/service", "service");
  // Standard list for the general look.
  await shot(page, "/leads", "leads");

  // Modal picker: open the vendor picker on a new PO.
  await page.goto("/procurement/new");
  await page.waitForTimeout(1200);
  await page.getByText("Choose vendor", { exact: true }).click();
  await page.waitForTimeout(800);
  await page.screenshot({ path: `${DIR}/picker-vendor-modal.png`, fullPage: true });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(400);

  // Product line-item picker modal.
  await page.getByText("Choose product", { exact: true }).first().click();
  await page.waitForTimeout(700);
  await page.screenshot({ path: `${DIR}/picker-product-modal.png`, fullPage: true });
  await page.keyboard.press("Escape");

  expect(errors.join("\n")).not.toMatch(/Unhandled|is not a function|Cannot read/i);
});

test("invoice detail: prominent share/download", async ({ page }) => {
  await login(page, "admin@ups4me.dev");
  await page.goto("/invoices");
  await page.waitForTimeout(1500);
  const firstRow = page.locator("table tbody tr").first();
  if (await firstRow.count()) {
    await firstRow.click();
    await page.waitForTimeout(1600);
    await page.screenshot({ path: `${DIR}/invoice-detail-actions.png`, fullPage: true });
  }
});
