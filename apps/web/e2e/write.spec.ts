import { test, expect, type Page } from "@playwright/test";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", "Test@12345");
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}

test("create customer through the UI", async ({ page }) => {
  await login(page, "sales@ups4me.dev");
  await page.goto("/customers");
  await page.getByRole("button", { name: /New customer/i }).click();
  const name = `E2E Web ${Date.now()}`;
  await page.getByPlaceholder("Customer name").fill(name);
  await page.getByRole("button", { name: /Create customer/i }).click();
  // Toast confirms; the new row appears after refetch.
  await expect(page.getByText(name)).toBeVisible({ timeout: 15_000 });
});
