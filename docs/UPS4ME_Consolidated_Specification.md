# UPS4ME — Consolidated Platform Specification

> **A single, unified reference** that combines all four UPS4ME source documents — the CRM requirements, the end-to-end business process flow, the ERP data model and internal operations flows, and the application page/screen build proposal — into one traceable master specification. Every point from every source is represented here.

---

## About This Document

This document merges four separate source documents into one. Rather than pasting them end-to-end, it is organised by **lifecycle module** (the way the platform actually works), and inside each module it weaves together what each source says about that module: the *requirement* (the "what"), the *business process* (the "how, operationally"), the *ERP flow* (the "how, internally"), and the *application screen* (the "how, in software").

### Source documents

| # | Source | Author / Origin | Date | What it contributes | Short tag used below |
|---|--------|-----------------|------|---------------------|----------------------|
| A | **ERP Detail** | Internal (SNSKAR / UPS4ME) | 16 Jul 2026 | Master-data model + internal ERP process-flow diagrams (procurement, warehouse, enquiry, quotation, ordering, order processing, installation) | `ERP` |
| B | **UPS4ME Inquiry to Installation Process Flow** ("End-to-End Customer Handling & Support Process") | Krishnaraja Bare (SNSKAR) | 26 May 2026 | The end-to-end customer journey, the 13 process **Notes**, operational checklists, feedback point-lists, and hard-copy report formats | `PROC` |
| C | **UPS4ME Proposal — PXLSGRDS-2026-001** ("CRM — Application Page Structure") | Pixels & Grids | 15 Jun 2026 | The build spec: 22 application screens, the Order Detail's 9 tabs, the technician mobile app, tech stack, commercials, deliverables | `APP` |
| D | **UPS4ME_CRM_Requirements** ("Main CRM/App Requirements") | Internal (UPS4ME) | — | The 17 requirement categories (the master "what") | `REQ` |

### How to read the source tags

Throughout this document, each block is tagged with where it comes from, e.g.:

> _Source: `PROC` Note 01 · `APP` §2 · `REQ` §1_

Internal cross-references use links like [Installation](#8-installation) so related material is one click away.

### Companies involved

- **UPS4ME** — the brand / client. A franchise-based business selling, installing, and servicing UPS systems and batteries across India (GST-registered, multi-location).
- **SNSKAR** — *"Sign of Experience, Excellence, Reliability"* — authored the internal process/ERP documents.
- **Pixels & Grids** — the software vendor that produced the application proposal and will build the platform.

---

## Master Table of Contents

**Front matter**
- [Program Overview](#program-overview)
- [Platform Architecture, Tech Stack & Commercials](#platform-architecture-tech-stack--commercials)
- [The End-to-End Journey (at a glance)](#the-end-to-end-journey-at-a-glance)

**Foundations**
- [0. Master Data Model](#0-master-data-model)

**Lifecycle modules** — numbered in platform-lifecycle order:

1. [Inquiry & Lead Management](#1-inquiry--lead-management)
2. [Quotation & Sales](#2-quotation--sales)
3. [Order Management](#3-order-management)
4. [Payment & Invoicing](#4-payment--invoicing)
5. [Product Allocation & Serial Tracking](#5-product-allocation--serial-tracking)
6. [Packing, Dispatch & Delivery](#6-packing-dispatch--delivery)
7. [Installation](#7-installation)
8. [Warranty](#8-warranty)
9. [AMC (Annual Maintenance Contracts)](#9-amc-annual-maintenance-contracts)
10. [Post-Installation Follow-up](#10-post-installation-follow-up)
11. [Service / Customer Support](#11-service--customer-support)
12. [Procurement](#12-procurement)
13. [Warehouse & Inventory](#13-warehouse--inventory)
14. [Communication & Broadcast Automation](#14-communication--broadcast-automation)
15. [Franchise Management](#15-franchise-management)
16. [Team & Role-Based Access Control](#16-team--role-based-access-control)
17. [Dashboard & Reports](#17-dashboard--reports)
18. [Settings, Masters & Integrations](#18-settings-masters--integrations)
19. [Technician Mobile App](#19-technician-mobile-app)

**Cross-cutting references**
- [A. Complete Screen Map (all 22 screens + tabs)](#a-complete-screen-map)
- [B. Notes Index (all process & app notes)](#b-notes-index)
- [C. Consolidated Status Catalogue (state machines)](#c-consolidated-status-catalogue)
- [D. Automated Communications Matrix](#d-automated-communications-matrix)
- [E. Requirements → Module Traceability (all 17 REQ categories)](#e-requirements--module-traceability)
- [F. Open Items & Decisions To Confirm](#f-open-items--decisions-to-confirm)
- [G. Glossary](#g-glossary)

---

## Program Overview

UPS4ME is a **franchise-based UPS & battery business** that needs a combined **CRM + ERP platform** to run its entire operation — from the first customer inquiry, through quotation, order, billing, dispatch, installation, warranty registration, AMC, and long-term after-sales service — with automation for GST invoicing, WhatsApp/Email communication, and multi-location inventory.

The platform spans two audiences:

- **Back-office / admin (web):** Head Office and franchise staff managing leads, quotations, orders, invoices, procurement, warehouse, reports, and configuration. _(Built as an optional **Next.js** web admin panel — `APP` tech stack.)_
- **Field operations (mobile):** Sales executives, customer care, and especially **technicians** doing on-site installation and service. _(Built as a **Flutter** Android & iOS app — `APP` tech stack.)_

A defining architectural decision from the build proposal: **related steps are grouped into a single screen with tabs rather than separate pages.** In particular, the **Order** record is the central object of the platform, and the **Order Detail** screen carries the full post-sale workflow across **9 tabs** (Order Info → Payment → Invoice → Product Allocation → Packing & Dispatch → Delivery Confirmation → Installation → Warranty → Post-Installation Follow-up).

> _Source: `APP` Overview + Order Detail Tab Summary · `REQ` (all) · `PROC` (whole journey)_

### The routing rule that shapes everything (kVA bifurcation)

Inquiries are split by **UPS capacity (kVA range)**:

- **Below 10 kVA → Franchise handling** (order executed through the respective franchisee, supported by the franchise executive).
- **Above 10 kVA → Head Office direct involvement** (high-capacity and critical inquiries handled directly by the HO Executive; the executive may visit the site for load assessment and additional technical data).

> ⚠️ **Open item:** The exact kVA threshold is **not final** — *"Please discuss with KP Sir."* This appears in both `PROC` Note 01 and `APP` Note 01. See [Open Items](#f-open-items--decisions-to-confirm).

---

## Platform Architecture, Tech Stack & Commercials

> _Source: `APP` (Tech stack, Timeline, Commercials, Deliverables, Exclusions, 3rd-party, Assumptions)_

### Tech stack

| Layer | Technology |
|-------|-----------|
| **Mobile application** | Flutter (Android & iOS) |
| **Backend** | FastAPI |
| **Database** | PostgreSQL |
| **Containerisation** | Docker |
| **Optional Web Admin Panel** | Next.js — used for administrative operations: user management, approvals, rejections, blocking users, reporting, and system configuration |

### Third-party services (costs borne by the client — see exclusions)

| Service | Purpose | Pricing notes (as stated) |
|---------|---------|---------------------------|
| **Firebase** (future/optional) | Push notifications (**free**); Firestore database — **first 50k requests/day free**, pay-as-you-go after; daily request count resets. Overall est. **~$5/month**. Ref: `https://firebase.google.com/pricing` | Suppose in future included |
| **WhatsApp Business Platform (WABA)** | Utility-category messaging integration — **$0.1150** per (as of 17/6/26). Ref: WhatsApp Business Platform Pricing | Pay-per-message |
| **Hosting** | Hostinger VPS or AWS EC2 (pay-as-you-go) | — |
| **Image storage** | AWS S3 (pay-as-you-go) or EdgeStore | — |

### Commercials

| Item | Value |
|------|-------|
| **Total project cost** | **INR 2,50,000** |
| **Advance** | 30% (**INR 75,000**) before project commencement |
| **Balance** | 70% (**INR 1,75,000**) upon project delivery |
| **Estimated timeline** | **45 business days** from project kickoff and receipt of all required content, approvals, and access credentials |
| **Quotation number** | PXLSGRDS-2026-001 |

### Deliverables

- Fully functional, production-ready mobile/tab application
- Transfer of source code (after full payment)
- Proper knowledge transfer
- Documentation

### Acceptance criteria

A module is accepted when: (1) the feature is implemented as described, (2) client testing is completed, and (3) no critical/blocking defects remain.

### Exclusions (not included in project cost)

- Cloud hosting costs
- SMS charges
- WhatsApp API charges
- App/Play Store developer fees
- Ongoing maintenance
- Feature changes after approval
- Any other 3rd-party costs

### Important assumptions

- The Scope of Work (SOW) reflects the same pricing, milestones, and timeline as the proposal.
- Bureaucratic processes or delays outside the vendor's control (third-party verifications, platform approvals, external compliance) are **not** the vendor's responsibility.
- Third-party service costs (AWS, Firebase, Meta, etc.) are **separate** and borne by the client.
- **1 revision per screen.** Being done **without Figma** — built from references.
- Final codebase transferred after full payment.
- Maintenance not included.
- Payments against completed/active milestones are **non-refundable**.
- Any requirement outside the approved scope is treated as a **change request** and estimated separately.

---

## The End-to-End Journey (at a glance)

This is the unified customer journey stitched from `PROC` (business process) and `ERP` (internal flows), mapped to `APP` screens.

```mermaid
flowchart TD
    A[Inquiry received<br/>Direct/Reference/Digital Ad/Dealer/<br/>Existing Cust/Social Media] --> B[Exec-01 HO<br/>Call within 1 hour<br/>Collect basics, forward]
    B --> C{kVA routing}
    C -->|Below 10 kVA| D[Franchise handling]
    C -->|Above 10 kVA| E[Head Office direct]
    D --> F[Exec-02 Sales Team<br/>Collect UPS/battery specs<br/>Qualify inquiry]
    E --> F
    F --> G[Quotation<br/>synced with live stock + delivery]
    G --> H{Approval}
    H -->|Correction/Rejection| G
    H -->|Approved| I[Send to customer<br/>WhatsApp + Email]
    I --> J[Order / PO received<br/>Verify vs quotation]
    J --> K{Cash or Credit?}
    K -->|Cash| L[Payment Confirmation]
    K -->|Credit| M[Credit approval] --> L
    L --> N[Product Allocation with Serial No.]
    N --> O[Billing / GST Invoice<br/>auto-send WhatsApp + Email]
    O --> P[Handover to Customer Support]
    P --> Q[Packing]
    Q --> R{Self-delivery?}
    R -->|No| S[Transport Selection]
    R -->|Yes| T[Dispatch confirmation]
    S --> T
    T --> U[Delivery + unboxing video]
    U --> V[Installation request]
    V --> W[Site-readiness verification]
    W --> X[Technician install & commission<br/>+ Installation & Commissioning Report]
    X --> Y[Warranty registration<br/>auto certificate WhatsApp + Email]
    Y --> Z[Courtesy call 3-5 days]
    Z --> AA[2nd follow-up 40-45 days]
    AA --> AB[Ongoing Service / AMC / Broadcasts]
```

> _Source: `PROC` (full flow) · `ERP` (Customer Order Processing + Installation Process) · `APP` §9 Order Detail tabs_

---

## 0. Master Data Model

The foundational master records the whole platform references. Primary source is `ERP` (the master-data cards); `APP` §21 **Settings & Masters** confirms these live under Settings, and `APP` §14/§15/§19 surface Product, Serial, and Franchise masters as their own screens.

> _Source: `ERP` (master cards) · `APP` §14, §15, §19, §21_

### 0.1 Customer Master

Created automatically when a lead is **Won**, or at order booking via **New Customer Registration** — *no duplicate manual entry* (`APP` §4).

| Field |
|-------|
| Customer Name |
| Contact Name |
| Contact Mobile |
| Contact Email |
| DOB (date of birth) |
| Customer Address |
| GST No |

Used by → [1. Inquiry & Lead](#1-inquiry--lead-management), [3. Order Management](#3-order-management), [Customer Detail screen](#a-complete-screen-map).

### 0.2 Company Sales Point Master

A "Company Sales Point" is a Head-Office-owned sales location (peer to a franchise). _(`ERP` card + `APP` §19.)_

| Field |
|-------|
| Sales Point ID |
| Location |
| Address |
| Contact No |
| Email Id |
| GST No |
| In-charge Employee |

Used by → [15. Franchise Management](#15-franchise-management), [12. Procurement](#12-procurement).

### 0.3 Product Master

| # | Field |
|---|-------|
| 1 | Product Code |
| 2 | Product Model |
| 3 | Product Name |
| 4 | Product Description |
| 5 | Product Specification |
| 6 | Unit |
| 7 | MRP |
| 8 | Discount in % |
| 9 | Tax (GST) % |
| 10 | Negotiation Margin |

The **Products** screen (`APP` §14) extends the master with operational columns: **Current Stock, Add dealer price, Franchise Price, Minimum order quantity**, and the **Product Detail** adds **Stock, Serial Numbers, Warranty Rules (Onsite / Offsite)**.

Used by → [2. Quotation & Sales](#2-quotation--sales), [13. Warehouse & Inventory](#13-warehouse--inventory), [8. Warranty](#8-warranty).

### 0.4 Vendor Master

| # | Field |
|---|-------|
| 1 | Vendor Code |
| 2 | Vendor Name |
| 3 | Contact Name |
| 4 | Contact No |
| 5 | Email Id |
| 6 | Address |
| 7 | PAN |
| 8 | GST |
| 9 | TAN |

Used by → [12. Procurement](#12-procurement), [5. Serial Tracking](#5-product-allocation--serial-tracking) (vendor serial numbers).

### 0.5 Warehouse Master

| # | Field |
|---|-------|
| 1 | Warehouse Code |
| 2 | Location |
| 3 | Warehouse Name |
| 4 | Address |
| 5 | Contact Name |
| 6 | Contact No |
| 7 | Email Id |
| 8 | GST |

`APP` §13 note: *warehouse master, multi-location and cloud backup support apply here.*

Used by → [13. Warehouse & Inventory](#13-warehouse--inventory), [12. Procurement](#12-procurement).

---

## 1. Inquiry & Lead Management

Every inquiry enters the system here. This is the CRM's front door.

> _Source: `REQ` §1 · `PROC` "Inquiry Tracking" + Exec-01/Exec-02 · `ERP` "Customer Enquiry Process" · `APP` §2 Leads, §3 Lead Detail_

### 1.1 Requirements (`REQ` §1)

- Inquiry entry and tracking
- Inquiry source and inquiry mode tracking
- Geographic / franchise-wise inquiry allocation
- Auto lead assignment
- Lead qualification and status tracking
- Follow-up reminder system
- Executive-wise inquiry monitoring

### 1.2 The inquiry record (fields)

`PROC` originally maintained this as an **Excel sheet**; the platform replaces it with the **Leads** screen. Combined field set (`PROC` tracking sheet + `APP` §2 list columns):

| Field | Source |
|-------|--------|
| SL NO / Lead Number | PROC / APP |
| Inquiry No | PROC |
| Inquiry Date / Created Date | PROC / APP |
| Customer (Name) | both |
| Customer Contact / Phone | both |
| Customer Email | PROC |
| Customer Address | PROC |
| **Inquiry Source** | both |
| **Inquiry Mode** | PROC |
| Customer Location (City & Taluk) | both |
| Franchise Zone | both |
| **Application Type** | both |
| Capacity (kVA) | APP |
| Assigned To | APP |
| Status | APP |
| Next Follow-up | APP |

### 1.3 Controlled value lists

**Inquiry Source** (`PROC` + `APP`): Direct / Direct Call · Reference · Digital Ad · Dealer · Existing Customer · Social Media · Website Form · WhatsApp Message · Email · SMS · Walk-in Visit
*(Note: `PROC` lists Source and Mode as two separate columns; `APP` §2 merges the fuller list under "Source values." Both are preserved above.)*

**Inquiry Mode** (`PROC`): Call · WhatsApp Message · Email · Website Form · Walk-in Visit · SMS

**Application Type** (`PROC` + `APP`): Home · Industrial · Commercial · Office · AMC

**Lead Statuses** (`APP` §2): New → Contacted → Requirement Collected → Qualified → Quotation Sent → Negotiation → Won / Lost. See [Status Catalogue](#c-consolidated-status-catalogue).

### 1.4 Allocation logic (`APP` §2)

- **Auto / manual assignment** to Franchise / Company Sales Point by **location + zone**.
- **kVA routing:** below 10 kVA → Franchise handling; above 10 kVA → Head Office direct involvement. _(`APP` Note 01 / `PROC` Note 01 — threshold to be confirmed with KP Sir.)_

### 1.5 Operational handling (`PROC`)

**Executive-01 (Head Office)** — the first-touch:
- Enter inquiry details
- **Call customer within 1 hour** *(logged in the Activities/Follow-ups tab — `APP` §3 note)*
- Collect basic requirement details
- Inform customer that the sales team will follow up soon
- Forward to the concerned team / franchisee

**Executive-02 — Sales Team (Head Office / Franchise):**
- Contact customer for detailed requirement discussion
- **Collect UPS and battery technical parameters** and application details
- Analyse the requirement and **evaluate inquiry genuineness**
- Prepare and submit a quotation for qualified inquiries
- Update inquiry status, quotation status, and follow-up remarks in the tracking sheet

### 1.6 Enquiry sources & repository (`ERP` "Customer Enquiry Process")

The `ERP` flow shows how enquiries land in a central **Enquiry Repository**:

```mermaid
flowchart LR
    PC[Prospective Customer] -->|Email, WhatsApp, Phone call| ER[(Enquiry Repository)]
    PC -->|Walk-in Customer| FS[Franchise / Company Sales Point]
    FS -->|Enquiry Details| ER
    ST[Sales Team] -->|Enquiry generated by contacting customer| PC
    ST -->|Enquiry Details| ER
    ER -->|Enquiry details for quotation| Q[Quotation]
    Q -->|Quotation| ST --> PC
    Q -->|Quotation| FS -->|Quotation Submission in Franchise/Sales Point name| PC
```

### 1.7 Lead Detail screen (`APP` §3)

Tabbed detail view for a single lead:

- **Overview Tab** — Customer Details · Lead Details · Requirement Summary (UPS + battery technical parameters)
- **Activities Tab** — full interaction history by channel: Calls · Notes · WhatsApp · Emails
- **Follow-ups Tab** — Date · Outcome · Next Follow-up · Reminder (overdue flagging)
- **Quotations Tab** — Create Quote · Quote History · Approval History
- **Orders Tab** — Linked Orders (once the lead converts)

> Note (`APP` §3): the first HO Executive (Exec-01) contact **within 1 hour** is logged in the Activities/Follow-ups tab.

Continues to → [2. Quotation & Sales](#2-quotation--sales).

---

## 2. Quotation & Sales

Turning a qualified lead into an approved, stock-synced quotation, then into an order.

> _Source: `REQ` §2 · `PROC` Exec-02 + Order · `ERP` "Quotation Preparation Process" · `APP` §6 Quotations, §7 Quotation Detail_

### 2.1 Requirements (`REQ` §2)

- Quotation generation system
- **Live stock synchronization during quotation preparation**
- Delivery commitment tracking
- Quote approval workflow
- Quote revision history
- **Re-confirmation workflow for quotation deviations before order execution**
- Quote-to-order conversion tracking

### 2.2 Quotations screen (`APP` §6)

Accessible inside Lead Detail and as a standalone list.

**List columns:** Quote No · Lead · Customer · Amount · Status · Created By · Approval Status · Created Date

**Enquiry type:** Retail / Bulk / Institutional Sales _(matches `ERP` quotation routing)_

### 2.3 Quotation Detail (`APP` §7)

**Fields:** Customer Info · Product Lines · MRP · Discount · GST · **Negotiation Margin** · Final Price · Delivery Commitment · Terms · Approval Status · Revision History · Send by WhatsApp / Email

**Actions:** Create Quote · Submit for Approval · Approve / Reject (**Correction loops back to preparer**) · Send to Customer · Convert to Order

**Key rules:**
- **`APP` Note 02 / `PROC` Note 02:** the quotation is checked against **live stock availability at preparation time** — all quotations must be synchronized with live stock availability *and delivery commitments*.
- **`APP` Note 03 / `PROC` Note 03:** if an order deviates from the approved quote, a **mandatory re-confirmation step gates order execution**.

### 2.4 Quotation Preparation flow (`ERP`)

```mermaid
flowchart TD
    ER[(Enquiry Repository<br/>Prospective customer details,<br/>requested product info)]
    ER -->|Retail Enquiry| QP[Quotation Preparation]
    ER -->|Bulk Enquiry| QP
    ER -->|Institutional Sales Enquiry| QP
    QP -->|Quotation| AP[Approval of Quotation]
    AP -->|Correction / Rejection| QP
    AP -->|Approved Quotation| FS[Franchise / Company Sales Point]
    AP -->|Approved Quotation| ST[Sales Team]
    FS -->|Submission of Quotation| PC[Prospective Customer]
    ST -->|Submission of Quotation| PC
```

Continues to → [3. Order Management](#3-order-management).

---

## 3. Order Management

The **Order is the central record of the platform.** The Order Detail screen holds the full post-sale workflow across 9 tabs.

> _Source: `PROC` "Order" · `ERP` Ordering + Order Processing flows · `APP` §8 Orders, §9 Order Detail (Tab 1)_

### 3.1 Orders screen (`APP` §8)

**List columns:** Order No · Customer · Quote Ref · **Order Type (Cash / Credit)** · Payment Status · Invoice Status · Dispatch Status · Installation Status · Created Date

### 3.2 Order Detail — Tab 1: Order Info (`APP` §9)

Core order record — who, what, and against which quote.

**Fields:** Customer · Quotation Reference · PO Number · Products · Delivery Address · Cash / Credit Sale · Order Status

**Credit-sale gates:**
- **Price Approval (Final Quote)** — request → approval / rejection
- **Credit Sales Approval** — restricted to **Company Sales Point & Sales Team only**

### 3.3 Order intake process (`PROC` "Order")

- Receive PO from customer
- Verify order details against the quotation
- Confirm payment & delivery terms
- Update order status
- Forward for execution
- **`PROC` Note 03:** any deviation from the approved quotation shall be re-confirmed before order execution.

### 3.4 Ordering process — two variants (`ERP`)

**(a) Franchise / Company Sales Point Ordering — Cash Sales Only:**

```mermaid
flowchart LR
    PC[Prospective Customer] -->|Request for Price| FS[Franchise / Company Sales Point]
    FS -->|Quotation| PC
    PC -->|Customer info / fetch existing| NCR[New Customer Registration]
    NCR -->|Product & Delivery info, Quote Ref| OB[Order Booking]
    OB -->|Order Acknowledgement| PC
```

**(b) Customer Ordering — Other than cash sales (credit-capable):**

```mermaid
flowchart TD
    C[Customer] -->|Price Negotiation| FS[Franchise / Company Sales Point / Sales Team]
    FS -->|Final Quote| C
    FS -->|Request| PA[Price Approval - Final Quote]
    PA -->|Request| CSA[Credit Sales Approval<br/>Company Sales Point & Sales Team only]
    CSA -->|Approval / Rejection| PA
    PA -->|Approval / Rejection| FS
    C -->|Customer info / fetch existing| OC[Order Confirmation with Customer Information]
    OC -->|Product & Delivery info, Quote Ref| OB[Order Booking]
    OB -->|Order Acknowledgement| C
```

### 3.5 Order processing (`ERP` "Customer Order Processing")

```mermaid
flowchart TD
    OB[Order Booking] --> CASH[Cash Sales]
    OB --> CRED[Credit Sales]
    CRED --> CA[Check for Approval of credit]
    CA --> PCr[Payment Confirmation]
    CASH --> PCa[Payment Confirmation]
    PCa --> PAL[Product Allocation with Sl.No.]
    PCr --> PAL
    PAL --> BILL[Billing - send soft copy of invoice to customer]
    BILL --> PACK[Packing]
    PACK --> TS[Transport Selection]
    TS --> DC[Dispatch confirmation - send dispatch message]
    PACK -->|If customer opts for self-delivery| DC
    DC --> RIS[Request for Installation Support]
    DC --> UTD[Update Transport Details]
    UTD --> CDC[Customer Delivery Confirmation]
```

Continues to → [4. Payment & Invoicing](#4-payment--invoicing).

---

## 4. Payment & Invoicing

> _Source: `REQ` §4 · `PROC` "Post Billing Process" + Notes 04/05 · `APP` §9 Tab 2 (Payment), Tab 3 (Invoice), §10 Invoices, §11 Invoice Detail_

### 4.1 Requirements (`REQ` §4 — Billing & Invoice Automation)

- GST invoice generation
- Automatic invoice PDF generation
- **Auto delivery of invoice copies through Email and WhatsApp**
- Franchise-wise billing support
- Invoice tracking and history

### 4.2 Order Detail — Tab 2: Payment (`APP` §9)

Records payment against the order; updated manually by the team.

**Payment Status:** Pending · Partially Paid · Paid · Credit Approved · Failed / Rejected

**Fields:** Payment Mode · Amount Received · Transaction Ref · Payment Proof Upload · Remarks

### 4.3 Order Detail — Tab 3: Invoice (`APP` §9)

Generates the GST invoice and sends it to the customer automatically.

**Contents/actions:** Generate Invoice (GST-compliant) · Invoice No · GST Details · Invoice PDF (auto-generated) · Send via Email · Send via WhatsApp · Sent Status

- **`APP` Note 04 / `PROC` Note 04:** the invoice is **auto-delivered via both Email and WhatsApp immediately after generation.** (System-generated copies delivered automatically.)
- **`APP` Note 05 / `PROC` Note 05:** on billing + installation-request generation, responsibility **auto-hands-over to the Customer Support team (a task is created).** See [10. Post-Installation Follow-up](#10-post-installation-follow-up) and [Workflow Transfer](#e-requirements--module-traceability) (`REQ` §5).

### 4.4 Post-billing process (`PROC`)

- Soft copy of invoice shared with the customer **immediately** after billing completion
- Invoice sent through **both WhatsApp and Email**
- The concerned executive raises an **installation/service request** through the application immediately after billing
- Installation coordination is initiated with the service team / franchisee
- **Hand over the process to "Customer Support / Care."**

### 4.5 Invoices screen (`APP` §10)

Invoice also lives inside Order Detail, but **Finance needs a single place to see all invoices.**

**List columns:** Invoice No · Order No · Customer · Amount · GST · Payment Status · Sent Email · Sent WhatsApp · Franchise · Created Date

### 4.6 Invoice Detail (`APP` §11)

Invoice PDF · Customer Details · Product Details · GST Breakdown · Payment Details · Send / Resend (Email + WhatsApp) · Download · Communication Log
> Note: **franchise-wise billing support** — invoices filterable by franchise.

### 4.7 Workflow Transfer Automation (`REQ` §5)

- Automatic handover from Sales Team to Customer Support Team after billing
- Workflow-based task assignment
- Department-wise process tracking
- Pending task monitoring system

Continues to → [5. Product Allocation & Serial Tracking](#5-product-allocation--serial-tracking).

---

## 5. Product Allocation & Serial Tracking

Assigning the physical unit and its serial number once payment is confirmed — with **dual serial tracking**.

> _Source: `REQ` §3 · `ERP` "Product Allocation with Sl.No." · `APP` §9 Tab 4, §15 Serial Numbers_

### 5.1 Order Detail — Tab 4: Product Allocation (Serial) (`APP` §9)

Assigns the physical unit and its serial number once payment is confirmed.

- Allocated Product(s)
- **UPS4ME Serial No** (issued to the customer)
- **Linked Vendor Serial No**

### 5.2 Serial Numbers screen (`APP` §15)

**Dual serial tracking — the client explicitly requires both vendor and UPS4ME serials linked for back-tracking** (`REQ` §3: *"Multiple vendor supply serial number but we are giving our own serial number to customer so backtrack we should require such a system"*).

| Field | Captured when |
|-------|---------------|
| **Vendor Serial No** (with label image) | On warehouse **inward** |
| **UPS4ME Serial No** (issued to customer) | On **allocation** |
| Product · Current Status · Customer · Order · Invoice · Warranty | Linked references |

### 5.3 Inventory & Delivery Integration requirements (`REQ` §3)

- Real-time stock availability visibility
- Product availability synchronization
- Delivery timeline management
- Franchise-wise inventory tracking (the dual-serial back-track system above)
- Dispatch coordination support

Related → [13. Warehouse & Inventory](#13-warehouse--inventory), [12. Procurement](#12-procurement) (new labelling captures vendor label image).

---

## 6. Packing, Dispatch & Delivery

> _Source: `ERP` Order Processing · `APP` §9 Tab 5 (Packing & Dispatch), Tab 6 (Delivery Confirmation) · `PROC` Note 13_

### 6.1 Order Detail — Tab 5: Packing & Dispatch (`APP` §9)

Tracks the order from packing through delivery, notifying the customer at dispatch.

**Packing Status:** Not Started · Packed
**Dispatch Status:** Pending · Dispatched · In Transit · Delivered
**Fields:** Transport Name · Tracking / Vehicle No · Dispatch Date · Expected Delivery Date · Dispatch Proof · Customer Notification Sent

> Note: if the customer opts for **self-delivery**, the transport-selection step is skipped. Dispatch confirmation sends an **automated message** to the customer.

### 6.2 Order Detail — Tab 6: Delivery Confirmation (`APP` §9)

Confirms receipt and captures the **unboxing video** required for any damage claim.

**Fields:** Delivered Date · Received By · Proof of Delivery · **Unboxing Video Upload** · Damage / Shortage Report · Customer Remarks

- **`APP` Note 13 / `PROC` Note 13:** Damage/shortage claims are **accepted only with a proper unboxing video.** The customer must record a **complete video while opening the package** upon receipt; any shortages, physical damage, or transit issues must be reported immediately with the unboxing video and photographs. **In the absence of such evidence, no claims for physical damage or missing items will be entertained.** The policy message is sent to the customer at **dispatch** and at **installation scheduling.**

Continues to → [7. Installation](#7-installation).

---

## 7. Installation

The technician's primary workflow — feedback, site readiness, scheduling, and the on-site report.

> _Source: `REQ` §7 · `PROC` (Customer Support → Installation Team → Site Technician) · `ERP` "Installation Process" · `APP` §9 Tab 7, §19 Technician App_

### 7.1 Requirements (`REQ` §7 — Installation Management System)

- Installation request generation
- Technician assignment
- Site readiness verification checklist
- Installation scheduling
- Installation status tracking
- Digital installation report
- Customer signature capture
- Installation photo upload system
- Serial number verification and recording

### 7.2 Installation Status values (`APP` §9 Tab 7)

Not Required · Pending · Customer Contacted · Site Readiness Pending · Scheduled · Technician Assigned · In Progress · Completed · Cancelled

### 7.3 Customer Support coordination before installation (`PROC`)

**Customer Support (Head Office):**
- Coordinate with the installation team and verify availability for the respective invoice/order
- Contact the customer for **purchase feedback** and **installation scheduling**
- Share customer details, invoice copy, site details, and confirmed time slot with the installation team
- Ensure coordination between customer and installation team until completion
- **`PROC` Note 06:** customer feedback and installation coordination must be completed **before** assigning the order for final installation execution.

**Purchase Feedback Points** (collected at this stage — `PROC`, also `APP` §9 Tab 7 "Purchase Feedback"):
- Product explanation clarity
- Sales executive response quality
- Quotation response time
- Pricing satisfaction
- Communication and support experience
- Delivery commitment satisfaction
- Overall purchasing experience
- Additional requirements or concerns
- Installation date and time slot

### 7.4 Site-Readiness / Pre-Installation Verification Checklist (`PROC` + `APP` §9 Tab 7)

Before visiting, the installation team contacts the customer and verifies, then **assigns to technician**:

- Confirm customer availability and preferred installation time
- Verify electricity/power availability timing at site
- Confirm input power type (**Single Phase / Three Phase**)
- Verify plug type and socket compatibility
- Confirm installation location and available space
- Verify site address and location landmark
- Collect / verify invoice copy
- Confirm load details and connected equipment
- Check earthing availability
- Verify battery installation space and ventilation
- Confirm access conditions (stairs / lift / parking)
- Check if any additional wiring / accessories are required
- Reconfirm customer contact person and mobile number

> **`APP` Note 07 / `PROC` Note 07:** the installation visit is scheduled **only after site-readiness verification is complete.**

### 7.5 Installation Schedule (`APP` §9 Tab 7)

Preferred Date · Confirmed Date & Time · Assigned Technician · Technician Notes

### 7.6 Installation Process flow (`ERP`)

```mermaid
flowchart TD
    RIS[Request for Installation Support] --> ISR[(Installation & Service Request Repository)]
    ISR --> SIT[Service & Installation Tech]
    SIT --> SCV[Schedule Customer Visit]
    SCV --> GIR[Generation of Installation / Service Report]
    GIR --> UP1
    subgraph AIL [At Installation Location]
        UP1[Upload Photo before unboxing] --> UP2[Upload Photo after unboxing]
        UP2 --> ICR[Installation / Service completion report with photo uploading]
    end
    ICR --> WC[Generation of warranty card and send soft copy to customer]
```

### 7.7 UPS Installation & Commissioning Report (`PROC` hard copy + `APP` §9 Tab 7 "Installation Report")

The technician carries the report hard copy, fills it, and **uploads it after installation.** Fields:

**Identification:** Installation Date · Installation Time · Invoice Number · Customer Name · Company Name · Customer Contact Number · Installation Address · Technician Name · Franchise Name / Branch

**Product:** Item · Model No · Capacity · Serial No · Quantity

**Mandatory Photos:**
- Before Unboxing Photo
- After Unboxing Photo
- Clear product photo showing **readable serial number**
- Installed product photo along with **customer / installation location**

**Customer Confirmation:**
- Product Installed Successfully: YES / NO
- Basic Product Demo Given: YES / NO
- Customer Satisfied with Installation: YES / NO
- **Customer Signature**
- **Technician Signature**

### 7.8 Post-installation handover (`PROC`)

After the technician uploads the report, **Customer Support (Head Office)** takes over → warranty registration and feedback. See [8. Warranty](#8-warranty) and [10. Post-Installation Follow-up](#10-post-installation-follow-up).

Continues to → [8. Warranty](#8-warranty).

---

## 8. Warranty

Registers the warranty automatically on installation and shares the certificate with the customer.

> _Source: `REQ` §8 · `PROC` (Post-Installation & Warranty Registration + Note 08/09) · `APP` §9 Tab 8_

### 8.1 Requirements (`REQ` §8 — Warranty Management System)

- Automatic warranty registration
- Warranty certificate generation
- Auto-sharing of warranty details through Email and WhatsApp
- **Onsite/Offsite warranty classification**
- Extended warranty management
- Warranty validity tracking
- Warranty expiry reminders

### 8.2 Order Detail — Tab 8: Warranty (`APP` §9)

- **Auto warranty registration** (on installation report verification)
- **Warranty Certificate** (auto-generated)
- **Auto-share via Email + WhatsApp**
- **Onsite / Offsite classification**
- **Extended Warranty (paid, +2 yrs)** — collected at installation only
- Warranty Validity & Expiry Reminder

### 8.3 Post-Installation & Warranty Registration process (`PROC`)

Upon receiving the installation report from the technician, the **Customer Care Team**:
- Verifies the installation documents and photographs
- Completes **warranty registration immediately** in the system
- Shares auto-generated warranty registration details / certificate with the customer via **Email and WhatsApp**
- Conducts a **post-installation feedback call** to confirm completion and satisfaction

### 8.4 Extended warranty & AMC terms (`PROC` Important Note 08)

- Confirmation shall be obtained from **management** regarding the availability of **paid extended warranty for UPS and batteries for an additional 2 years.**
- Warranty terms shall clearly specify whether support is **Offsite or Onsite** for both standard and extended warranty periods.
- If applicable, **payment for extended warranty must be collected at the time of installation only** — the extended-warranty offer is valid **only on the installation date.**
- An optional **3-Year Paid AMC** may also be offered under the same conditions. See [9. AMC](#9-amc-annual-maintenance-contracts).

> **`APP` Note 08:** extended-warranty availability, pricing, and Onsite/Offsite rules **to be confirmed by management** (see [Open Items](#f-open-items--decisions-to-confirm)).
> **`APP` Note 09 / `PROC` Note 09:** warranty registration + feedback confirmation are completed **immediately after installation report submission.**

Warranty rules also live on the Product master → [Products, Warranty Rules (Onsite/Offsite)](#03-product-master).

Continues to → [10. Post-Installation Follow-up](#10-post-installation-follow-up).

---

## 9. AMC (Annual Maintenance Contracts)

Manages paid and three-year AMC plans, renewals, and service history.

> _Source: `REQ` §9 · `PROC` Note 08 (optional 3-Year Paid AMC) · `APP` §16_

### 9.1 Requirements (`REQ` §9 — AMC Management)

- Paid AMC registration
- AMC renewal reminders
- 3-Year AMC management
- AMC service history tracking

### 9.2 AMC screen (`APP` §16)

**AMC List columns:** AMC No · Customer · Product / Serial · **Type (Paid / 3-Year)** · Start Date · Renewal Date · Status

**AMC Detail:** Paid AMC registration · 3-Year AMC management · Renewal reminders (automated) · AMC service history

Linked to → [11. Service / Customer Support](#11-service--customer-support) (service requests validate AMC status) and the Customer Detail AMC tab (read view).

---

## 10. Post-Installation Follow-up

Three scheduled touchpoints to confirm satisfaction and catch issues early.

> _Source: `REQ` §10 · `PROC` (feedback call + courtesy call + 2nd follow-up, Notes 09/10/11) · `APP` §9 Tab 9_

### 10.1 Requirements (`REQ` §10 — Automated Customer Follow-Up System)

- First courtesy follow-up call within **3–5 days** after installation
- Second follow-up call within **40–45 days**
- Customer satisfaction tracking
- Complaint and support follow-up tracking

### 10.2 Order Detail — Tab 9: Post-Installation Follow-up (`APP` §9)

**Feedback call (immediately after installation)** — rating points:
- Installation Timeliness
- Technician Behavior
- Product Explanation
- Installation Quality
- Overall Satisfaction with UPS4ME

**Courtesy Call — within 3–5 days of warranty registration:**
- System working status
- Issues / support needs
- Satisfaction
- Logged in system

**Second Follow-up — within 40–45 days:**
- Performance check
- Service issues
- Satisfaction
- Logged in system

### 10.3 Feedback Points for Post-Installation Call (`PROC` full list)

- Installation completed properly
- Technician behavior and professionalism
- Product demonstration clarity
- Installation cleanliness and safety
- System working status confirmation
- Any pending concerns / issues
- **Overall installation experience rating (1–10)**
- Rating dimensions: Installation Timeliness · Technician Behavior · Product Explanation · Installation Quality · Overall Satisfaction with UPS4ME

### 10.4 Process notes (`PROC`)

- **Note 09:** warranty registration and customer feedback confirmation completed immediately after successful installation report submission.
- **Note 10:** a post-installation **courtesy follow-up call within 3–5 days** of warranty registration, to ensure satisfaction and proper system performance.
- **Note 11:** a **second follow-up call within 40–45 days** from the initial courtesy call, to maintain engagement and proactive service support.

Continues to → [11. Service / Customer Support](#11-service--customer-support).

---

## 11. Service / Customer Support

Manages service requests, repairs, warranty claims, spare-part requirements, and post-sales support from request creation through completion.

> _Source: `REQ` §6 · `APP` §22 · `ERP` Installation/Service Request Repository_

### 11.1 Requirements (`REQ` §6 — Customer Support & Coordination)

- Customer feedback management
- Installation coordination workflow
- Customer communication tracking
- Courtesy follow-up call scheduling
- Customer issue recording and escalation system

### 11.2 Service screen — List columns (`APP` §22)

Service No · Customer · Product / Serial Number · Service Type · Warranty Status · Assigned Technician · Priority · Status · Created Date

### 11.3 Service Detail (`APP` §22)

**Customer Information:** Customer Details · Product Details · Serial Number · Installation Date · Warranty Status · AMC Status

**Service Request:** Complaint / Issue Description · Service Category · Request Source (Call / WhatsApp / Email) · Service Priority

**Technician Assignment:** Assign Technician · Scheduled Visit Date & Time · Technician Notes · Visit Status

**Inspection:** Warranty Verification · Inspection Report · Service Estimation (if applicable) · Customer Approval

**Service Execution:** Spare Parts / Components Issued · Return of Faulty Components · Work Performed · Service Completion Report

**Billing:** Service Charges · Spare Parts Cost · Invoice · Payment Status

**Customer Feedback:** Service Rating · Customer Comments · Resolution Status

### 11.4 Service Statuses (`APP` §22)

Open · Assigned · Inspection Pending · Waiting for Customer Approval · Parts Pending · In Progress · Completed · Closed · Cancelled

### 11.5 Actions (`APP` §22)

Create Service Request · Assign Technician · Generate Estimate · Generate Service Report · Generate Invoice · Close Service Request

> Note (`APP` §22): all service requests are linked to the respective **Customer, Product, Order, Warranty, and AMC** records. Warranty validation, technician assignment, customer notifications, billing, and service history are maintained within this module.

---

## 12. Procurement

The procurement workflow for replenishing stock, from purchase request through to receipt at the warehouse.

> _Source: `ERP` "Procurement / Purchase Flow" · `APP` §12_

### 12.1 Purchase Request List (`APP` §12)

PR No · Raised By (Franchise / Company Sales Point) · Product(s) · Quantity · Status · Created Date

### 12.2 Procurement flow (per request) (`APP` §12 + `ERP`)

1. Stock / Purchase Request raised (by Franchise / Company Sales Point)
2. Routed to **HO → Purchase**
3. **Internal PR** generated
4. **HO → Finance Approval**
5. **HO Account** issues Purchase Order (to Vendor)
6. Vendor dispatches with **Invoice / DC**
7. **HO Warehouse** receives inward (**Purchase Bill Copy → HO Account**)
8. Inward rejection / service → routed back to Vendor
9. Dispatch to Franchise / Company Sales Point

```mermaid
flowchart LR
    FS[Franchise / Company Sales Point] -->|Stock/Purchase Request| HP[HO -> Purchase]
    HP -->|Internal PR| HF[HO -> Finance Approval]
    HF --> HA[HO Account]
    HA -->|Purchase Order| V[Vendor]
    V -->|Inward| HW[HO -> Warehouse]
    HA -->|Invoice / DC| HW
    HW -->|Rejection / Service| V
    HW -->|Purchase Bill Copy| HA
    HW -->|Dispatch| FS
```

### 12.3 Purchase Order Detail (`APP` §12)

Vendor · Products & Qty · PO Value · Invoice / DC reference · Status

Uses → [Vendor Master](#04-vendor-master). Continues to → [13. Warehouse & Inventory](#13-warehouse--inventory).

---

## 13. Warehouse & Inventory

Tracks physical stock and the warehouse goods-in process, from inward inspection through to despatch.

> _Source: `ERP` "H.O. Warehouse Activity" · `APP` §13 · `REQ` §3_

### 13.1 Warehouse Inward Activity (`APP` §13 + `ERP`)

Inward → Inspection (Accept / Reject) → **New Labelling (capture image of existing vendor label)** → Stock entry → Packing → Despatch

```mermaid
flowchart LR
    IN[Inward] --> INS[Inspection<br/>Accept / Reject]
    INS --> NL[New Labelling<br/>capture image of existing vendor label]
    NL --> ST[Stock]
    ST --> PK[Packing]
    PK --> DP[Despatch]
```

### 13.2 Stock View (`APP` §13)

- Real-time stock availability (warehouse + franchise)
- Product availability synchronization
- Franchise-wise inventory tracking
- Delivery timeline management
- Dispatch coordination support

> Note: **warehouse master, multi-location and cloud backup support** apply here.

The "new labelling" step is where the **vendor serial/label image** is captured, feeding the [dual serial-number system](#5-product-allocation--serial-tracking).

Uses → [Warehouse Master](#05-warehouse-master).

---

## 14. Communication & Broadcast Automation

Centralizes automated and bulk WhatsApp/Email communication, including the disaster broadcast.

> _Source: `REQ` §11 + §12 · `PROC` Notes 04/12/13 + Auto Message drafts · `APP` §17_

### 14.1 Requirements

**`REQ` §11 — Automated WhatsApp & Email Communication:**
- Invoice auto-sharing
- Warranty certificate auto-sharing
- Installation reminders
- Follow-up reminders
- AMC reminders
- Warranty expiry notifications
- Bulk customer communication support

**`REQ` §12 — Disaster/Emergency Customer Communication:**
- Area-wise customer filtering
- Automated emergency/courtesy messages during heavy rainfall, thunderstorms, floods, earthquakes, and disasters
- WhatsApp and Email broadcast support

### 14.2 Automated event sends (`APP` §17 — configured, runs in background)

- Invoice on billing
- Warranty certificate on registration
- Installation reminders
- Follow-up reminders
- AMC renewal reminders
- Warranty expiry notifications

### 14.3 Bulk & Emergency Broadcast (`APP` §17)

- Area-wise customer filtering (zone / city)
- Bulk customer communication
- Disaster / emergency message (heavy rain, thunderstorm, flood, earthquake)
- WhatsApp + Email broadcast
- Template-based send (client-provided safety template)

> **`APP` Note 12 / `PROC` Note 12:** triggered by **Admin / Customer Care** during natural disasters to affected customers.

### 14.4 Disaster auto-message draft (`PROC` Note 12)

> Dear Customer,
> We have received reports regarding severe weather/natural disturbance in your area. We hope you, your family, and your UPS4ME system are safe and secure.
> If you are facing any issue with your UPS or battery system, please feel free to contact our support team. We are always ready to assist you.
> — Team UPS4ME

### 14.5 Unboxing-video claim policy message (`PROC` Note 13)

The unboxing-video policy (see [6. Delivery Confirmation](#6-packing-dispatch--delivery)) is sent to the customer at **dispatch** and at **installation scheduling** (`APP` Note 13).

See the full [Automated Communications Matrix](#d-automated-communications-matrix).

---

## 15. Franchise Management

Manages franchises and company sales points — territory, allocation, data isolation, and performance.

> _Source: `REQ` §13 · `APP` §19 · `ERP` (Company Sales Point master)_

### 15.1 Requirements (`REQ` §13 — Franchise Management System)

- Franchise-wise lead allocation
- Territory management
- Franchise performance tracking
- Franchise billing visibility
- Installation coordination with franchise teams
- Role-based access control

### 15.2 Franchise screen (`APP` §19)

- Franchise / Company Sales Point registration
- Territory / Zone mapping
- Franchise-wise lead allocation
- **Franchise-wise data isolation**
- Franchise-wise billing visibility
- Installation coordination with franchise teams
- Franchise performance view

**Company Sales Point Master fields** (also see [0.2](#02-company-sales-point-master)): Sales Point ID · Location · Address · Contact No · Email Id · GST No · In-charge Employee

Related → [16. Team & RBAC](#16-team--role-based-access-control), [1. Inquiry allocation](#14-allocation-logic-app-2).

---

## 16. Team & Role-Based Access Control

User management and role-based access control.

> _Source: `REQ` §14 · `APP` §18_

### 16.1 Requirement (`REQ` §14 — User Role & Access Control)

- Separate access for **Head Office, Sales Executive, Customer Care, Technicians, Franchisees, and Admin**

### 16.2 Team screen (`APP` §18)

**List columns:** Name · Phone · Email · Role · Franchise / HO · Status · Last Login

**Roles (8):**
1. Admin
2. HO Executive (Exec-01)
3. Sales Executive (Exec-02)
4. Franchise User
5. Customer Care
6. Warehouse
7. Finance
8. Technician

**Team Detail:** User Info · Role · Permissions · Assigned Franchise · Assigned Zone · Active / Inactive

**Actions:** Add Team Member · Edit Role · Disable User · Reset Password

> These roles map onto the operational actors named throughout `PROC` (Executive-01, Executive-02 Sales Team, Customer Support/Care, Installation Team, Site/Service Technician) and the credit-approval restriction ("Company Sales Point & Sales Team only" — see [3.2](#32-order-detail--tab-1-order-info-app-9)).

---

## 17. Dashboard & Reports

> _Source: `REQ` §15 · `APP` §1 Dashboard, §20 Reports_

### 17.1 Requirement (`REQ` §15 — Dashboard & Reporting System)

Inquiry status dashboard · Sales conversion reports · Pending quotation reports · Installation pending reports · Warranty registration reports · Customer support reports · Franchise performance reports · Executive performance monitoring

### 17.2 Dashboard (`APP` §1)

Landing screen after login. **Role-aware** — each user sees the widgets relevant to their role.

**Widgets:**
- Inquiry / Lead Status Summary
- Pending Quotations
- Pending Follow-ups (overdue highlighted)
- Orders by Stage (Payment / Dispatch / Installation)
- Installations Pending
- Warranty Registrations
- Executive Performance Snapshot
- Franchise Performance Snapshot

> Note: detailed reporting lives on the Reports page; the dashboard shows **live counts and quick links only.**

### 17.3 Reports (`APP` §20)

One Reports page with tabs. **All filterable by date range, franchise, zone, executive; export supported.**

- Lead Report
- Quotation Report (incl. Pending Quotations)
- Order Report
- Invoice Report
- Installation Report (incl. Pending Installations)
- Warranty Registration Report
- Customer Care / Support Report
- Franchise Report
- Executive Performance Report
- Sales Conversion Report

---

## 18. Settings, Masters & Integrations

Configuration and the remaining master data not surfaced elsewhere.

> _Source: `REQ` §17 · `APP` §21_

### 18.1 Masters (`APP` §21)

- [Customer Master](#01-customer-master)
- [Product Master](#03-product-master)
- Vendor Master (Code, Name, Contact, Email, Address, PAN, GST, TAN) — see [0.4](#04-vendor-master)
- Warehouse Master (Code, Location, Name, Address, Contact, Email, GST) — see [0.5](#05-warehouse-master)
- [Company Sales Point Master](#02-company-sales-point-master)

### 18.2 Configuration (`APP` §21)

- WhatsApp API (WABA) credentials
- Email integration
- GST billing settings & invoice format
- Message templates (invoice, warranty, disaster)
- Brand assets (logo) for generated documents
- Multi-location & cloud backup

### 18.3 Integration Requirements (`REQ` §17)

- WhatsApp API integration
- Email integration
- GST billing integration
- Inventory synchronization
- Cloud backup support
- Multi-location support

---

## 19. Technician Mobile App

A separate mobile surface (Flutter, Android & iOS) that works from the installation data — the technician's field tool.

> _Source: `REQ` §16 · `APP` "Plus: Technician Mobile App"_

### 19.1 Requirements (`REQ` §16 — Mobile App Requirements)

Android/iOS support · Technician mobile app · Photo upload capability · GPS/location support · Instant status updates · Notification system

### 19.2 Technician app features (`APP`)

- Assigned installation jobs
- Site readiness checklist
- Before / after photos + serial photo
- Installation report + signatures
- GPS / location tagging
- Instant status updates
- Push notifications

Feeds → [7. Installation](#7-installation) (report, photos, signatures) and [5. Serial Tracking](#5-product-allocation--serial-tracking).

---

# Cross-Cutting References

## A. Complete Screen Map

The full set of application screens (`APP` "Final Page Count") — the definitive build checklist. The technician mobile app is a separate surface.

| # | Screen | Key content |
|---|--------|-------------|
| 1 | [Dashboard](#172-dashboard-app-1) | Role-aware widgets, live counts |
| 2 | [Leads](#1-inquiry--lead-management) | Main CRM list; every inquiry enters here |
| 3 | [Lead Detail](#17-lead-detail-screen-app-3) | Tabs: Overview, Activities, Follow-ups, Quotations, Orders |
| 4 | Customers | Auto-created on Won / order booking |
| 5 | Customer Detail | Tabs: Profile, Orders, Invoices, Installed Products, Warranty, AMC, Complaints, Communication History |
| 6 | [Quotations](#22-quotations-screen-app-6) | Standalone + inside Lead Detail |
| 7 | [Quotation Detail](#23-quotation-detail-app-7) | Fields + actions + Notes 02/03 |
| 8 | [Orders](#31-orders-screen-app-8) | Central record list |
| 9 | [Order Detail](#3-order-management) | **9 tabs** (see below) |
| 10 | [Invoices](#45-invoices-screen-app-10) | Finance's single view |
| 11 | [Invoice Detail](#46-invoice-detail-app-11) | PDF, GST breakdown, resend |
| 12 | [Procurement](#12-procurement) | PR → PO → inward |
| 13 | [Warehouse & Inventory](#13-warehouse--inventory) | Inward activity + stock view |
| 14 | Products | Master + stock/pricing/warranty rules |
| 15 | [Serial Numbers](#52-serial-numbers-screen-app-15) | Dual vendor + UPS4ME serials |
| 16 | [AMC](#9-amc-annual-maintenance-contracts) | Paid / 3-Year plans |
| 17 | [Communication & Broadcast](#14-communication--broadcast-automation) | Auto sends + disaster broadcast |
| 18 | [Team](#162-team-screen-app-18) | Users + 8 roles |
| 19 | [Franchise](#15-franchise-management) | Territory, isolation, performance |
| 20 | [Reports](#173-reports-app-20) | 10 report tabs, exportable |
| 21 | [Settings & Masters](#18-settings-masters--integrations) | Masters + configuration |
| 22 | [Service / Customer Support](#11-service--customer-support) | Full service lifecycle |
| + | [Technician Mobile App](#19-technician-mobile-app) | Android & iOS field tool |

### Order Detail — the 9 tabs (`APP` §9)

| Tab | Name | Covered in |
|-----|------|-----------|
| 1 | Order Info | [§3.2](#32-order-detail--tab-1-order-info-app-9) |
| 2 | Payment | [§4.2](#42-order-detail--tab-2-payment-app-9) |
| 3 | Invoice | [§4.3](#43-order-detail--tab-3-invoice-app-9) |
| 4 | Product Allocation (Serial) | [§5.1](#51-order-detail--tab-4-product-allocation-serial-app-9) |
| 5 | Packing & Dispatch | [§6.1](#61-order-detail--tab-5-packing--dispatch-app-9) |
| 6 | Delivery Confirmation | [§6.2](#62-order-detail--tab-6-delivery-confirmation-app-9) |
| 7 | Installation | [§7](#7-installation) |
| 8 | Warranty | [§8.2](#82-order-detail--tab-8-warranty-app-9) |
| 9 | Post-Installation Follow-up | [§10.2](#102-order-detail--tab-9-post-installation-follow-up-app-9) |

### Customer Detail tabs (`APP` §5)

Customer Profile (name, contact, mobile, email, DOB, address, GST No) · Orders · Invoices · Installed Products (units at their site(s), with serials) · Warranty (read view) · AMC (read view) · Complaints · Communication History (all WhatsApp / Email / call activity).
> Note: Warranty and AMC summaries here are **read views**; the live records are managed on the Order / AMC pages.

---

## B. Notes Index

The two source documents both use "Note 01…13". They largely describe the **same rules** from two angles. This index unifies them.

| Note | Rule | `PROC` | `APP` |
|------|------|:------:|:-----:|
| **01** | **kVA bifurcation** — below 10 kVA → Franchise; above 10 kVA → HO direct. Exact threshold TBC ("discuss with KP Sir"). | ✔ | ✔ |
| **02** | All quotations synchronized with **live stock availability** (and delivery commitments); checked at preparation time. | ✔ | ✔ |
| **03** | Any **deviation** from the approved quotation triggers a **mandatory re-confirmation** before order execution. | ✔ | ✔ |
| **04** | System-generated **invoice auto-delivered via Email + WhatsApp** immediately after generation. | ✔ | ✔ |
| **05** | On billing + installation-request generation, **responsibility auto-hands-over to Customer Support** (a task is created). | ✔ | ✔ |
| **06** | Customer feedback + installation coordination completed **before** assigning the order for final installation. | ✔ | (implicit) |
| **07** | Installation visit scheduled **only after site-readiness verification** is complete. | ✔ | ✔ |
| **08** | Paid **extended warranty (+2 yrs)** for UPS & batteries; Onsite/Offsite terms; payment collected **at installation only**, valid only on installation date; optional **3-Year Paid AMC**. Availability/pricing/rules TBC by management. | ✔ | ✔ |
| **09** | Warranty registration + feedback confirmation completed **immediately after installation report** submission. | ✔ | ✔ |
| **10** | Post-installation **courtesy follow-up call within 3–5 days** of warranty registration. | ✔ | (Tab 9) |
| **11** | **Second follow-up call within 40–45 days** from the initial courtesy call. | ✔ | (Tab 9) |
| **12** | **Disaster/emergency broadcast** — automated WhatsApp + Email courtesy messages to affected customers; triggered by Admin / Customer Care. | ✔ | ✔ |
| **13** | **Unboxing video mandatory** for any damage/shortage claim; no video → no claim entertained. Policy sent at dispatch + installation scheduling. | ✔ | ✔ |

---

## C. Consolidated Status Catalogue

All state machines across the platform (`APP` list of statuses per screen).

**Lead Status** (`APP` §2)
`New → Contacted → Requirement Collected → Qualified → Quotation Sent → Negotiation → Won / Lost`

**Quotation Approval** (`APP` §7)
`Draft → Submit for Approval → Approve / Reject (Correction loops back to preparer) → Send to Customer → Convert to Order`

**Order Type** (`APP` §8): `Cash / Credit`

**Payment Status** (`APP` §9 Tab 2)
`Pending · Partially Paid · Paid · Credit Approved · Failed / Rejected`

**Packing Status** (`APP` §9 Tab 5): `Not Started · Packed`

**Dispatch Status** (`APP` §9 Tab 5)
`Pending → Dispatched → In Transit → Delivered`

**Installation Status** (`APP` §9 Tab 7)
`Not Required · Pending · Customer Contacted · Site Readiness Pending · Scheduled · Technician Assigned · In Progress · Completed · Cancelled`

**Service Status** (`APP` §22)
`Open · Assigned · Inspection Pending · Waiting for Customer Approval · Parts Pending · In Progress · Completed · Closed · Cancelled`

**Order-level tracked statuses** (`APP` §8 columns): Payment Status · Invoice Status · Dispatch Status · Installation Status

---

## D. Automated Communications Matrix

Every automated WhatsApp/Email touchpoint, consolidated from `REQ` §11/§12, `APP` §17, and `PROC` Notes.

| Trigger event | Channel(s) | Content | Source |
|---------------|-----------|---------|--------|
| Invoice generated (on billing) | WhatsApp + Email | GST invoice PDF | Note 04, `APP` §17 |
| Warranty registered | WhatsApp + Email | Warranty certificate | `REQ` §11, `APP` §8/§17 |
| Dispatch confirmed | Automated message | Dispatch notification + unboxing-video policy | `ERP`, `APP` §9 Tab 5, Note 13 |
| Installation scheduling | Message | Unboxing-video claim policy | Note 13 |
| Installation reminder | WhatsApp/Email | Reminder | `REQ` §11, `APP` §17 |
| Follow-up reminder | WhatsApp/Email | Reminder | `REQ` §11, `APP` §17 |
| Courtesy call due (3–5 days) | Call + logged | Satisfaction check | Note 10 |
| Second follow-up (40–45 days) | Call + logged | Performance check | Note 11 |
| AMC renewal due | WhatsApp/Email | Renewal reminder | `REQ` §11, `APP` §16/§17 |
| Warranty expiry approaching | WhatsApp/Email | Expiry notification | `REQ` §11, `APP` §17 |
| Natural disaster in area | WhatsApp + Email broadcast | Safety courtesy message (area-filtered, template-based) | Note 12, `APP` §17 |
| Bulk announcement | WhatsApp + Email | Area-wise filtered bulk send | `REQ` §11, `APP` §17 |

---

## E. Requirements → Module Traceability

Every one of the 17 `REQ` categories mapped to where it is implemented in this document. **This is the completeness check that no requirement is dropped.**

| `REQ` # | Requirement category | Implemented in |
|:------:|----------------------|----------------|
| 1 | Inquiry & Lead Management | [1. Inquiry & Lead Management](#1-inquiry--lead-management) |
| 2 | Sales & Quotation Management | [2. Quotation & Sales](#2-quotation--sales) |
| 3 | Inventory & Delivery Integration | [5. Serial Tracking](#5-product-allocation--serial-tracking) + [13. Warehouse & Inventory](#13-warehouse--inventory) |
| 4 | Billing & Invoice Automation | [4. Payment & Invoicing](#4-payment--invoicing) |
| 5 | Workflow Transfer Automation | [4.7 Workflow Transfer](#47-workflow-transfer-automation-req-5) |
| 6 | Customer Support & Coordination | [11. Service / Customer Support](#11-service--customer-support) + [7.3](#73-customer-support-coordination-before-installation-proc) |
| 7 | Installation Management System | [7. Installation](#7-installation) |
| 8 | Warranty Management System | [8. Warranty](#8-warranty) |
| 9 | AMC Management | [9. AMC](#9-amc-annual-maintenance-contracts) |
| 10 | Automated Customer Follow-Up System | [10. Post-Installation Follow-up](#10-post-installation-follow-up) |
| 11 | Automated WhatsApp & Email Communication | [14. Communication & Broadcast](#14-communication--broadcast-automation) |
| 12 | Disaster/Emergency Customer Communication | [14.3 Bulk & Emergency Broadcast](#143-bulk--emergency-broadcast-app-17) |
| 13 | Franchise Management System | [15. Franchise Management](#15-franchise-management) |
| 14 | User Role & Access Control | [16. Team & RBAC](#16-team--role-based-access-control) |
| 15 | Dashboard & Reporting System | [17. Dashboard & Reports](#17-dashboard--reports) |
| 16 | Mobile App Requirements | [19. Technician Mobile App](#19-technician-mobile-app) |
| 17 | Integration Requirements | [18.3 Integration Requirements](#183-integration-requirements-req-17) |

---

## F. Open Items & Decisions To Confirm

Explicit unknowns flagged in the source documents. These must be resolved before / during the build.

| # | Open item | Source | Action needed |
|---|-----------|--------|---------------|
| 1 | **Exact kVA threshold** for Franchise vs Head Office routing (stated as "below/above 10 kVA" but not finalised) | `PROC` Note 01, `APP` Note 01 | *"Discuss with KP Sir."* Confirm the exact number. |
| 2 | **Extended warranty** — availability, pricing, and Onsite/Offsite rules for the paid +2-year UPS/battery warranty | `PROC` Note 08, `APP` Note 08 | Confirmation from **management**. |
| 3 | **3-Year Paid AMC** offer terms (under the same conditions as extended warranty) | `PROC` Note 08 | Management confirmation. |
| 4 | **Firebase** inclusion (push notifications / Firestore) — "suppose in future included" | `APP` 3rd-party | Client decision on whether to include now. |
| 5 | Third-party costs (AWS, Firebase, WhatsApp/WABA, hosting, image storage) are **separate and client-borne** | `APP` exclusions/assumptions | Client to provision & fund accounts/credentials. |
| 6 | Access **credentials & content** required before kickoff (timeline counts 45 business days from receipt) | `APP` Timeline | Client to provide promptly. |

---

## G. Glossary

| Term | Meaning |
|------|---------|
| **UPS4ME** | The client brand — franchise-based UPS & battery sales/service business |
| **SNSKAR** | Author of the internal process/ERP documents ("Sign of Experience, Excellence, Reliability") |
| **Pixels & Grids** | Software vendor building the platform |
| **kVA** | Kilovolt-ampere — UPS capacity unit; drives the franchise-vs-HO routing rule |
| **HO** | Head Office |
| **Exec-01** | HO Executive — first-touch inquiry handler (calls within 1 hour) |
| **Exec-02** | Sales Executive / Sales Team — detailed requirement + quotation |
| **PR** | Purchase Request (internal procurement) |
| **PO** | Purchase Order (to vendor) / customer Purchase Order (order intake) |
| **DC** | Delivery Challan |
| **Company Sales Point** | A Head-Office-owned sales location (peer to a franchise) |
| **AMC** | Annual Maintenance Contract (Paid / 3-Year variants) |
| **WABA** | WhatsApp Business API / Account |
| **GST / IGST / CGST / SGST** | Indian Goods & Services Tax (and its inter/intra-state splits) |
| **DC (report)** | *In install context:* Installation & Commissioning Report |
| **Enquiry Repository** | Central store where all inquiries land (`ERP`) |
| **Onsite / Offsite** | Warranty support classification — service at customer site vs return-to-base |
| **Dual serial tracking** | Linking the **vendor serial** (on inward) to the **UPS4ME serial** (issued to customer) for back-tracking |
| **Retail / Bulk / Institutional** | The three quotation enquiry types |

---

*End of consolidated specification. This document merges: `ERP Detail.pdf`, `UPS4ME Inquiry to Installation Process Flow.pdf`, `UPS4ME Proposal PXLSGRDS-2026-001.pdf`, and `UPS4ME_CRM_Requirements.pdf`.*
