# UPS4ME — Feature Map (spec → status → code → where to test)

> A single index mapping the **consolidated specification** (`UPS4ME_Consolidated_Specification.md`,
> 19 lifecycle modules) to **implementation status**, the **code that backs it**, and **where to see
> it** in the running apps. Use this to plan the remaining work in sections.
>
> Legend: ✅ Done · 🟡 Partial · ⛔ Pending. Paths: backend = `backend/app/…`, mobile = `apps/mobile/lib/…`.
> Roles/logins are the dev accounts (`*@ups4me.dev` / `Test@12345`).

_Last updated: 2026-08-08. Sales→fulfilment integration overhaul: new **Service Manager** role (per-franchise,
head of technicians, holds INSTALL_SCHEDULE); **2-tier stock** (central Product.current_stock → warehouse dispatch →
per-franchise StockLevel; orders decrement; /inventory/demand fulfilment view) — fixes quotation "0 stock"; **lead
requirements** line-items (UPS/Battery + specs, replaces capacity_kva) + "deliver within N days"; **discount-gated
quote approval** (any discount → HO; else sales self-approves); **convert lead→customer auto-creates order+invoice**,
and the invoice is the product source of truth — **installation products are selected from invoice lines** (no manual
product entry anywhere); reassign-owner restricted to HO/admin. Migrations head = b9c0d1e2f3a4._

_Prior — 2026-08-03. Tracker: 89 Done / 15 Pending / 0 Partial. Batches since 07-21:
task/workflow engine + reminders + reports sections + dispatch/delivery (#6,7,16,20,26,27,28,29,57,58,74,75,81,82,83,86);
AMC module (#51-54), warranty certs/on-off-site/extended/expiry (#45,47,48,50), auto post-install
follow-ups (#55,56), installation photos + signature (#41,42)._

---

## Lifecycle modules (spec §1–19)

| # | Spec module | Status | Where to test (login → screen) | Code |
|---|---|---|---|---|
| 1 | Inquiry & Lead Mgmt | ✅ | sales@ → Leads (create/detail); **auto-assign + owner reassign** on lead detail | `models/lead.py`, `services/lead_service.py`, `routers/leads.py`; `features/leads/*` |
| 2 | Quotation & Sales | ✅ | sales@ → Lead → Quotations (**live stock**, **delivery date**, **revisions**, approve → **deviation re-confirm**) | `models/quotation.py` + `quotation_revision.py`, `services/quotation_service.py`; `features/quotations/*` |
| 3 | Order Mgmt | ✅ (**Orders list** + Order detail with all post-sale stage cards; per-order *credit approval* gate ⛔) | dashboard **Orders** card → list → Order detail | `models/order.py`, `services/order_service.py`; `features/orders/*` (`orders_screen.dart`) |
| 4 | Payment & Invoicing | ✅ (GST invoice + PDF); auto Email/WhatsApp send ⛔ | finance@ → Invoices; order detail → Generate/View invoice | `models/invoice.py`, `services/invoice_service.py`, `routers/invoices.py`; `features/invoices/*` |
| 5 | Product Allocation & Serial | 🟡 (serial rule + report serials; dual-serial allocation tab ⛔) | technician → Job → Report (serial) | `installation_service.py` (serial rule), `models/product.py` `is_own_brand` |
| 6 | Packing/Dispatch/Delivery | ✅ (packing/transport/tracking/dates §6.1 + delivery confirmation §6.2; unboxing-video **upload** ⛔) | order → Packing & dispatch + Delivery confirmation cards | `models/order.py` (packing_status/transport/tracking/dispatched_on/expected/received_by/damage/remarks) |
| 7 | Installation | ✅ (+ **site photos + customer signature**) | technician → Jobs → checklist → report (photos/signature) → complete | `models/installation.py` + `installation_media.py`; `features/jobs/*` (`media_section.dart`, `signature_pad.dart`) |
| 8 | Warranty | ✅ (auto-register + **certificate PDF** + **on/off-site** + **extended cover** + **expiry reminders**); auto-share ⛔ | Warranties card → detail → Certificate/Extend/coverage | `models/warranty.py`, `warranty_service.py`; `features/warranties/*` |
| 9 | AMC | ✅ (registration, standard/comprehensive/**3-year**, renewals, visit history, renewal reminders) | AMC card → New/renew/visits | `models/amc.py`, `amc_service.py`, `routers/amc.py`; `features/amc/*` |
| 10 | Post-install Follow-up | ✅ (auto courtesy call +3d & health-check +40d as Tasks; satisfaction rating capture) | job complete → auto follow-up Tasks; service → feedback | `task_service.create_followup_tasks`, `installation_service.complete` |
| 11 | Service / Support | ✅ | support@ → Service (create/assign/lifecycle) | `models/service_request.py`, `service_request_service.py`; `features/service/*` |
| 12 | Procurement | ✅ | warehouse@ → Procurement (PR → approve → order → receive) | `models/purchase_order.py`, `procurement_service.py`, `routers/procurement.py`; `features/procurement/*` |
| 13 | Warehouse & Inventory | ✅ (stock view); vendor-label image / new-labelling ⛔ | warehouse@ → Inventory | `models/stock_level.py`, `inventory_service.py`, `routers/inventory.py`; `features/inventory/*` |
| 14 | Comms & Broadcast | 🟡 (in-app + email + domain events; **WhatsApp** + bulk/disaster broadcast ⛔) | mobile Alerts / web admin → Notifications | `services/notification/*` |
| 15 | Franchise Mgmt | 🟡 (tenancy + franchises; territory/zone + Company Sales Point ⛔) | web admin → Franchises | `models/franchise.py`, `franchise_service.py` |
| 16 | Team & RBAC | ✅ (8 roles, layered enforcement) | web admin → Users; every login | `core/permissions.py`, `deps/auth.py`, `deps/scoping.py` |
| 17 | Dashboard & Reports | ✅ (KPIs + exec/franchise performance + quotation/warranty/invoice sections; CSV export ⛔) | HO/finance → Reports; every dashboard | `services/report_service.py`, `routers/reports.py`; `features/reports/*` |
| 18 | Settings/Masters/Integrations | 🟡 (SMTP + notif config; WhatsApp/GST-format/masters screens ⛔) | web admin → Notifications/SMTP | `routers/admin_settings.py` |
| 19 | Technician Mobile App | ✅ (jobs/checklist/report + **photo upload + signature**); GPS ⛔ | technician login | `features/jobs/*` (`media_section.dart`, `signature_pad.dart`) |
| + | Workflow tasks (SOW §5) | ✅ (generic Task engine: cross-dept assignment, auto-handover on billing, dept summary, overdue monitoring) | Support → Tasks tab; others → dashboard My tasks | `models/task.py`, `services/task_service.py`, `routers/tasks.py`; `features/tasks/*` |

---

## Biggest remaining gaps (the 15 still Pending in the tracker)

- **WhatsApp integration** (#61,93) — the highest-leverage automation gap. Needs a WhatsApp connector in
  `services/notification/connectors/` + WABA config.
- **Auto-sharing of documents** (#23,46,62,63) — auto-send invoice + warranty certificate over email/WhatsApp
  (PDFs already generate on-demand; the send channel is missing).
- **Customer communication tracking** (#32) — a per-customer comms log.
- **Installation reminders** (#64) — a cron nudging upcoming scheduled installs (pattern exists in `reminders.py`).
- **Disaster/bulk broadcast** (#68,69,70,71) — area-wise filtering + emergency broadcasts.
- **Territory / Company Sales Point** master (#73) — zone-based allocation, extends lead auto-assign.
- **GPS/location capture** (#90) in the technician app.
- **Cloud backup** (#97).
- Minor: unboxing-video **upload** (media storage exists as BYTEA now, but video is deferred),
  dual-serial allocation tab, report CSV export, "View order" link on a converted quotation + an Orders list.

---

## Recently delivered (this batch)

| # | Feature | Where to see it |
|---|---|---|
| #4 | Auto lead assignment (least-loaded exec; ≥10 kVA → HO) + owner reassign UI | sales@ → create a lead (no owner) → it auto-assigns; Lead detail shows **Owner** + **Reassign owner** |
| #9 | Live stock during quotation (+ soft over-stock warning) | sales@ → Lead → New quotation → Add product (shows "N in stock"); qty > stock → amber warning |
| #10 | Delivery commitment (quote → order → actual) | quote form **Delivery commitment** date; order detail **Delivery commitment** card (Promised vs Delivered + on-time chip) |
| #12 | Quote revision history | quote detail → **Revision history (N)** |
| #13 | Re-confirmation on quotation deviation | approve a quote → **Request change** → reverts to Submitted, blocks conversion until re-approved |
</content>
