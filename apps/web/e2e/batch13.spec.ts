import { test, expect, type Page } from "@playwright/test";

const PASSWORD = "Test@12345";
const DIR = "e2e/__screens__/batch13";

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
  await page.waitForTimeout(600);
  await page.screenshot({ path: `${DIR}/${name}.png`, fullPage: true });
}
function todayISO(): string {
  const d = new Date();
  return new Date(d.getTime() - d.getTimezoneOffset() * 60_000).toISOString().slice(0, 10);
}

// Item 1 — the follow-up date pickers cannot look backwards.
test("follow-up date inputs are floored at today", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "sales@ups4me.dev");

  await page.goto("/leads");
  await page.getByRole("button", { name: /New lead/i }).click();
  const followUp = page.locator('input[type="date"]').nth(1);
  await expect(followUp).toHaveAttribute("min", todayISO());
  await shot(page, "01-lead-form-min-date");
  await page.keyboard.press("Escape");

  // The lead-detail "Follow-ups" picker carries the same floor.
  const firstLead = page.locator('a[href^="/leads/"]').first();
  if (await firstLead.count()) {
    await firstLead.click();
    await page.waitForTimeout(1200);
    const fu = page.locator('input[type="date"]').first();
    if (await fu.count()) await expect(fu).toHaveAttribute("min", todayISO());
    await shot(page, "02-lead-detail-followup-min");
  }
  expect(errors).toEqual([]);
});

// Item 4 — the quotation price is read-only (it comes from the product ledger).
test("quotation line price is read-only, qty and discount stay editable", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "sales@ups4me.dev");

  // A quote is raised from a qualified lead, so go in through the leads list.
  await page.goto("/quotations/new");
  await page.waitForTimeout(1500);
  await expect(page.getByText(/Price \(excl\. GST\)/i)).toBeVisible({ timeout: 15_000 });
  // Exactly two numeric inputs per line (qty + discount) — never a price box.
  const numeric = page.locator('table input[type="number"]');
  await expect(numeric).toHaveCount(2);
  await shot(page, "03-quote-price-readonly");
  expect(errors).toEqual([]);
});

// Item 6 — a purchase order carries Edit + Cancel only while awaiting approval.
test("purchase order shows Edit + Cancel before approval and neither after", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "warehouse@ups4me.dev");

  await page.goto("/procurement");
  await page.waitForTimeout(1500);
  await shot(page, "04-procurement-list");

  const rows = page.locator('a[href^="/procurement/"]');
  const n = await rows.count();
  let sawRequested = false;
  let sawApproved = false;

  for (let i = 0; i < Math.min(n, 8); i++) {
    await page.goto("/procurement");
    await page.waitForTimeout(900);
    await rows.nth(i).click();
    await page.waitForTimeout(1300);
    const status = (await page.locator("body").innerText()).toLowerCase();

    if (!sawRequested && /\brequested\b/.test(status)) {
      sawRequested = true;
      await expect(page.getByRole("link", { name: /^Edit$/ })).toBeVisible({ timeout: 10_000 });
      await expect(page.getByRole("button", { name: /^Cancel$/ })).toBeVisible();
      await shot(page, "05-po-requested-edit-cancel");
      // The edit page loads and the vendor is locked (fixed at creation).
      await page.getByRole("link", { name: /^Edit$/ }).click();
      await page.waitForTimeout(1500);
      await expect(page.getByText(/the vendor is fixed once the order is raised/i)).toBeVisible();
      await expect(page.getByRole("button", { name: /Save changes/i })).toBeVisible();
      await shot(page, "06-po-edit-page");
    } else if (!sawApproved && /\b(approved|ordered|received)\b/.test(status)) {
      sawApproved = true;
      await expect(page.getByRole("link", { name: /^Edit$/ })).toHaveCount(0);
      await expect(page.getByRole("button", { name: /^Cancel$/ })).toHaveCount(0);
      await shot(page, "07-po-approved-frozen");
    }
    if (sawRequested && sawApproved) break;
  }
  expect(errors).toEqual([]);
});

// Item 5 — a discounted quotation is approvable by the HO Executive alone.
test("finance sees no Approve on a discounted quotation", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "finance@ups4me.dev");
  await page.goto("/quotations");
  await page.waitForTimeout(1500);

  const rows = page.locator('a[href^="/quotations/"]');
  const n = await rows.count();
  for (let i = 0; i < Math.min(n, 10); i++) {
    await page.goto("/quotations");
    await page.waitForTimeout(800);
    await rows.nth(i).click();
    await page.waitForTimeout(1200);
    const text = await page.locator("body").innerText();
    if (/submitted/i.test(text)) {
      // A submitted quote is by definition discounted (zero-discount auto-approves).
      await expect(page.getByRole("button", { name: /^Approve$/ })).toHaveCount(0);
      await expect(page.getByText(/Awaiting Head Office Executive approval/i)).toBeVisible();
      await shot(page, "08-finance-no-approve-on-discount");
      break;
    }
  }
  expect(errors).toEqual([]);
});

// Item 7 — a bad GSTIN/PAN explains the format instead of saying "invalid".
test("format errors name the rule and give an example", async ({ page }) => {
  const errors = trackErrors(page);
  await login(page, "sales@ups4me.dev");

  await page.goto("/customers");
  await page.getByRole("button", { name: /New customer/i }).first().click();
  const dialog = page.getByRole("dialog");
  await expect(dialog.getByText("New customer")).toBeVisible({ timeout: 10_000 });
  // Labels here are plain <Label> with no htmlFor, so target inputs directly:
  // Name is the dialog's first text box and GSTIN carries a format placeholder.
  await dialog.locator("input").first().fill("Format Check");
  await dialog.locator('input[placeholder="22AAAAA0000A1Z5"]').fill("22AAAA");
  await dialog.getByRole("button", { name: /^(Create|Save)/i }).last().click();
  await expect(page.getByText(/GSTIN must be 15 characters/i)).toBeVisible({ timeout: 10_000 });
  await expect(page.getByText(/22AAAAA0000A1Z5/)).toBeVisible();
  await shot(page, "09-gstin-message");
  expect(errors).toEqual([]);
});
