# Instructions

- Following Playwright test failed.
- Explain why, be concise, respect Playwright best practices.
- Provide a snippet of code with the fix, if possible.

# Test info

- Name: batch13.spec.ts >> format errors name the rule and give an example
- Location: e2e/batch13.spec.ts:138:5

# Error details

```
Error: expect(locator).toBeVisible() failed

Locator: getByText(/22AAAAA0000A1Z5/)
Expected: visible
Error: strict mode violation: getByText(/22AAAAA0000A1Z5/) resolved to 2 elements:
    1) <td data-slot="table-cell" class="px-4 [&:has([role=checkbox])]:pr-0 py-3.5 align-middle">22AAAAA0000A1Z5</td> aka getByText('22AAAAA0000A1Z5', { exact: true })
    2) <p class="text-xs font-medium text-destructive">GSTIN must be 15 characters — 2-digit state code,…</p> aka getByText('GSTIN must be 15 characters')

Call log:
  - Expect "toBeVisible" with timeout 5000ms
  - waiting for getByText(/22AAAAA0000A1Z5/)

```

# Page snapshot

```yaml
- generic:
  - generic:
    - complementary:
      - generic:
        - navigation:
          - generic:
            - paragraph: Overview
            - list:
              - listitem:
                - link:
                  - /url: /
                  - text: Dashboard
          - generic:
            - paragraph: Sales
            - list:
              - listitem:
                - link:
                  - /url: /leads
                  - text: Leads
              - listitem:
                - link:
                  - /url: /quotations
                  - text: Quotations
              - listitem:
                - link:
                  - /url: /customers
                  - text: Customers
              - listitem:
                - link:
                  - /url: /orders
                  - text: Orders
              - listitem:
                - link:
                  - /url: /invoices
                  - text: Invoices
              - listitem:
                - link:
                  - /url: /sale-registry
                  - text: Sale Registry
          - generic:
            - paragraph: Service
            - list:
              - listitem:
                - link:
                  - /url: /amc
                  - text: AMC
          - generic:
            - paragraph: Account
            - list:
              - listitem:
                - link:
                  - /url: /profile
                  - text: Profile & Settings
    - generic:
      - banner:
        - heading [level=1]: Customers
        - generic:
          - button
          - button:
            - generic: 9+
          - button:
            - generic: DE
      - main:
        - generic:
          - generic:
            - generic:
              - heading [level=2]: Customers
              - paragraph: Accounts with their orders, invoices, warranties and AMCs.
            - generic:
              - button: New customer
          - generic:
            - generic:
              - generic:
                - textbox:
                  - /placeholder: Search customers by code, name, phone or email
            - generic:
              - generic:
                - generic:
                  - table:
                    - rowgroup:
                      - row:
                        - columnheader: Code
                        - columnheader: Customer
                        - columnheader: Phone
                        - columnheader: GSTIN
                        - columnheader: State
                        - columnheader: Since
                    - rowgroup:
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: AutoSerial Cust
                            - paragraph: testcust@example.com
                        - cell: "9876543210"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E API Cust
                            - paragraph: —
                        - cell: "9001110000"
                        - cell: —
                        - cell: —
                        - cell: 28 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Low
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Low
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Low
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Low
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Web 1787909044130
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 28 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Web 1787909067561
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 28 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Web 1787909236698
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 28 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: E2E Web 1787909381578
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 28 Aug 2026
                      - row:
                        - cell: DEMO-CS-00002
                        - cell:
                          - generic:
                            - paragraph: E2E Web 1788603596956
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 5 Sept 2026
                      - row:
                        - cell: DEMO-CS-00004
                        - cell:
                          - generic:
                            - paragraph: E2E Web 1791017218679
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 3 Oct 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: Existing Cust
                            - paragraph: cust@x.com
                        - cell: "9001112223"
                        - cell: 29ABCDE1234F1Z5
                        - cell: Karnataka
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: Existing Cust
                            - paragraph: cust@x.com
                        - cell: "9001112223"
                        - cell: 29ABCDE1234F1Z5
                        - cell: Karnataka
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: FreeExt
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: LC Customer
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: LC Customer
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: DEMO-CS-00001
                        - cell:
                          - generic:
                            - paragraph: Smoke Cust
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 31 Aug 2026
                      - row:
                        - cell: DEMO-CS-00003
                        - cell:
                          - generic:
                            - paragraph: Smoke GST OK
                            - paragraph: —
                        - cell: —
                        - cell: 22AAAAA0000A1Z5
                        - cell: —
                        - cell: 3 Oct 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SpD Cust
                            - paragraph: —
                        - cell: "9008007003"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SpD Cust
                            - paragraph: —
                        - cell: "9008007003"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcC Cust
                            - paragraph: —
                        - cell: "9008007002"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcC Cust
                            - paragraph: —
                        - cell: "9008007002"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcE Auto
                            - paragraph: —
                        - cell: "9000000000"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcE Auto
                            - paragraph: —
                        - cell: "9000000000"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcE Override
                            - paragraph: —
                        - cell: "9000000000"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcE Override
                            - paragraph: —
                        - cell: "9000000000"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcTest Cust
                            - paragraph: —
                        - cell: "9008007001"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: SvcTest Cust
                            - paragraph: —
                        - cell: "9008007001"
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: TechFlow
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: TechFlow
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 18 Aug 2026
                      - row:
                        - cell: —
                        - cell:
                          - generic:
                            - paragraph: TechFlow
                            - paragraph: —
                        - cell: —
                        - cell: —
                        - cell: —
                        - cell: 19 Aug 2026
              - generic: 1–32 of 32
  - region "Notifications alt+T"
  - alert
  - dialog [ref=f1e2]:
    - generic [ref=f1e3]:
      - heading "New customer" [level=2] [ref=f1e4]
      - paragraph [ref=f1e5]: Contact, addresses and tax details.
    - generic [ref=f1e6]:
      - generic [ref=f1e7]:
        - generic [ref=f1e8]: Name
        - textbox "Customer name" [ref=f1e9]: Format Check
      - generic [ref=f1e10]:
        - generic [ref=f1e11]: Phone
        - textbox "10-digit mobile" [ref=f1e12]
      - generic [ref=f1e13]:
        - generic [ref=f1e14]: Email
        - textbox "name@example.com" [ref=f1e15]
      - generic [ref=f1e16]:
        - generic [ref=f1e17]: Site address
        - textbox [ref=f1e18]
      - generic [ref=f1e19]:
        - generic [ref=f1e20]: Billing address
        - textbox [ref=f1e21]
      - generic [ref=f1e22]:
        - generic [ref=f1e23]: GSTIN
        - textbox "22AAAAA0000A1Z5" [invalid] [ref=f1e24]: 22AAAA
        - paragraph [ref=f1e25]: "GSTIN must be 15 characters — 2-digit state code, 5 letters, 4 digits, 1 letter, 1 letter or digit, 'Z', then 1 letter or digit. Example: 22AAAAA0000A1Z5"
      - generic [ref=f1e26]:
        - generic [ref=f1e27]:
          - generic [ref=f1e28]: State
          - textbox [ref=f1e29]
        - generic [ref=f1e30]:
          - generic [ref=f1e31]: Code
          - textbox [ref=f1e32]
      - generic [ref=f1e33]:
        - generic [ref=f1e34]: Notes
        - textbox [ref=f1e35]
    - generic [ref=f1e36]:
      - button "Cancel" [ref=f1e37]
      - button "Create customer" [active] [ref=f1e38]
    - button "Close" [ref=f1e39]
```

# Test source

```ts
  52  | // Item 4 — the quotation price is read-only (it comes from the product ledger).
  53  | test("quotation line price is read-only, qty and discount stay editable", async ({ page }) => {
  54  |   const errors = trackErrors(page);
  55  |   await login(page, "sales@ups4me.dev");
  56  | 
  57  |   // A quote is raised from a qualified lead, so go in through the leads list.
  58  |   await page.goto("/quotations/new");
  59  |   await page.waitForTimeout(1500);
  60  |   await expect(page.getByText(/Price \(excl\. GST\)/i)).toBeVisible({ timeout: 15_000 });
  61  |   // Exactly two numeric inputs per line (qty + discount) — never a price box.
  62  |   const numeric = page.locator('table input[type="number"]');
  63  |   await expect(numeric).toHaveCount(2);
  64  |   await shot(page, "03-quote-price-readonly");
  65  |   expect(errors).toEqual([]);
  66  | });
  67  | 
  68  | // Item 6 — a purchase order carries Edit + Cancel only while awaiting approval.
  69  | test("purchase order shows Edit + Cancel before approval and neither after", async ({ page }) => {
  70  |   const errors = trackErrors(page);
  71  |   await login(page, "warehouse@ups4me.dev");
  72  | 
  73  |   await page.goto("/procurement");
  74  |   await page.waitForTimeout(1500);
  75  |   await shot(page, "04-procurement-list");
  76  | 
  77  |   const rows = page.locator('a[href^="/procurement/"]');
  78  |   const n = await rows.count();
  79  |   let sawRequested = false;
  80  |   let sawApproved = false;
  81  | 
  82  |   for (let i = 0; i < Math.min(n, 8); i++) {
  83  |     await page.goto("/procurement");
  84  |     await page.waitForTimeout(900);
  85  |     await rows.nth(i).click();
  86  |     await page.waitForTimeout(1300);
  87  |     const status = (await page.locator("body").innerText()).toLowerCase();
  88  | 
  89  |     if (!sawRequested && /\brequested\b/.test(status)) {
  90  |       sawRequested = true;
  91  |       await expect(page.getByRole("link", { name: /^Edit$/ })).toBeVisible({ timeout: 10_000 });
  92  |       await expect(page.getByRole("button", { name: /^Cancel$/ })).toBeVisible();
  93  |       await shot(page, "05-po-requested-edit-cancel");
  94  |       // The edit page loads and the vendor is locked (fixed at creation).
  95  |       await page.getByRole("link", { name: /^Edit$/ }).click();
  96  |       await page.waitForTimeout(1500);
  97  |       await expect(page.getByText(/the vendor is fixed once the order is raised/i)).toBeVisible();
  98  |       await expect(page.getByRole("button", { name: /Save changes/i })).toBeVisible();
  99  |       await shot(page, "06-po-edit-page");
  100 |     } else if (!sawApproved && /\b(approved|ordered|received)\b/.test(status)) {
  101 |       sawApproved = true;
  102 |       await expect(page.getByRole("link", { name: /^Edit$/ })).toHaveCount(0);
  103 |       await expect(page.getByRole("button", { name: /^Cancel$/ })).toHaveCount(0);
  104 |       await shot(page, "07-po-approved-frozen");
  105 |     }
  106 |     if (sawRequested && sawApproved) break;
  107 |   }
  108 |   expect(errors).toEqual([]);
  109 | });
  110 | 
  111 | // Item 5 — a discounted quotation is approvable by the HO Executive alone.
  112 | test("finance sees no Approve on a discounted quotation", async ({ page }) => {
  113 |   const errors = trackErrors(page);
  114 |   await login(page, "finance@ups4me.dev");
  115 |   await page.goto("/quotations");
  116 |   await page.waitForTimeout(1500);
  117 | 
  118 |   const rows = page.locator('a[href^="/quotations/"]');
  119 |   const n = await rows.count();
  120 |   for (let i = 0; i < Math.min(n, 10); i++) {
  121 |     await page.goto("/quotations");
  122 |     await page.waitForTimeout(800);
  123 |     await rows.nth(i).click();
  124 |     await page.waitForTimeout(1200);
  125 |     const text = await page.locator("body").innerText();
  126 |     if (/submitted/i.test(text)) {
  127 |       // A submitted quote is by definition discounted (zero-discount auto-approves).
  128 |       await expect(page.getByRole("button", { name: /^Approve$/ })).toHaveCount(0);
  129 |       await expect(page.getByText(/Awaiting Head Office Executive approval/i)).toBeVisible();
  130 |       await shot(page, "08-finance-no-approve-on-discount");
  131 |       break;
  132 |     }
  133 |   }
  134 |   expect(errors).toEqual([]);
  135 | });
  136 | 
  137 | // Item 7 — a bad GSTIN/PAN explains the format instead of saying "invalid".
  138 | test("format errors name the rule and give an example", async ({ page }) => {
  139 |   const errors = trackErrors(page);
  140 |   await login(page, "sales@ups4me.dev");
  141 | 
  142 |   await page.goto("/customers");
  143 |   await page.getByRole("button", { name: /New customer/i }).first().click();
  144 |   const dialog = page.getByRole("dialog");
  145 |   await expect(dialog.getByText("New customer")).toBeVisible({ timeout: 10_000 });
  146 |   // Labels here are plain <Label> with no htmlFor, so target inputs directly:
  147 |   // Name is the dialog's first text box and GSTIN carries a format placeholder.
  148 |   await dialog.locator("input").first().fill("Format Check");
  149 |   await dialog.locator('input[placeholder="22AAAAA0000A1Z5"]').fill("22AAAA");
  150 |   await dialog.getByRole("button", { name: /^(Create|Save)/i }).last().click();
  151 |   await expect(page.getByText(/GSTIN must be 15 characters/i)).toBeVisible({ timeout: 10_000 });
> 152 |   await expect(page.getByText(/22AAAAA0000A1Z5/)).toBeVisible();
      |                                                   ^ Error: expect(locator).toBeVisible() failed
  153 |   await shot(page, "09-gstin-message");
  154 |   expect(errors).toEqual([]);
  155 | });
  156 | 
```