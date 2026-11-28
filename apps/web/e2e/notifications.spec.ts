import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/notifications";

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
  await page.waitForTimeout(900);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}

test("notifications admin: 4 tabs incl Events Config", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "admin@ups4me.dev");
  await page.goto("/admin/notifications");
  await page.waitForTimeout(1200);
  await expect(page.getByRole("tab", { name: /Routing/i })).toBeVisible({ timeout: 15_000 });
  await expect(page.getByRole("tab", { name: /Events Config/i })).toBeVisible();
  await shot(page, "01-routing");
  // Routing rows should show channel badges (multi-channel model).
  await page.getByRole("tab", { name: /Events Config/i }).click();
  await page.waitForTimeout(1200);
  await shot(page, "02-events-config");
  // WhatsApp tab still present + functional config form.
  await page.getByRole("tab", { name: /WhatsApp/i }).click();
  await shot(page, "03-whatsapp");
  expect(errors, errors.join("\n")).toHaveLength(0);
});
