# UPS4ME — End-to-End Testing Guide

> A step-by-step guide for a tester to exercise the whole UPS4ME platform on the
> **live (production) environment** using the Android app. No technical background needed —
> just follow each scenario top to bottom.
>
> App build points at: **https://erpapi.ups4me.com** (production).
> Web admin panel: **https://erp.ups4me.com**

---

## 0. What UPS4ME is (30-second orientation)

UPS4ME sells, installs, and services UPS (battery backup) systems through a **head office**
and a network of **franchises**. The business flows in a line:

**Lead → Quotation → Order → Invoice → Dispatch/Delivery → Installation → Warranty → AMC → Service**

There are two apps:
- **Mobile app (what you test most)** = the actual day-to-day operation (sales, installs, service, AMC, warranty, tasks).
- **Web admin panel** = head-office control only (creating users, franchises, notification settings). You'll use it once, to create the test accounts.

Everything is separated by **franchise**: head-office staff see all franchises; franchise staff see only their own.

---

## 1. Install the app

1. On an **Android** phone, copy over `ups4me-tester-<date>.apk`.
2. Open it. Android will warn about "unknown sources" → allow install for this app.
3. Open **UPS4ME**. You should see the login screen. (If it can't connect, check the phone has internet.)

> iOS is not covered by this build. Use an Android device.

---

## 2. Create the test accounts (done once, by the admin, on the web panel)

All accounts are created from the **web admin panel**, not the app.

1. Go to **https://erp.ups4me.com** and log in as the **super-admin** (the admin
   email/password set up for production).
2. **Create a franchise first** (franchise staff can't exist without one):
   - Left menu → **Franchises** → **Add franchise** → give it a name (e.g. "Test Franchise") and save.
3. **Create one user per role** (menu → **Users** → **New user**). For each, fill name + email,
   pick the **Role**, pick the **Franchise** (for franchise roles), and **type a password**
   (min 8 chars). Leaving the password blank emails a set-password link instead — for testing,
   **set a password directly** so the account works immediately.

Create these 8 accounts (all can share one franchise so they work together):

| # | Role | Franchise? | What they test |
|---|---|---|---|
| 1 | **Admin** | (head office) | Everything / oversight / reports / user mgmt. *(the super-admin already is one)* |
| 2 | **HO Executive** | (head office) | Cross-franchise funnel + reports |
| 3 | **Finance** | (head office) | Invoices, AMC view, reports |
| 4 | **Warehouse** | (head office) | Procurement, inventory, warranties |
| 5 | **Franchisee** | Test Franchise | The full franchise lifecycle (leads→order→invoice→dispatch→install) |
| 6 | **Sales Executive** | Test Franchise | Leads + quotations |
| 7 | **Customer Support** | Test Franchise | Service tickets, tasks, AMC, follow-ups |
| 8 | **Technician** | Test Franchise | Installation jobs, photos, signature, warranty |

**Minimum set** if you're short on time: Admin, **Franchisee**, **Technician**, **Customer Support**.
The franchisee can do almost the entire franchise lifecycle alone.

> Tip: use real-looking emails you control if you also want to test the "set password by email" flow;
> otherwise just set passwords directly.

---

## 3. Before you start — a note on reminders

Some features (follow-up reminders, warranty-expiry reminders, AMC renewal reminders) run on a
**daily schedule (around 9 AM IST)**, so their notifications appear the next morning, not instantly.
Where a scenario depends on this, it's called out. Everything else happens immediately.

---

## 4. Test scenarios

Do these roughly in order — later scenarios use data created in earlier ones. For each step,
the **✅ Expected** line tells you what "working" looks like.

### Scenario A — Login & dashboard (every account)
1. Log in with each account you created.
   - ✅ Expected: login succeeds; the bottom tabs and dashboard differ by role (e.g. Technician
     has **Jobs**; Sales has **Leads**; Support has **Service** + **Tasks**).
2. Open the **Alerts** (bell) tab and the **Profile** tab.
   - ✅ Expected: both open; Profile shows your name/role and a light/dark theme toggle.

### Scenario B — Lead → Quotation (log in as **Sales Executive** or **Franchisee**)
1. **Leads** tab → **New lead** → fill customer name, phone, source, application type, capacity (kVA),
   and optionally a **Next follow-up** date → Create.
   - ✅ Expected: lead appears with a code like `LD-00001` and is **auto-assigned to an owner**.
   - ✅ If capacity ≥ 10 kVA, it routes to a head-office executive instead of a franchise exec.
2. Open the lead → **Set / reschedule follow-up** to a **past date** → save.
   - ✅ Expected: a red **"Follow-up due"** tag shows on the lead; the **Due** filter on the Leads
     list includes it. *(A reminder notification arrives on the next daily run.)*
3. In the lead → **New quotation** → add a product line (you'll see **live stock** "N in stock";
   entering a qty above stock shows a soft amber warning) → set a **Delivery commitment** date → save.
   - ✅ Expected: quotation created with totals (`QT-00001`).
4. Quotation → **Submit for approval**.
   - ✅ Expected: status becomes **Submitted**.

### Scenario C — Approve, revise, convert (log in as **Franchisee**)
1. Open the submitted quotation → **Approve**.
   - ✅ Expected: status **Approved**.
2. Open it again → **Request change (needs re-approval)** → edit a line, give a reason → save.
   - ✅ Expected: status drops back to **Submitted** with a **deviation** flag; it must be re-approved
     before it can become an order. Check **Revision history (N)** shows the change.
3. Re-approve it → **Convert to order**.
   - ✅ Expected: you land on the **Order** screen (`ORD-00001`).

> To return to an order later, use the **Orders** card on your dashboard → it opens the **Orders list**
> (all orders you can see, with filter chips: All / To dispatch / To install / Unpaid / Delivered) →
> tap any order to reopen it. Head-office roles (Admin/HO Executive) see orders across all franchises.

### Scenario D — Packing, dispatch & delivery (on the Order screen, as **Franchisee**)
1. **Packing & dispatch** card → **Add packing & dispatch** → toggle *Packed*, enter transport name,
   tracking/vehicle no, expected delivery date → save.
   - ✅ Expected: values show on the card; note the **unboxing-video claim policy** banner.
2. Dispatch card → **Mark dispatched** → **Mark in transit** → **Mark delivered**.
   - ✅ Expected: status advances each step; dispatch date and delivered date are stamped automatically.
3. **Delivery confirmation** card → **Record delivery confirmation** → enter received-by,
   any damage/shortage, customer remarks → save.
   - ✅ Expected: details saved and shown.

### Scenario E — Invoice & auto-handover (on the Order screen, as **Franchisee** or **Finance**)
1. **Invoice** card → **Generate GST invoice**.
   - ✅ Expected: an invoice is created; **View PDF** opens a proper GST tax-invoice PDF (CGST/SGST or IGST).
2. Log in as **Customer Support** → **Tasks** tab.
   - ✅ Expected: a **handover** task was auto-created ("Post-billing handover — ORD-…") assigned to
     Customer Support. Open it → **View related order** deep-links back to the order.
3. As **Finance**, open the **Invoices** tab → open the invoice → mark it **Paid**.
   - ✅ Expected: invoice becomes Paid and the order's payment status follows.

### Scenario F — Schedule & run an installation (Franchisee schedules; **Technician** executes)
1. As **Franchisee**, on the Order → **Schedule installation** → pick the technician + a slot → save.
   - ✅ Expected: installation is scheduled and linked to the order.
2. Log in as **Technician** → **Jobs** tab → open the job.
3. Run the **Checklist** (site-readiness items) → mark them.
4. Open the **Report** → fill voltages/load/backup, add **serial numbers**
   (UPS4ME-brand products require the UPS4ME serial), then at the bottom:
   - **Add site photos** (camera or gallery).
   - **Customer signature** → sign on the pad → save.
   - ✅ Expected: photos appear as thumbnails; signature saves. Submit the report.
5. **Mark completed**.
   - ✅ Expected: the job completes and a **warranty is auto-created**; two **follow-up tasks** are
     auto-scheduled (courtesy call +3 days, health-check +40 days — visible under Customer Support → Tasks).

### Scenario G — Warranty (as **Technician**, **Franchisee**, or **Warehouse**)
1. Dashboard → **Warranties** card → open the warranty from the completed job.
   - ✅ Expected: shows start/end dates and coverage.
2. **Certificate** → opens a warranty certificate **PDF**.
3. Set **On-site / Off-site** classification.
4. **Extend** → add paid extended months.
   - ✅ Expected: end date and total months update. *(Expiry reminders fire on the daily schedule.)*

### Scenario H — AMC contracts (as **Customer Support**, **Sales**, or **Franchisee**)
1. Dashboard → **AMC contracts** card → **New AMC** → pick a customer, plan
   (Standard / Comprehensive / **3-Year**), amount → save.
   - ✅ Expected: contract created (`AMC-00001`) with the right number of included visits.
2. Open it → **Log a visit** (add a preventive-maintenance visit).
   - ✅ Expected: visit appears in the service history; "visits used" increases.
3. **Renew** → enter the new amount → confirm.
   - ✅ Expected: a new contract term is created; the old one shows as **Renewed**.
4. Create another AMC → **Cancel** it → try **Renew** on the cancelled one.
   - ✅ Expected: renewing a cancelled contract is **blocked** with a clear message.
     *(Requires the latest backend deploy; if renew still succeeds on a cancelled contract, the
     server hasn't been updated yet.)*
   *(Renewal-due reminders fire on the daily schedule.)*

### Scenario I — Service tickets + customer feedback (as **Customer Support**, tech visit by **Technician**)
1. As **Customer Support** → **Service** tab → **New request** → pick the customer, type, complaint → save.
2. **Assign technician** + a visit slot.
3. As **Technician** → **Service** → open the ticket → walk it through
   **Begin inspection → record findings → start repair → record work & charges → Mark completed**.
4. On the completed ticket → **Record customer feedback** → give a **star rating**, comments, and a
   **next follow-up** date → save.
   - ✅ Expected: the feedback card shows the stars/comments; the follow-up date is saved
     (a reminder fires on the daily schedule).

### Scenario J — Workflow tasks (as **Customer Support**; also **Admin/Franchisee**)
1. **Tasks** tab (Support) or dashboard **My tasks** card (other roles).
2. Filter chips: **Mine / Open / Overdue / All**.
3. **New task** → title, type, department, due date → create.
4. Open a pool (unassigned) task → **Assign to me** → **Start** → **Mark complete**.
   - ✅ Expected: status transitions work; a task with a past due date shows **Overdue**.

### Scenario K — Reports & dashboards (as **Admin**, **HO Executive**, **Finance**, **Franchisee**)
1. **Reports** tab.
   - ✅ Expected: KPI tiles (revenue, GST, orders, pending quotes, pending installs, active warranties,
     avg rating, lead conversion) + charts (revenue by month, lead funnel, lead sources, service/
     install/quotation/invoice/warranty breakdowns) + **Executive performance** table, and (head-office
     only) **Franchise performance** + revenue-by-franchise.
2. Check each role's **dashboard** shows relevant counts and the quick cards (My tasks / AMC / Warranties / Follow-ups).

### Scenario L — Procurement & inventory (as **Warehouse**, approvals by **Finance/Admin**)
1. As **Warehouse** → **Procurement** → raise a purchase order → **Inventory** shows stock.
2. As **Finance/Admin** → approve the PO; **Warehouse** marks it received.
   - ✅ Expected: receiving increases stock (which then shows as "in stock" during quotation in Scenario B).

### Scenario M — Notifications (any role)
- After actions above (lead assigned, order created, invoice generated, task assigned, service completed),
  open the **Alerts** (bell) tab.
  - ✅ Expected: relevant in-app notifications appear; the unread count updates.

---

## 5. What to write down for each issue

For anything that doesn't match the ✅ Expected line, note:
1. **Which account/role** you were logged in as.
2. **Which screen** and the **exact steps** to reproduce.
3. **What happened** vs **what you expected** (a screenshot helps a lot).
4. Whether it happened **every time** or just once.

---

## 6. Known limitations (not bugs — don't report these)

- **Order approval**: approval happens at the **quotation** stage (submit → approve → convert).
  There is no separate per-order approval step, and the credit-sale "credit approval" gate from the
  spec is not built yet — a credit order is created directly on conversion.
- **WhatsApp isn't integrated yet**: invoices/warranty certificates are **not** auto-sent over
  WhatsApp/email; you open/share the PDF manually.
- **GPS capture, territory management, disaster/bulk broadcast, cloud backup** are not built yet.
- **Reminder notifications are daily** (≈9 AM IST), not instant.
- Photos/signature are stored in the system (no separate gallery export).
</content>
