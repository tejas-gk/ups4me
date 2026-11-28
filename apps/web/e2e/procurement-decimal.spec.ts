import { test, expect, type Page } from "@playwright/test";

/** Regression: the API sends `Decimal` columns as JSON strings, so
 *  `po.total_amount + gst` silently concatenated ("300.00" + 54 = "300.0054")
 *  and the PO Grand total rendered ₹300.01 instead of ₹354. */
async function login(page: Page, email: string) {
  await page.goto("/login");
  await page.fill("#email", email);
  await page.fill("#password", "Test@12345");
  await page.click('button[type="submit"]');
  await page.waitForURL("**/", { timeout: 20_000 });
}

test("purchase order totals do maths, not string concatenation", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  await login(page, "warehouse@ups4me.dev");
  await page.goto("/procurement");
  await page.waitForTimeout(1200);
  // The seeded repro PO: 2 x 150 = 300 subtotal, 18% GST = 54, grand total 354.
  await page.getByText("HO-PO-00001").first().click();
  await page.waitForTimeout(1500);
  await page.screenshot({ path: "e2e/__screens__/procurement-decimal/01-po-totals.png", fullPage: true });

  const body = await page.locator("body").innerText();
  expect(body).toContain("Grand total");
  expect(body).toMatch(/₹\s?354/);          // correct arithmetic
  expect(body).not.toMatch(/₹\s?300\.01/);  // the concatenation bug
  expect(errors, errors.join("\n")).toHaveLength(0);
});
