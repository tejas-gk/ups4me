# UPS4ME Platform — Codebase Walkthrough

> A CRM + ERP platform for **UPS4ME**, a company that sells, installs, and services
> UPS (uninterruptible power supply) systems through a head office and a network of
> franchises. This document maps what is implemented today and how the pieces connect.
>
> _Last mapped: 2026-07-16, at commit `3e084ea`._

---

## 1. The big picture

The repo is a monorepo with three deployable surfaces plus infra:

```
apps/
  mobile/     Flutter (Android + iOS) — the OPERATIONAL app: the field/CRM/ERP workflows
  web/        Next.js admin panel     — the CONTROL PLANE: identity, franchises, notif config
backend/      FastAPI + Postgres + Redis + arq worker — the single source of truth
docs/         Client requirement docs (SOW PDFs/docx) + this walkthrough
infra/        nginx config + .env examples
docker-compose.yml   Deploys db, redis, api, worker, web together
```

**The most important architectural fact:** the two front-ends do *different jobs*, they are
not two views of the same thing.

- **Web (`apps/web`) = head-office administration / control plane.** It only does:
  Dashboard, **Users** (provisioning across all 8 roles), **Franchises** (branch directory),
  **Notifications** (routing rules + SMTP config), and **Profile**. It does *not* expose the
  sales/installation/service workflows.
- **Mobile (`apps/mobile`) = the actual CRM + ERP operation.** The whole business workflow —
  leads → quotations → orders → installations → warranties → service tickets — lives here,
  with role-specific tabs for technicians, customer support, and the sales funnel.
- **Backend (`backend`) = the brain.** Both front-ends are thin clients over the same
  FastAPI at `/api/v1`. All business rules, state machines, permissions, and tenancy live
  server-side.

Everything is multi-tenant by **franchise**. Head-office (HO) roles see across all franchises;
franchise roles are locked to their own.

---

## 2. How it's deployed (`docker-compose.yml` + `infra/`)

Five services from one compose file:

| Service | Image | Purpose | Host port |
|---|---|---|---|
| `db` | `postgres:17-alpine` | primary datastore | `127.0.0.1:55432` (dev only) |
| `redis` | `redis:7-alpine` | rate-limit, refresh-token store, notification dedup, arq queue | `127.0.0.1:63790` (dev only) |
| `api` | `ups4me-backend` (`command: api`) | FastAPI | `127.0.0.1:8100:8000` |
| `worker` | `ups4me-backend` (`command: worker`) | arq worker (emails, notification dispatch) | — |
| `web` | `ups4me-web` | Next.js | `127.0.0.1:3100:3000` |

`api` and `web` are published only on localhost; a **host nginx** (see `infra/nginx.sh`) terminates
TLS and proxies the public domains. Domains come from backend settings:
- API: `erpapi.ups4me.com`
- Frontend (web): `erp.ups4me.com`

Env comes from `infra/.env.backend` and `infra/.env.apps.web` (examples committed, real files gitignored).
The mobile app points at the API via `--dart-define=API_BASE_URL` (default is the Android-emulator
loopback `http://10.0.2.2:8100/api/v1`).

---

## 3. Roles & tenancy (the spine everything hangs off)

Defined once in [`backend/app/core/permissions.py`](../backend/app/core/permissions.py) and mirrored
in `apps/web/lib/types.ts` and `apps/mobile/lib/data/models/role.dart`.

**8 roles**, split into two tenancy classes:

- **Head-office roles** (`franchise_id` is `NULL`, see ALL franchises):
  `admin`, `ho_executive`, `finance`, `warehouse`
- **Franchise roles** (`franchise_id` required, scoped to own franchise):
  `franchisee`, `sales_executive`, `customer_support`, `technician`

Franchise binding is optional for every role: `franchise_id = NULL` means the account
sees all franchises; a set `franchise_id` scopes it to that branch.

**Permissions** are fine-grained `resource:action` strings (`Perm` enum) mapped to roles in a
code-defined `ROLE_PERMISSIONS` matrix. Highlights:

| Role | What it can do |
|---|---|
| `admin` | everything (all perms) |
| `ho_executive` | operates the funnel across all franchises: leads/quotes/orders manage+assign, quote **approve**, customers, products, service assign. Not a technician (no `install:update`/`service:update`). |
| `finance` | read-only: `franchise:read`, `order:read` |
| `warehouse` | `install:read`, product read/manage, `franchise:read` |
| `franchisee` | like `ho_executive` but scoped to own franchise; can approve quotes |
| `sales_executive` | leads/quotes/orders manage (no quote approve), customers, service assign — own franchise |
| `customer_support` | same perm set as sales_executive; **owns the post-sale service loop** |
| `technician` | `install:read/update`, `service:read/update` only — works their own jobs/visits |

**Enforcement is layered:**
1. **Route guards** — `require_perm(Perm.X)` / `require_roles(...)` FastAPI deps (`deps/auth.py`).
2. **Row scoping** — `deps/scoping.py`: `scope_query` filters list queries by franchise;
   `assert_can_access` blocks cross-franchise IDOR on get/update/delete; `resolve_franchise_for_create`
   makes `franchise_id` server-authoritative.
3. **"Technician owns their own"** — installation/service/warranty services further restrict
   technicians to rows where `technician_id == self`, returning **404 (not 403)** for others so
   existence isn't leaked.
4. **DB constraints** — FK/referential integrity (including cascade/set-null on user delete).

Front-ends also gate by role (web `navForRole`, mobile `destinationsFor` + role-gated Riverpod
providers that don't even fetch when the role shouldn't) — but that's UX; the backend is the
real authority.

---

## 4. The business workflow (the heart of the system)

This is the end-to-end lifecycle. Each arrow is an implemented transition with its own state
machine, mostly driven from the **mobile** app.

```
LEAD ──convert──> CUSTOMER
  │                   │
  └─> QUOTATION ──convert──> ORDER ──schedule──> INSTALLATION JOB ──complete──> WARRANTY
                                                        │                          │
                                                        └──────────> SERVICE REQUEST (ticket)
```

### 4.1 Leads (sales funnel) — `models/lead.py`, `lead_service.py`
- Entry point of the funnel. `lead_number` like `LD-00001`. Carries source, application type,
  `capacity_kva`, assignee, follow-up date.
- **Status machine** (`LeadStatus`): `new → contacted → requirement_collected → qualified →
  quotation_sent → negotiation → won` (terminal), with `lost` reachable from any live state and
  `lost → new` re-open. `won`/`convert` creates a **Customer** (`converted_customer_id`).
- **Routing hint:** `capacity_kva >= 10` → head office, else franchise. _(The 10 kVA threshold is
  flagged in code as pending client confirmation.)_
- Mobile: Leads tab (sales-funnel roles) → list/create/detail; advance status, mark lost/reopen,
  convert-to-job.

### 4.2 Quotations — `models/quotation.py`, `quotation_service.py`
- Built from **line items** (product picker; unit price, qty, discount%, GST%). Totals
  (`subtotal`/`discount_total`/`gst_total`/`total`) recomputed server-side with `ROUND_HALF_UP`.
  `quote_number` like `QT-00001`, optionally tied to a lead.
- **Status machine** (`QuotationStatus`): `draft → submitted → approved → sent → converted`
  (terminal), with `rejected` and `expired`. Only `draft`/`rejected` are editable.
- **Approve/reject require `quote:approve`** (admin, ho_executive, franchisee) — enforced in the
  service, not just the route. sales_executive can build/submit but not approve.
- Mobile: reached from the Lead detail screen.

### 4.3 Orders (post-sale spine) — `models/order.py`, `order_service.py`
- Created via `create_from_quote` **only from an `approved` or `sent` quote**; flips the quote to
  `converted`; resolves-or-creates the Customer. `order_number` like `ORD-00001`.
- Has **three independent stage fields**, each its own enum:
  - `payment_status`: `pending → partial → paid`
  - `dispatch_status`: `pending → dispatched → delivered`
  - `installation_status`: `not_required | pending → scheduled → completed`
- `schedule_installation` creates the linked **InstallationJob** and sets `installation_status=scheduled`
  (guards against double-scheduling).
- Mobile: Order detail screen with three stage cards; schedule installation.

### 4.4 Installation jobs — `models/installation.py`, `installation_service.py`
- The technician's on-site flow. Linked to a customer and (optionally) an order; assigned to a technician.
- **Status machine** (`JobStatus`): `assigned → site_verified → in_progress → report_submitted →
  completed`, plus `on_hold` and `cancelled`.
- Auto-advances: completing the **checklist** advances `assigned → site_verified`; saving the
  **commissioning report** advances `in_progress → report_submitted`.
- A **JobChecklistItem** set (6 default items) is seeded lazily on first access.
- An **InstallationReport** (1:1) captures voltages, load%, battery backup, serials, warranty months.
- **`complete()` auto-registers a Warranty** (requires report + full checklist).
- Mobile: Jobs tab (technician) → detail with a 4-step stepper → Checklist screen → Report screen → Complete.

### 4.5 Warranties — `models/warranty.py`, `warranty_service.py`
- **Auto-created** when a job completes. `start_date = today`, `end_date = start + warranty_months`.
  Carries the UPS4ME serial, product, coverage months, status (`active` by default).
- **Read-only** registry: `GET /warranties` (`install:read`). Technicians only see warranties for
  jobs they installed.

### 4.6 Service requests (post-sale support, "SOW §22") — `models/service_request.py`, `service_request_service.py`
- Support tickets raised against a customer, optionally linking product/order/warranty (auto-derives
  `warranty_status`). `service_number` like `SR-00001`. Carries type, category, source, priority,
  inspection/estimate/approval, billing, and feedback (rating) fields.
- **Status machine** (`ServiceStatus`): `open → assigned → inspection_pending → waiting_approval →
  parts_pending → in_progress → completed → closed`, plus `cancelled`. `completed` stamps `completed_at`.
- Mobile: Service tab (customer_support + technician). Support creates/assigns tickets; technicians
  do the visit (inspect → estimate → work → complete). Transition verbs are generated routes:
  `/inspect /estimate /approve /parts /start /complete /close /cancel`.

---

## 5. Backend anatomy (`backend/app`)

FastAPI + async SQLAlchemy (asyncpg) + Redis + arq. Everything mounts under `/api/v1`.

```
core/         config (pydantic-settings), permissions (RBAC matrix), security (JWT/argon2),
              crypto (Fernet for stored secrets), exceptions, logging
db/           Base, mixins (UUID pk + timestamps), async session, redis client
deps/         auth (get_current_user, require_perm/roles), scoping (tenancy)
models/       SQLAlchemy models (one per domain entity, see §4 + notifications/audit)
schemas/      Pydantic request/response DTOs
routers/      HTTP endpoints (thin; delegate to services)
services/     business logic + state machines + the notification subsystem
seed/         idempotent startup bootstrap
worker/       arq worker + queue helpers
```

### Endpoint surface (all under `/api/v1`)
- `auth` — login (rate-limited), **refresh with rotation + reuse/theft detection**, logout,
  verify-email, set-password (activate + auto-login), forgot/reset-password, `GET /auth/me`
- `profile` — self: get/patch, change-password, change-email (any authenticated user)
- `users` — admin provisioning: list/create/get/patch/deactivate/resend-verification/revoke-sessions
- `franchises` — list (scoped)/create/get/patch
- `customers` — list/create
- `leads` — list/create/get/patch, assign, transition, convert(→customer)
- `products` — list/create/get/patch (**global master data, not franchise-scoped**)
- `quotations` — list/create/get/patch, transition (perm split manage vs approve)
- `orders` — list/create(from-quote)/get/patch, schedule-installation
- `installations` — list/create/get, technicians, assign, start, hold, checklist(get/put), begin,
  report(get/put), complete
- `service_requests` (`/services`) — list/create/get/patch, technicians, assign, + generated
  transition verbs
- `warranties` — list (read-only)
- `notifications` — self-service inbox: list, unread-count, mark-read, read-all
- `admin_settings` (`/admin`) — SMTP config + test, notification events, routing-rule CRUD,
  template CRUD (all gated by `notification_config:manage`)
- `health` — `/health`, `/ready` (DB + Redis), no auth

### Auth & security details
- JWT access (15 min) + refresh (14 days). Refresh tokens are stored in Redis with **rotation,
  reuse detection, and family revocation** (theft protection). One-time tokens (verify/set-pw/reset)
  also Redis-backed.
- Passwords: argon2 (with rehash-on-login). Login is rate-limited per IP+email.
- Stored secrets (SMTP password) encrypted with Fernet (`SECRET_ENCRYPTION_KEY`).

### Notification subsystem (`services/notification/`)
Event-driven, decoupled, worker-delivered:
- Modules call `emit(event, context, audience)` → validates against the code **event registry** →
  enqueues an arq `dispatch_notification` job → request returns immediately.
- The **worker's dispatcher** resolves recipients from (a) the emit's explicit audience and
  (b) admin-configured **routing rules**, renders **Jinja2 templates** (sandboxed), and delivers
  via connectors: **`email`** (aiosmtplib) and **`in_app`** (DB rows). Redis `SETNX` gives
  idempotency so arq retries never double-send.
- Admins configure routing (event → connector → role/user) and SMTP from the **web panel**.
- **Current state:** the registry only has 4 **auth** events (`user_created`, `user_welcome`,
  `password_changed`, `email_changed`), and only `auth.user_created` is actually emitted today.
  The domain modules (leads/orders/service/etc.) do **not** emit notifications yet — this is an
  obvious extension point.

### Startup seeding (`seed/bootstrap.py`, idempotent)
1. Superadmin (`admin`, null franchise) from `SUPERADMIN_EMAIL`/`_PASSWORD` env if no admin exists.
2. Sync the 4 notification events into the DB catalog.
3. One default routing rule: `auth.user_created → in_app → role:admin`.

No franchises, products, or other users are seeded.

### Data model notes
- All models use UUID PKs + `created_at`/`updated_at`.
- Status enums are **app-layer only** (stored as strings; no Postgres enum types) — validated in
  services.
- `AuditLog` model exists but **nothing writes to it yet** (wired for future use).
- Migrations: Alembic, 7 revisions tracing the build order (initial → installation → leads →
  products/quotations → orders → service_requests).

---

## 6. Mobile app anatomy (`apps/mobile`)

Flutter, **Riverpod 3** state, **go_router** routing, **dio** HTTP, secure-storage tokens.

```
lib/
  app/        app.dart (MaterialApp.router), router.dart (go_router), nav.dart (role tabs),
              providers.dart (ALL Riverpod providers)
  core/       config, network (dio_client + interceptor, api_error), storage (token_store),
              theme (tokens + app_theme), util
  data/       repositories (one per domain) + models/ (plain Dart, fromJson/toJson)
  features/   one folder per surface: auth, overview, jobs, leads, customers, quotations,
              orders, service, warranties, notifications, profile, shell
  common/     shared UI (AppCard, StatusPill, avatars, buttons) + logo
```

### Networking & session
- `ApiClient` wraps dio with a single `_AuthInterceptor`: injects `Bearer` access token, and on
  `401` runs a **single-flight rotating refresh-then-retry-once** (using a bare dio to avoid
  interceptor re-entry); on refresh failure it clears tokens and expires the session.
- `sessionProvider` (`AsyncNotifier<User?>`) is the auth state: `null`=signed out, `data`=signed in,
  `loading`=bootstrapping. Drives the router's redirects via a `refreshListenable`.
- Tokens persist in Keychain/Keystore via `flutter_secure_storage`.

### Role-based navigation (`nav.dart` → `destinationsFor(role)`)
| Role group | Bottom tabs |
|---|---|
| Technician | Dashboard · **Jobs** · **Service** · Alerts · Profile |
| Customer support | Dashboard · **Service** · **Customers** · Alerts · Profile |
| Sales funnel (admin, ho_executive, sales_executive, franchisee) | Dashboard · **Leads** · **Customers** · Alerts · Profile |
| Finance / warehouse | Dashboard · Alerts · Profile (minimal — no CRM screens yet) |

Detail screens (`/jobs/:id`, `/leads/:id`, `/services/:id`, `/quotations/:id`, `/orders/:id`) are
pushed **full-screen outside the shell**. Each domain has repositories + models mirroring the
backend schemas 1:1 and role-gated providers that skip fetching when the role doesn't apply.

### Screens by feature
- **overview** — role-specific dashboards (technician job counts, support ticket counts, sales lead
  counts, HO/admin aggregate + "users by role" chart).
- **jobs** — technician install flow (list → detail stepper → checklist → report → complete→warranty).
- **leads** — sales funnel (list/create/detail, status advance, convert to job, embedded quotations).
- **quotations** — line editor from product catalog, approval funnel, convert to order.
- **orders** — payment/dispatch/installation stage cards, schedule installation.
- **service** — support creates/assigns tickets; technician does the visit + report.
- **customers** — read-only book (won leads auto-become customers).
- **warranties** — auto-registered warranty registry + detail.
- **notifications** — inbox with unread badge, mark-read/all.
- **profile** — profile/security/appearance (theme + accent color, synced to backend).

### Theming
Design tokens (`tokens.dart`) are ported 1:1 from the web app's `globals.css` (same palette, accent
presets, radii) so mobile and web look consistent. Theme mode and accent color are user preferences
stored on the backend `User` and applied live.

---

## 7. Web admin panel anatomy (`apps/web`)

Next.js 16 (App Router) + React 19 + TanStack Query v5 + shadcn/ui (Radix + Tailwind v4).

> ⚠️ `apps/web/AGENTS.md` warns this is a **newer Next.js with breaking changes** vs training data
> (e.g. `proxy.ts` replaces `middleware.ts`, `params`/`cookies()` are async). Read
> `node_modules/next/dist/docs/` before writing web code.

### Structure
- **`(auth)` group** — centered card: `/login`, `/forgot-password`, `/reset-password`,
  `/set-password`, `/verify-email`.
- **`(dashboard)` group** — `AppShell` (sidebar + topbar): `/` (Overview), `/admin/users`,
  `/admin/franchises`, `/admin/notifications` (Routing + SMTP tabs), `/profile`.
- **Nav gating** (`lib/nav.ts`): Users & Notifications → `admin` only; Franchises → HO roles;
  Dashboard/Profile → everyone.

### The BFF proxy pattern (how web talks to the API)
The browser **never** calls FastAPI directly. Tokens live in **httpOnly cookies** and are injected
server-side:
- Browser → same-origin Next route handler → FastAPI.
- `app/api/proxy/[...path]/route.ts` — catch-all that forwards to the API with the access token,
  and on **401 does one silent refresh + retry**, re-setting cookies.
- `app/api/auth/*/route.ts` — login/logout/set-password/forgot/reset/verify; login & set-password
  store the returned token pair in cookies.
- `lib/auth/refresh.ts` coalesces concurrent refreshes (dedup inflight promise), like the mobile
  interceptor.
- `proxy.ts` (Next 16 middleware replacement) gates routes on presence of the refresh cookie only;
  real authz is the backend's job.
- Cookies: `ups_at` (access, httpOnly), `ups_rt` (refresh, httpOnly), `ups_accent`/`ups_theme`
  (non-httpOnly, for flash-free SSR theming).

### Feature components (`components/features/`)
- **auth** — LoginForm, ForgotForm, SetPasswordForm (set/reset modes), VerifyEmail.
- **overview** — StatCards + admin-only Recharts "users by role" bar chart.
- **users** — searchable DataTable, create dialog (all 8 roles; blank password → emailed
  set-password link), status badges, resend/deactivate.
- **franchises** — DataTable + admin-only create dialog.
- **notifications-admin** — RoutingManager (routing matrix, per-rule enable/delete, add rule) +
  SmtpForm (STARTTLS/SSL, send-test).
- **profile** — Profile/Security/Appearance tabs (theme + accent, live-applied).
- **shell** — AppShell, Sidebar, Topbar, NotificationBell (popover inbox), ProfileMenu, ThemeToggle.

---

## 8. Build history (what the previous developer did, in order)

From git (`e0014dd` → `3e084ea`, 28 commits). The pattern is: backend module, then the matching
mobile UI.

1. **Foundation** — monorepo scaffold (backend + web + infra), Flutter scaffold, config/models/repos,
   app shell + auth screens, web admin (users/franchises/notifications/profile) with the BFF proxy.
2. **Installation domain** — customers, technician jobs, on-site checklist, commissioning report,
   **warranty auto-register**; technician mobile screens; warranties read-only endpoint + tab.
3. **Sales funnel** — leads module + convert-to-customer; role-aware mobile nav + leads/customers/dispatch.
4. **Quotations** — product catalog + quotation approval funnel; mobile line editor + approval UI.
5. **Orders** — convert-quote-to-order + post-sale stages + installation link; mobile order screens.
6. **HO Executive** — expanded permissions so HO can operate the funnel across franchises.
7. **Service/support (SOW §22)** — tickets, funnel, technician assign; mobile Service tab for
   support + technician.

So the platform today is a **working vertical slice of the whole quote-to-cash-to-service lifecycle**,
operated from mobile, administered from web, on a franchise-multi-tenant FastAPI backend.

---

## 9. Known gaps & loose ends (as of this mapping)

- **Notifications are barely wired to the domain.** Only 4 auth events exist and only
  `auth.user_created` is emitted. Leads/quotes/orders/installs/service fire **no** notifications yet.
- **`AuditLog` is dead weight** — model exists, no writes.
- **Finance & warehouse roles have almost no UI** — minimal mobile shell, and web only gives them
  the franchises list. Their real workflows aren't built.
- **Mobile Warranty tab is unreachable** — `/warranty` → `WarrantiesScreen` is wired in the router
  and `warrantiesProvider` is populated, but no role's `destinationsFor` includes a Warranty
  destination. (It's reachable in code but not from the bottom nav.)
- **The 10 kVA lead-routing threshold** is a placeholder pending client confirmation.
- **Products are global, not franchise-scoped** — intentional (shared catalog), worth remembering
  when reasoning about tenancy.
- **Web exposes none of the operational workflows** — if the business wants desktop lead/order/service
  management, that's greenfield.

---

## 10. Where to look first (quick index)

| I want to understand… | Start here |
|---|---|
| Roles & permissions | `backend/app/core/permissions.py` |
| Tenancy/scoping | `backend/app/deps/scoping.py`, `deps/auth.py` |
| A workflow's rules | `backend/app/services/<domain>_service.py` (state machines live here) |
| The data model | `backend/app/models/<entity>.py` |
| API surface | `backend/app/routers/<domain>.py` + `apps/web/lib/api/endpoints.ts` |
| Mobile wiring | `apps/mobile/lib/app/providers.dart` (all providers), `router.dart`, `nav.dart` |
| Web ↔ API bridge | `apps/web/app/api/proxy/[...path]/route.ts`, `lib/auth/` |
| Deploy | `docker-compose.yml`, `infra/` |
| Business requirements | `docs/` (SOW PDFs/docx — the client's source of truth) |
</content>
</invoke>
