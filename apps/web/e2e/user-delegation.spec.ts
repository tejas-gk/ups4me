import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/user-delegation";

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

/** Open the "New user" dialog and read the Role dropdown's options. */
async function roleOptions(page: Page): Promise<string[]> {
  await page.getByRole("button", { name: /New user/i }).click();
  await expect(page.getByRole("heading", { name: "Create user" })).toBeVisible({ timeout: 10_000 });
  // The Role select is the second combobox in the dialog (Phone, Role row).
  await page.getByRole("combobox").nth(0).click();
  await page.waitForTimeout(400);
  const opts = await page.getByRole("option").allTextContents();
  await page.keyboard.press("Escape");
  return opts.map((o) => o.trim()).filter(Boolean);
}

test("warehouse manager: user admin limited to warehouse executives", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "warehouse@ups4me.dev");
  await expect(page.locator('nav a[href="/admin/users"]')).toHaveCount(1);
  await page.goto("/admin/users");
  await page.waitForTimeout(1200);
  await page.screenshot({ path: `${DIR}/01-warehouse-manager-users.png`, fullPage: true });
  expect(await roleOptions(page)).toEqual(["Warehouse Executive"]);
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("service manager: user admin limited to technicians, franchise locked", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "svcmgr@ups4me.dev");
  await page.goto("/admin/users");
  await page.waitForTimeout(1200);
  await page.screenshot({ path: `${DIR}/02-service-manager-users.png`, fullPage: true });
  expect(await roleOptions(page)).toEqual(["Technician"]);
  // The dialog is still open — a franchise-bound manager gets no franchise picker,
  // just their own branch stated read-only.
  await expect(page.getByText(/accounts you create belong to your branch/i)).toBeVisible({ timeout: 10_000 });
  await expect(page.getByRole("option", { name: /Head Office/i })).toHaveCount(0);
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("franchise manager: franchise-level roles only, no warehouse/HO", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "franchisee@ups4me.dev");
  await page.goto("/admin/users");
  await page.waitForTimeout(1200);
  await page.screenshot({ path: `${DIR}/03-franchise-manager-users.png`, fullPage: true });
  const opts = await roleOptions(page);
  expect(opts).toContain("Sales Executive");
  expect(opts).toContain("Technician");
  expect(opts).toContain("Finance");
  expect(opts).not.toContain("HO Executive");
  expect(opts).not.toContain("Warehouse Manager");
  expect(opts).not.toContain("Warehouse Executive");
  expect(opts).not.toContain("Admin");
  // A franchise manager cannot clone their own role.
  expect(opts).not.toContain("Franchise Manager");
  expect(errors, errors.join("\n")).toHaveLength(0);
});

test("sales executive: no user admin at all", async ({ page }) => {
  await login(page, "sales@ups4me.dev");
  await expect(page.locator('nav a[href="/admin/users"]')).toHaveCount(0);
});
