# UPS4ME — Lead → Installation Flow & Approval Matrix

_A short reference for how work moves end-to-end, and who approves what under which conditions._
_Roles: **Admin, HO Executive, Finance, Warehouse, Franchisee, Sales Executive, Service Manager (SM), Customer Support, Technician.** HO roles (Admin/HO Exec/Finance/Warehouse) have no franchise; the rest are franchise-scoped._

---

## Part 1 — The end-to-end flow

### 1. Lead
- **Who:** Sales Exec, Franchisee, Customer Support, or HO Exec creates the lead. Auto-assigned to the least-loaded eligible owner (HO Exec can reassign).
- **Stages:** New → Contacted → Qualified → Quotation Sent → Negotiation → **Won** / Lost.
- **Follow-ups:** anyone on the lead schedules/reschedules/completes them. A follow-up entered at lead creation now appears in the follow-ups list.
- **Locks:** once **converted**, new follow-ups and new quotations are disabled on that lead.

### 2. Quotation
- **Who:** Sales/Franchisee/HO (`quote:manage`) raise a quote from inside the lead (or for an existing customer).
- **Stages:** Draft → Submitted → Sent → **Approved** (or reverted for amendment → new revision).
- A deviation reverted to Submitted must be **re-approved** before it can convert.

### 3. Convert (Lead → Customer + Order)
- **Condition (enforced):** the **Convert** button appears only when the lead is **Won AND a quotation is Approved**.
- **Who:** `quote:manage` holder.
- **What happens:** creates/links the Customer, creates the Order, and immediately tries to fulfil the "+ invoice" promise:
  - **Pre-tagged stock is auto-consumed.** If the franchise's already-serialised (tagged) stock covers every own-brand unit, the invoice is **generated automatically** — no manual step.
  - If stock is untagged or short, the order stops at the **serial checkpoint** (below).

### 4. Order → Serial checkpoint (the unskippable serialisation point)
- **Who:** Franchisee, SM, HO Exec, Admin (`order:manage`). Sales has view-only (`order:read`).
- **Rule:** every own-brand unit needs a UPS4ME serial before the invoice generates.
  - **Tagged stock** is auto-filled (tagged units are always picked first).
  - **Untagged units** are serialised **right here in the order screen** — typing a serial **tags that inventory unit system-wide**.
- On completion the invoice is generated and the allocated units become **sold**.

### 5. Payment
- **Who:** Finance, SM, Franchisee (`order:payment`). Records partial/full payments against the invoice.

### 6. Dispatch & Delivery (fulfilment)
- **Warehouse → Franchise stock** is serial-tracked. Warehouse **sends** stock (auto-picking units, **tagged first**) or a **Franchisee requests** it (warehouse fulfils).
- **Untagged units** can be serialised at dispatch (warehouse) and at receiving (franchisee). A compact **Products summary** shows every unit's serials (untagged flagged) at both steps.
- Delivery is marked dispatched → received; installation unlocks only **after delivery**.

### 7. Installation
- **Who schedules:** SM or HO Exec, only after the order is delivered.
- **Technician** runs: site checklist → commissioning report (per-product readings) → **≥4 site photos** → **customer signature**. Completing it closes the installation.

### 8. Warranty
- Registered off the sale (manufacturer + optional vendor cover). A shareable warranty certificate can be minted.
- **Extended warranty** requests are approved by **Finance / HO Exec**.

### 9. Post-sale Service (SOW §22)
- **Support** raises a service request: customer → their order → products → coverage/charge preview → confirm address → submit.
- **SM** reviews and **assigns a technician** (no auto-assign).
- **Technician:** checklist → commissioning report (issue/fix + readings + ≥2 photos) → finalize → **service invoice + summary**.
- **Spare parts** flow through the same procurement→dispatch→inventory chain (see matrix).

### 10. AMC
- Contract registered against the customer/product; scheduled visits consume the plan; a service visit under an active AMC is ₹0 and consumes a visit.

---

## Part 2 — Who approves what, and under what condition

| # | Action / gate | Approver / actor | Condition to proceed |
|---|---|---|---|
| 1 | Assign / reassign lead owner | Auto-assign; **HO Exec** reassigns | Lead is live (not won/lost) |
| 2 | **Approve quotation** | `quote:manage` — Sales, Franchisee, HO Exec, Admin | Quote is Submitted/Sent; reverted quotes need re-approval |
| 3 | **Convert lead → order** | `quote:manage` holder | Lead **Won** **and** a quotation **Approved** |
| 4 | **Serialise order + generate invoice** | Franchisee, SM, HO Exec, Admin (`order:manage`) | Every own-brand unit has a UPS4ME serial (tagged stock auto-fills; untagged tagged here) |
| 5 | Record payment | Finance, SM, Franchisee (`order:payment`) | Invoice exists |
| 6 | Schedule installation | SM, HO Exec | Order **delivered** |
| 7 | Complete installation | Technician | Checklist done + readings + **≥4 photos** + customer **signature** |
| 8 | **Approve extended warranty** | **Finance / HO Exec** | Extension requested |
| 9 | **Approve purchase order** | **Finance / HO Exec** (Franchisee self-approves their own PO) | Warehouse/Franchisee raised it (**Warehouse cannot approve its own** — separation of duties) |
| 10 | Order PO to vendor / receive stock | **Warehouse** (`procurement:fulfill`) | PO is **Approved** → order → receive (serials **optional** → untagged) |
| 11 | **Serialise (tag) untagged stock** | Warehouse (HO stock) / Franchisee (own stock) | Anytime, on any in-stock/in-transit unit they own (UPS4ME mandatory, vendor optional) |
| 12 | Dispatch stock to franchise | **Warehouse** (send) / **Franchisee** (request → warehouse fulfils) | HO on-hand available; auto-pick prefers **tagged** first |
| 13 | Assign service technician | **Service Manager** | Service request is open |
| 14 | **Approve / fulfil spare-part request** | **Service Manager** (`spare_part:approve`) | Technician requested; approve → fulfil consumes franchise stock |
| 15 | **Accept faulty return → Faulty stock** | **Service Manager** | Return has **≥2 photos** |
| 16 | Fixed / Discard faulty part | **Franchisee** (`faulty:manage`) | Item is in the Faulty bucket |
| 17 | **Approve service cost override** | **Service Manager** | Fires **only** when the technician overrides the auto-computed total |
| 18 | Finalise service (invoice + summary) | Technician | Commissioning report finalised; coverage resolved |
| 19 | Configure service charge / spare-part discounts | **Admin / HO** (web admin) | — |

**Coverage rule (service charge, best coverage wins):** any product under active **warranty → ₹0**; else under active **AMC → ₹0 + consume a visit**; else the configurable **normal service charge**. Spare-part billing per part = `price × (1 − discount%)`, discount chosen by the coverage.

**Serialisation checkpoints (skippable except the last):** Procurement (skip → untagged) → Warehouse inventory (tag anytime) → Dispatch (tag, tagged picked first) → Receiving/Franchise inventory (tag anytime) → **Order creation (unskippable; tags untagged system-wide).**
