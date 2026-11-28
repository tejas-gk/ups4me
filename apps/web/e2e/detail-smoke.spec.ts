import { test, expect, type Page } from "@playwright/test";

async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", "Test@12345");
  await page.click('button[type="submit"]');
  await page.waitForURL((u) => new URL(u).pathname === "/", { timeout: 20_000 });
  await expect(page.locator('aside nav a[href="/"]').first()).toBeVisible({ timeout: 20_000 });
}

const DETAILS: [string, string, boolean][] = [
  ["/leads/877d7456-124d-4f44-a92d-71929b25240a", "d-lead", false],
  ["/customers/0fe5cbf3-224c-4db5-8214-2ccd8722e896", "d-customer", true],
  ["/quotations/b9a35fea-1d8e-4def-a536-4b0bf28446b4", "d-quotation", false],
  ["/orders/ad6740ce-837a-4ab6-9f9e-b02fa8bd5d31", "d-order", true],
  ["/invoices/98ffa091-0a04-43cf-bd79-a113cb48107e", "d-invoice", true],
  ["/procurement/cd14d4ae-0de0-45bf-8a76-235703749c0a", "d-procurement", true],
  ["/dispatch/fa8633dc-2887-4571-bbe1-6a912bd467ce", "d-dispatch", true],
  ["/service/a85f51c5-fe2f-41da-90d3-3ebe36228427", "d-service", true],
  ["/warranty/5087728f-614c-41bb-8536-e1c70c21642b", "d-warranty", false],
  ["/installations/edd3808f-cbd8-4a1e-9864-9f9112ac519b", "d-installation", false],
  ["/service/inbox", "d-service-inbox", true],
  ["/warranty/approvals", "d-warranty-approvals", false],
];

test("detail pages render without error", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (e) => errors.push(`[${page.url()}] ${e.message}`));
  await login(page, "admin@ups4me.dev");
  for (const [path, name, screenshot] of DETAILS) {
    await page.goto(path);
    await page.waitForTimeout(1100);
    await expect(page.locator("text=Unhandled Runtime Error"), `error at ${path}`).toHaveCount(0);
    await expect(page.locator("text=Application error"), `app error at ${path}`).toHaveCount(0);
    if (screenshot) await page.screenshot({ path: `e2e/__screens__/${name}.png`, fullPage: true });
  }
  expect(errors, errors.join("\n")).toHaveLength(0);
});
