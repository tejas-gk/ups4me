# UPS4ME — Testing Guide

A complete, step-by-step walkthrough of the seven core business flows, on both the
**website** and the **mobile app**.

Every step tells you **which account to sign in with**, **where to do it**, **what to do**,
and **what you should see**. Work through the guide in order — each flow uses the
information created by the one before it.

---

# Part 1 — Setting up

You only do this once. It creates your company data (branch, catalogue, suppliers) and
the staff accounts you will use for the rest of the testing.

## 1.1 What you need

| | |
|---|---|
| **Website** | **https://erp.ups4me.com** — works in any browser on a laptop or desktop |
| **Mobile app** | Install the UPS4ME app (APK) that was shared with you, on an Android phone |
| **Master login** | Ask the administrator for the generated superadmin credentials (never commit them here) |

The master login is used **only for setup**. Once the staff accounts exist, you will sign
in as those staff members to test the actual work.

## 1.2 Sign in as the master account

1. Open **https://erp.ups4me.com** in your browser.
2. Enter the superadmin email/password supplied by the administrator, then **Sign in**.
3. You land on the Dashboard. On the left you will see the **Administration** menu —
   Users, Franchises, Product Types, Products, AMC Plans, Vendors, Notifications and
   Settings.

> The master account is a setup-and-configuration account. It manages company data and
> staff accounts, and does not take part in day-to-day sales or service work — that is
> what the staff accounts you are about to create are for.

## 1.3 Create a branch (Franchise)

Everything in the system belongs to a branch, so create this first.

1. Sidebar → **Franchises** → **New franchise**.
2. Fill in:
   - **Name** — e.g. `Chennai Central`
   - **Code** — a short code, e.g. `CHN`
   - **Contact Person**, **Phone**, **Email**, **Address** — anything sensible
3. **Save.** The branch now appears in the list.

## 1.4 Create product types

A product type is a *category* (UPS, Battery, Inverter…). It also decides what questions
sales asks a customer, so set this up before adding products.

1. Sidebar → **Product Types** → **New product type**.
2. Fill in:
   - **Name** — e.g. `UPS`
   - **Code prefix** — e.g. `UPS`
   - Turn **Quantity** on so sales can enter how many units a customer wants.
3. Add one or two **Requirement fields** — the questions sales will ask. For example:
   - `Capacity` — type **Number**
   - `Phase` — type **Dropdown**, with options `Single` and `Three`
4. **Save.**
5. Repeat for a second type, e.g. `Battery`.

## 1.5 Create products (the catalogue)

1. Sidebar → **Products** → **New product**.
2. Fill in:
   - **Code** — e.g. `UPS-3K`
   - **Name** — e.g. `UPS 3kVA Online`
   - **Product type** — pick `UPS`
   - **Price excl. GST (₹)** — e.g. `45000`
   - **GST %** — e.g. `18`
   - **Stock** — e.g. `0` (stock will arrive through the Procurement flow)
   - **UPS4ME warranty (months)** — e.g. `24`
3. **Save.**
4. Add **at least two more products** (for example a `UPS-6K` and a `BAT-100` battery) so
   you have a realistic catalogue to sell and dispatch.

## 1.6 Create suppliers (Vendors)

You need at least one supplier before you can raise a purchase order.

1. Sidebar → **Vendors** → **New vendor**.
2. Fill in **Name**, **Contact person**, **Phone**, **Email**, **Address**, and optionally
   **GSTIN** and **PAN**.
3. **Save.**

## 1.7 Create AMC plans

These are the annual maintenance packages your staff will sell.

1. Sidebar → **AMC Plans** → **New plan**.
2. Fill in **Name** (e.g. `Gold — 1 Year`), **Duration (months)** (e.g. `12`),
   **Visits included** (e.g. `4`) and **Cost (₹)** (e.g. `5000`).
3. **Save.**

## 1.8 Create the staff accounts

Now create one account per role. These are the logins you will use for the rest of the
guide.

For every account: sidebar → **Users** → **New user**, then fill in **Full name**,
**Email**, **Role**, **Franchise** (where asked) and a **Password**.

> **Set a password for every account** (for example `Test@12345`, minimum 8 characters).
> That way you can sign in immediately. If you leave it blank, the person has to set their
> own password from an email link first.

Create these eleven accounts:

| Full name | Email | Role | Franchise to choose |
|---|---|---|---|
| HO Executive | `hoexec@ups4.me` | HO Executive | *(none — head office)* |
| Finance | `finance@ups4.me` | Finance | **Head Office (all franchises)** |
| Warehouse Manager | `warehouse.manager@ups4.me` | Warehouse Manager | *(none — head office)* |
| Warehouse Executive | `warehouse.exec@ups4.me` | Warehouse Executive | *(none — head office)* |
| Franchise Manager | `franchise.manager@ups4.me` | Franchise Manager | your branch |
| Franchise Executive | `franchise.exec@ups4.me` | Franchise Executive | your branch |
| Logistics Executive | `logistics.exec@ups4.me` | Logistics Executive | your branch |
| Sales Executive | `sales@ups4.me` | Sales Executive | your branch |
| Service Manager | `service.manager@ups4.me` | Service Manager | your branch |
| Head Office Support | `support.ho@ups4.me` | Customer Support | **Head Office (all franchises)** |
| Branch Support | `support@ups4.me` | Customer Support | your branch |

Some roles (Head Office ones) do not ask for a branch at all. Finance and Customer Support
let you choose either a single branch **or** *Head Office (all franchises)* — the table
above tells you which to pick.

> The **Technician** account is created later, by the Service Manager, as part of the
> testing itself (Flow 5). You do not need to create it now.

## 1.9 How the system is organised

Two simple rules explain almost everything you will see:

1. **Managers plan and assign on the website. Executives do the physical work in the
   mobile app.** So a Warehouse Manager approves a purchase order and assigns someone to
   collect the stock; the Warehouse Executive then records the goods on their phone.
2. **Everyone only sees their own branch**, except Head Office roles, who see everything.

**Who uses what:**

| Role | Website | Mobile app | What they do |
|---|:--:|:--:|---|
| Master account | ✅ | — | Company setup and staff accounts |
| HO Executive | ✅ | — | Oversees all branches, approves purchases |
| Finance | ✅ | — | Approves purchases and quotations, handles billing |
| Warehouse Manager | ✅ | — | Raises purchase orders, prepares dispatches, assigns executives |
| Warehouse Executive | — | ✅ | Receives stock in, ships dispatches out |
| Franchise Manager | ✅ | — | Runs the branch, requests stock, assigns executives |
| Franchise Executive | — | ✅ | Manages branch stock, receives deliveries |
| Logistics Executive | — | ✅ | Delivers orders to customers |
| Sales Executive | ✅ | ✅ | Leads, quotations and orders |
| Service Manager | ✅ | ✅ | Installations, service jobs, technician team |
| Customer Support | ✅ | ✅ | Customer queries, service, cases and renewals |
| Technician | — | ✅ | Installation jobs and service visits |

## 1.10 How to read the steps

- **Where** tells you **Web** (the website) or **App** (the mobile app).
- **What you should see** is the result to check. A ✅ marks an especially important check.

---

# Part 2 — The testing flows

## Flow 1 — Procurement (buying stock into the warehouse)

**The story:** the Warehouse Manager raises a purchase order, Finance approves it, the
manager places it with the supplier and assigns a Warehouse Executive, who then physically
receives the goods and records them on their phone.

**The journey:** `Requested → Approved → Ordered → Received`

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 1.1 | Warehouse Manager | Web | **Procurement → New purchase order.** Choose your supplier, add a product line (e.g. `UPS-3K`, quantity 5) with a unit cost and GST %. Save. | The order is created as **Requested**, with its own order number |
| 1.2 | Finance | Web | Open **Procurement**, open that order, click **Approve** | It becomes **Approved** (HO Executive can approve too) |
| 1.3 | Warehouse Manager | Web | Open the order → **Order** (place it with the supplier) | It becomes **Ordered** |
| 1.4 | Warehouse Manager | Web | Look at the ordered purchase order | ✅ You see **Assign executive** — the manager does not record the goods themselves |
| 1.5 | Warehouse Manager | Web | Click **Assign executive**. Try **Auto-assign** (picks whoever is least busy), then reassign by choosing **Warehouse Executive** from the searchable list — each name shows how much work they currently have | The order shows who it is assigned to, and that person is notified |
| 1.6 | Warehouse Executive | App | Open the **Procurement** tab | Only the orders **assigned to you** and ready to be collected appear |
| 1.7 | Warehouse Executive | App | Open the order → **Obtain stock**. Enter serial numbers (or skip them to record the units as untagged), then add **1 label photo**, **2 product photos**, a signature, who delivered it, and a note | ✅ You are not asked who accepted the delivery — your own name is recorded automatically |
| 1.8 | Warehouse Executive | App | Submit | The order becomes **Received**, and the stock is now in the warehouse |
| 1.9 | Warehouse Manager | Web | Reopen the purchase order | It shows **Received**, with the photos, the signature, and **Accepted by: Warehouse Executive** |

**Also check**
- Signed in as the Warehouse Executive, a purchase order assigned to somebody else cannot be actioned by you.
- The Warehouse Manager cannot approve their own purchase order — approval belongs to Finance or the HO Executive.

---

## Flow 2 — Dispatch (sending stock from the warehouse to a branch)

**The story:** the branch asks for stock, the warehouse picks the exact units and locks
them, a Warehouse Executive ships them, and a Franchise Executive receives them.

**The journey:** `Requested → Approved → Dispatched → Received`

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 2.1 | Franchise Manager | Web | **Dispatch → request stock.** Add a product and a quantity | A dispatch is created as **Requested** |
| 2.2 | Warehouse Manager | Web | Open the dispatch → the **Products** section. Give every unit a serial number (type one in to label an unlabelled unit, or pick an existing one), then **Lock & approve dispatch** | It becomes **Approved** and those exact units are reserved. You also see how many unlabelled units are available in the warehouse |
| 2.3 | Warehouse Manager | Web | Look at the approved dispatch | ✅ You see **Assign executive** — shipping is done by the executive |
| 2.4 | Warehouse Manager | Web | **Assign executive** → auto-assign, or choose **Warehouse Executive** | The dispatch shows who will ship it |
| 2.5 | Warehouse Executive | App | Open the **Dispatch** tab | Only dispatches **assigned to you** and ready to ship appear |
| 2.6 | Warehouse Executive | App | Open it → **Edit picked units** | ✅ You can still swap which serial-numbered units are going, right up until you ship |
| 2.7 | Warehouse Executive | App | **Mark dispatched.** Enter the courier, transporter, transport number and expected date, and add **2 cargo photos** | It becomes **Dispatched** and the units show as in transit |
| 2.8 | Franchise Manager | Web | Open the dispatch → **Assign receiver** | ✅ You see the assign option — receiving is done by the branch executive |
| 2.9 | Franchise Manager | Web | Assign **Franchise Executive** (auto-assign also works) | The dispatch shows who will receive it |
| 2.10 | Franchise Executive | App | Open the **Dispatch** tab | The incoming shipment assigned to you appears |
| 2.11 | Franchise Executive | App | **Receive shipment.** Add **2 delivery photos**, a signature, who received it, and any damage notes | It becomes **Received** and the stock is now in the branch |
| 2.12 | Franchise Executive | App | Open the **Inventory** tab, find an unlabelled unit and **Tag** it with a serial number | The unit is now serial-numbered in branch stock |

**Also check**
- A Franchise Executive can receive stock but cannot request new stock — that is the Franchise Manager's job.

---

## Flow 3 — Leads (the sales pipeline)

**The story:** sales captures an enquiry, records what the customer needs, prepares a
quotation, gets it approved and wins the deal.

**The journey:** `New → Contacted → Requirement collected → Qualified → Quotation sent → Negotiation → Won`

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 3.1 | Sales Executive | Web or App | **Leads → New lead.** Enter a name and a phone number, choose a product type, and answer the requirement questions (e.g. Capacity). Save | The lead is created as **New**, with its own number, and is assigned to a sales person automatically |
| 3.2 | Sales Executive | Web or App | Start another new lead and type a phone number that **already belongs to an existing customer** | ✅ A warning appears — *"A customer with this number already exists"* — showing that customer, with **View customer** and **Proceed anyway** |
| 3.3 | Sales Executive | Web | Click **View customer** | You are taken straight to that customer's page |
| 3.4 | Sales Executive | Web | On your first lead, move it along: **Contacted → Requirement collected → Qualified** | Each step is accepted, and skipping steps out of order is refused with a clear message |
| 3.5 | Sales Executive | Web | From the qualified lead, **create a quotation**. Add product lines, quantities and prices (prices are entered **without GST**). Optionally add a discount | The quotation is created. With **no discount** it is approved automatically; **with a discount** it is submitted for approval |
| 3.6 | Finance | Web | If the quotation is waiting for approval: **Quotations** → open it → **Approve** | It becomes **Approved** |
| 3.7 | Sales Executive | Web | On a lead whose quotation is *not yet approved*, try to mark it **Won** | ✅ Refused — a deal can only be won once its quotation is approved |
| 3.8 | Sales Executive | Web | On the lead with the approved quotation → **Won** | The lead is marked **Won** |

---

## Flow 4 — Orders (from sale to delivery)

**The story:** the won quotation becomes an order, the exact units are allocated and
invoiced, payment is collected, a Logistics Executive delivers it, and the order is handed
to the service team.

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 4.1 | Sales Executive | Web | Open the approved quotation → **Convert to order** and confirm. Enter the billing and delivery address | The order is created with its own number |
| 4.2 | Sales Executive | Web | Open the order → the **Products** section → give **every** unit a serial number | Once the last unit is allocated, the order **locks** and the **invoice is generated automatically** |
| 4.3 | Sales Executive | Web | **Payments** → record a part payment, then the balance | The order moves to **Paid** once fully settled. Trying to mark it paid by hand is refused — payment must be recorded |
| 4.4 | Sales Executive | Web | In **Delivery**, click **Assign logistics executive** → auto-assign or choose **Logistics Executive** | The order shows who will deliver it, and they are notified |
| 4.5 | Logistics Executive | App | Open the **Orders** tab | Only the orders **assigned to you** appear |
| 4.6 | Logistics Executive | App | Open the order → **Set delivery details** (delivery method, courier, transport number) | Saved |
| 4.7 | Logistics Executive | App | **Mark dispatched** — add **2 cargo photos** and a signature | The order shows as dispatched |
| 4.8 | Logistics Executive | App | **Mark delivered** — add **2 delivery photos**, who received it, and any remarks | The order shows as **Delivered** and the customer is notified |
| 4.9 | Sales Executive | Web | Reopen the order | ✅ The delivery section is now just a record of what happened — the executive did the work, you follow its progress |
| 4.10 | Sales Executive | Web | **Transfer to service manager** → auto-assign or choose **Service Manager** | The order is handed over, and it becomes read-only for you |
| 4.11 | Service Manager | Web | **Orders** → the transferred order → **Schedule installation**: choose a date and a technician (**Auto-assign** picks the least busy one) | An installation job is created — this is used in Flow 5 |

**Also check**
- At step 4.7, add the cargo photos, close the screen **without** submitting, then open it again and add photos afresh — this works normally.

---

## Flow 5 — Technician (carrying out the installation)

**The journey:** `Assigned → Site verified → In progress → Report submitted → Completed`

Before you start, the Service Manager creates the technician account:

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 5.0a | Service Manager | App | Open the **Team** tab → **New technician**. Enter a name, `technician@ups4.me`, and a phone number → **Register technician** | The technician appears in your team list |
| 5.0b | Service Manager | Web | **Users** → find the new technician → set a password for them (e.g. `Test@12345`) | The technician can now sign in to the app |

Then carry out the job:

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 5.1 | Technician | App | Open the **Jobs** tab | Only **your own** jobs appear |
| 5.2 | Technician | App | Open the job → **Start** | The job moves to **In progress**. Pressing Start again is refused |
| 5.3 | Technician | App | Work through the **checklist** | Your progress is saved |
| 5.4 | Technician | App | Record the **readings** for each product, add installation photos and the customer's signature | All saved against the job |
| 5.5 | Technician | App | **Submit report**, then **Complete** | The job is **Completed** |
| 5.6 | Technician | App | On the completed job, open the **Warranty** section | A warranty is registered for each product, with its start and end dates |
| 5.7 | Technician | App | **Sell an AMC** — choose a plan, confirm the amount and mark it paid | The AMC contract is created and its invoice is generated |
| 5.8 | Service Manager | Web | **Installations** → open the job | The full report, checklist, photos and signature are all there to review |

---

## Flow 6 — Service requests (after-sales support)

**The journey:** `Open → Assigned → Inspection → Approval → In progress → Completed → Closed`

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 6.1 | Branch Support | Web or App | **Service Requests → New.** Choose the customer from Flow 4, set the type to *Repair* and describe the fault | Created as **Open**, with its own number |
| 6.2 | Branch Support | Web | **Assign** a technician (searchable, and shows how busy each one is) | It becomes **Assigned** and the technician is notified |
| 6.3 | Technician | App | Open the **Service** tab | The request appears in your list |
| 6.4 | Technician | App | Work through it: inspection → (if chargeable) the approval step → **In progress** | Each stage moves in order |
| 6.5 | Technician | App | Request a **spare part** | The request goes to the Service Manager for approval |
| 6.6 | Service Manager | Web or App | Approve the spare-part request | The job continues |
| 6.7 | Technician | App | Complete the visit: service report, photos and the customer's signature | It becomes **Completed** |
| 6.8 | Branch Support | Web | Record the customer's feedback and rating, then **Close** | It becomes **Closed** |
| 6.9 | Branch Support | Web | Open the request → **Proofs & acknowledgements** | The report, photos and signature all display |

---

## Flow 7 — Customer Support

Customer Support can **see** the whole sales picture but does not change it. They handle
service, customer cases, urgent escalations, and renewals.

### 7.1 What support can and cannot do

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 7.1.1 | Branch Support | Web | Open **Orders** and open any order | ✅ The full order opens — products, payments, delivery and summary all visible |
| 7.1.2 | Branch Support | Web | Look for buttons that change the order | There are none, apart from **Escalate** — support can see everything but not alter the sale |
| 7.1.3 | Branch Support | Web | Open **Customers** | You can view customers, but not add or edit them |
| 7.1.4 | Branch Support | Web | Look at the sidebar | You have Customers, Orders, Invoices, Sale Registry, Service Requests, **Support Cases**, Warranties and AMC |

### 7.2 Escalating an order

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 7.2.1 | Branch Support | Web | Open an order that is invoiced but not yet delivered → **Escalate**, and add a note explaining the problem | The order is marked **Escalated**, with your note |
| 7.2.2 | Service Manager (or whoever handles that order) | Web or App | Sign in | You are notified, and the order clearly shows it has been escalated |
| 7.2.3 | Service Manager | Web | **Resolve escalation** | The escalation mark clears |

### 7.3 Passing a case to a branch

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 7.3.1 | Head Office Support | Web | **Support Cases → New case.** Enter a subject, the details, the customer's name and phone, choose the branch, and optionally link an order | The case is created with its own number, marked **Open** |
| 7.3.2 | Head Office Support | Web | Assign it — try **Auto-assign**, then choose **Branch Support** directly | The case shows who it is with, and they are notified |
| 7.3.3 | Branch Support | App | Open the **Cases** tab | The case is waiting for you. Open it, move it to **In progress**, then **Resolve** it with a closing note |
| 7.3.4 | Branch Support | Web | Reopen the case | Your update and closing note are saved |

### 7.4 Selling an extended warranty

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 7.4.1 | Branch Support | Web | Open a customer who has warranties (from Flow 5) → **Warranties** tab → **Sell extended warranty** | A list of that customer's products appears |
| 7.4.2 | Branch Support | Web | Tick **several products**, and for each one enter the **extra months** and the **price**. Submit | A message confirms it has been sent to Finance for approval |
| 7.4.3 | Finance | Web | **Warranties → Approvals** | The request shows each product's extra months and price, and the total |
| 7.4.4 | Finance | Web | **Approve** (the amount is filled in for you; you can change it) | Each product's warranty is extended by its own number of months, and an invoice is raised |
| 7.4.5 | Sales Executive | Web | Repeat 7.4.1–7.4.2 | ✅ Sales can also sell extended warranties |

### 7.5 Selling an AMC

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 7.5.1 | Branch Support | Web | **AMC → New AMC**: choose the customer, the plan, the amount and the start date | The contract is created |
| 7.5.2 | Branch Support | Web | **Mark paid** | The AMC invoice is generated |

---

# Part 3 — Access and visibility checks

These confirm each person sees exactly what they should.

## 3.1 The master account

| # | Sign in as | Where | What you should see |
|---|---|---|---|
| 3.1.1 | Master account | Web | The sidebar shows the **Administration** menu — Users, Franchises, Product Types, Products, AMC Plans, Vendors, Notifications and Settings |
| 3.1.2 | Master account | Web | Day-to-day work areas such as Leads, Orders and Analytics are not shown — this account is for setup and configuration |

## 3.2 Managers creating their own team

| # | Sign in as | Where | What to do | What you should see |
|---|---|---|---|---|
| 3.2.1 | Warehouse Manager | Web | Open **Users** | You see your warehouse executives, and when adding someone the only role offered is **Warehouse Executive** |
| 3.2.2 | Franchise Manager | Web | **Users → New user** | You can add Sales Executive, Service Manager, Customer Support, Technician, Franchise Executive, Logistics Executive and Finance. Head office and warehouse roles are not offered, and the branch is fixed to your own |
| 3.2.3 | Service Manager | Web | Open **Users** | You see your technicians, and the only role you can add is **Technician** |
| 3.2.4 | Service Manager | App | **Team** tab → **New technician** | You can add a technician to your branch, and they appear in your team list straight away |
| 3.2.5 | Sales Executive | Web | Look at the sidebar | There is no Users option — sales does not manage accounts |

## 3.3 Head office sees every branch

| # | Sign in as | Where | What you should see |
|---|---|---|---|
| 3.3.1 | Head Office Support | Web | In Orders, Invoices, Customers and Service Requests, every row shows a label naming the branch it belongs to |
| 3.3.2 | Branch Support | Web | The same lists show only your own branch's records |

## 3.4 Reporting

| # | Sign in as | Where | What you should see |
|---|---|---|---|
| 3.4.1 | HO Executive | Web | **Analytics** shows both the financial picture (revenue, collections, outstanding, GST) and the operational one (lead funnel, conversion, open service jobs, pending installations, team and branch performance) |
| 3.4.2 | Franchise Manager | Web | Analytics shows the same view, limited to your own branch |

## 3.5 The warehouse dashboard

| # | Sign in as | Where | What you should see |
|---|---|---|---|
| 3.5.1 | Warehouse Manager | Web | The dashboard lists what needs action — purchase orders to approve, to place, and waiting to be collected; dispatches to assign; and shipments in transit — plus a low-stock count |

## 3.6 Stock visibility when dispatching

| # | Sign in as | Where | What you should see |
|---|---|---|---|
| 3.6.1 | Warehouse Manager | Web | When creating a dispatch, each product shows how many units are in the warehouse, and asking for more than that shows a warning |

## 3.7 Who uses the app

| # | Sign in as | Where | What you should see |
|---|---|---|---|
| 3.7.1 | Finance, HO Executive, Warehouse Manager or Franchise Manager | App | These are website roles — the app shows a short message pointing you to the website |
| 3.7.2 | Warehouse Executive, Franchise Executive, Logistics Executive, Technician, Sales, Service Manager, Customer Support | App | Each sees their own set of tabs for the work they do |
