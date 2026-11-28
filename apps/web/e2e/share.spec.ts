import { test, expect, type Page } from "@playwright/test";
const PASSWORD = "Test@12345";
async function login(page: Page, email: string) {
  await page.goto("/login"); await page.fill("#email", email); await page.fill("#password", PASSWORD);
  await page.click('button[type="submit"]'); await page.waitForURL("**/", { timeout: 20000 });
  await expect(page.getByText(/Welcome back/i)).toBeVisible({ timeout: 20000 });
}
test("invoice share popup shows link + WhatsApp + Email", async ({ page }) => {
  const errors: string[] = []; page.on("pageerror", e => errors.push(String(e)));
  await login(page, "hoexec@ups4me.dev");
  await page.goto("/invoices"); await page.waitForTimeout(1200);
  await page.locator("table tbody tr").first().click(); await page.waitForTimeout(1200);
  await page.getByRole("button", { name: /^Share$/i }).first().click();
  await page.waitForTimeout(1200);
  await expect(page.getByRole("button", { name: /WhatsApp/i })).toBeVisible({ timeout: 10000 });
  await expect(page.getByRole("button", { name: /Email/i })).toBeVisible();
  await page.screenshot({ path: "e2e/__screens__/notifications/04-share-popup.png" });
  expect(errors, errors.join("\n")).toHaveLength(0);
});
