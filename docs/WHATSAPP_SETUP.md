# WhatsApp Business Cloud API — Setup Guide

This guide walks you end to end through obtaining WhatsApp Business Cloud API
credentials from Meta and entering them into UPS4ME so the app can send
customer-facing WhatsApp messages (invoices, order confirmations, delivery
updates, warranty/AMC reminders, service updates, and document shares).

You do **not** need to be a developer to follow this. Every screen name and
button is spelled out. Set aside about an hour for the Meta side, plus template
approval time (usually minutes to a few hours).

> **How UPS4ME talks to WhatsApp.** The app sends **pre-approved template
> messages** through the official Meta Cloud API. For each notification it
> POSTs to
> `https://graph.facebook.com/v21.0/{phone_number_id}/messages`
> with your access token as a `Bearer` token, referencing a template **by
> name** and filling that template's body variables (`{{1}}`, `{{2}}`, …) in a
> fixed order. Business-initiated messages on WhatsApp **must** use templates
> that Meta has approved in advance — you cannot send free-form marketing/utility
> text to customers. That is why [Section 8 (Message Templates)](#8-message-templates--the-critical-section)
> is the most important part of this guide.

---

## Table of contents

1. [Prerequisites](#1-prerequisites)
2. [Create a Meta App](#2-create-a-meta-app)
3. [Add the WhatsApp product](#3-add-the-whatsapp-product)
4. [Get the Phone Number ID and WABA ID](#4-get-the-phone-number-id-and-waba-id)
5. [Access tokens (temporary vs permanent)](#5-access-tokens-temporary-vs-permanent)
6. [The webhook verify token](#6-the-webhook-verify-token)
7. [Register a real business phone number and raise limits](#7-register-a-real-business-phone-number-and-raise-limits)
8. [Message templates — the critical section](#8-message-templates--the-critical-section)
9. [Enter everything into UPS4ME](#9-enter-everything-into-ups4me)
10. [Troubleshooting](#10-troubleshooting)
- [Appendix A: Credential mapping cheat sheet](#appendix-a-credential-mapping-cheat-sheet)

---

## 1. Prerequisites

Before you touch UPS4ME, make sure you have all three of these:

1. **A personal Meta (Facebook) account.** You use it to sign in to the Meta
   for Developers portal and Business Manager. It does not have to be your
   business page — just an account you control.
2. **A Meta Business account (Business Manager / Meta Business Suite).** Create
   one at <https://business.facebook.com> if you do not have one. This is the
   container that owns your app, your WhatsApp Business Account (WABA), your
   phone numbers, and your system users.
3. **A verified business.** In Business Settings → **Business Info** →
   **Security Center**, complete **Business Verification** (you upload documents
   proving the business is real — e.g. incorporation certificate, GST/utility
   bill).

   > **Why verification matters:** Until your business is verified you can only
   > message the handful of **test recipient numbers** you register in the app,
   > and your daily messaging limit stays capped. Verification is what lets you
   > message real customers and request higher tiers (1K / 10K / 100K / unlimited
   > messages per day). You can build and test everything below *before*
   > verification finishes; you just cannot message real customers until it does.

---

## 2. Create a Meta App

The **App** is the technical credential holder. Its **App ID** and **App
Secret** map directly to two UPS4ME fields.

1. Go to <https://developers.facebook.com> and log in with your Meta account.
2. Top-right menu → **My Apps** → **Create App**.
3. When asked *"What do you want your app to do?"*, choose the option that
   enables WhatsApp / business messaging. On the current portal this is the
   **Business** app type (older wording: *"Business"* → *Other*). Select
   **Business** and click **Next**.
4. Fill in:
   - **App name** — e.g. `UPS4ME Notifications` (internal only; customers never
     see it).
   - **App contact email**.
   - **Business Account** — select the Meta Business account from
     [Section 1](#1-prerequisites). Attaching the app to your business now saves
     you a step later.
5. Click **Create App** (you may be asked to re-enter your password).

### Where to find the App ID → UPS4ME `app_id`

After the app is created you land on its dashboard. The **App ID** is shown at
the top of the page and under **App settings → Basic**. Copy it.

- **UPS4ME field:** *Meta App ID* → stored as `app_id`.

### Where to find the App Secret → UPS4ME `app_secret`

1. Left sidebar → **App settings** → **Basic**.
2. Find **App Secret** and click **Show** (you may need to re-enter your
   password). Copy the revealed value.

- **UPS4ME field:** *App secret* → stored as `app_secret`.

> Treat the App Secret like a password. UPS4ME stores it encrypted and never
> displays it again — the form just shows *"set — leave blank to keep"* once
> saved.

---

## 3. Add the WhatsApp product

1. On the app dashboard, find the **Add products to your app** list (or left
   sidebar). Locate **WhatsApp** and click **Set up**.
2. When prompted, select (or create) the **WhatsApp Business Account (WABA)**
   the app should use. If you created the app under your business, Meta usually
   offers to create a WABA automatically — accept it.
3. You now land on **WhatsApp → API Setup** (sometimes labeled *Getting
   Started* / *Quickstart*). This page is where you get almost everything else.

### The Meta test phone number (for development)

Meta gives every new app a **free test phone number** (a `+1 555…` style
number shown on the API Setup page as *"From"*). Use it to send test messages
before you connect a real number.

### Add up to 5 recipient test numbers

On the same **API Setup** page, under **To** / **Recipient phone number**,
click **Manage phone number list** and add the numbers you want to test with
(your own phone, a colleague's, etc.). You can register **up to 5** recipient
numbers.

- Each recipient must reply to a confirmation, or you accept the test prompt.
- **In test mode you can send free-form messages to these 5 numbers without any
  template approval** — handy for a quick end-to-end sanity check. Once you move
  to a real number and real customers, only **approved templates** work
  (see [Section 8](#8-message-templates--the-critical-section)).

---

## 4. Get the Phone Number ID and WABA ID

Both live on the **WhatsApp → API Setup** page.

### Phone Number ID → UPS4ME `phone_number_id`

Under the **From** dropdown (the sending number — the test number now, your real
number later) Meta shows a **Phone number ID**. This is a long numeric string —
**not** the phone number itself. Copy it.

- **UPS4ME field:** *Phone number ID* → stored as `phone_number_id`.

> This is the value the app puts into the send URL:
> `https://graph.facebook.com/v21.0/{phone_number_id}/messages`. If it is wrong,
> nothing sends.

### WhatsApp Business Account (WABA) ID → UPS4ME `business_account_id`

On the same page, look for **WhatsApp Business Account ID** (shown near the
Phone number ID, or in **Business Settings → Accounts → WhatsApp accounts →**
your WABA). Copy the numeric ID.

- **UPS4ME field:** *WhatsApp Business Account ID* → stored as
  `business_account_id`.

---

## 5. Access tokens (temporary vs permanent)

The **access token** is the secret UPS4ME sends as `Authorization: Bearer …` on
every message. There are two kinds.

### 5a. Temporary token (testing only)

The **API Setup** page shows a **Temporary access token** valid for **24
hours**. Copy it to do a quick test. It **expires the next day**, after which
sends fail with an auth error — so do **not** use it for production.

- **UPS4ME field:** *Access token* → stored as `access_token`.

### 5b. Permanent token via a Business System User (recommended)

For production you want a token that does not expire. Create a **System User**
in Business Settings and generate a token for it.

1. Go to **Business Settings** (<https://business.facebook.com/settings>).
2. Left sidebar → **Users** → **System Users**.
3. Click **Add**, give it a name (e.g. `ups4me-whatsapp-bot`), set the role to
   **Admin** (or **Employee** — Admin is simplest), and create it.
4. With the system user selected, click **Assign assets** (or **Add Assets**):
   - Under **Apps**, select your UPS4ME app and toggle **Manage app / Full
     control**.
   - Under **WhatsApp accounts**, select your WABA and toggle **Full control**.
   - Save.
5. Still on the system user, click **Generate new token**.
   - **App:** choose your UPS4ME app.
   - **Token expiration:** choose **Never**.
   - **Permissions (scopes):** tick **both** of these — they are required:
     - `whatsapp_business_messaging`
     - `whatsapp_business_management`
   - Click **Generate token**.
6. Meta shows the token **once**. Copy it immediately and store it safely.

- **UPS4ME field:** *Access token* → stored as `access_token` (replaces the
  temporary one).

> If either scope is missing, sends fail with a *permissions / insufficient
> scope* error (see [Troubleshooting](#10-troubleshooting)). If you ever suspect
> the token leaked, generate a new one here and update UPS4ME; the old token
> keeps working until you revoke it.

---

## 6. The webhook verify token

The **verify token** is **an arbitrary secret string that you invent yourself**.
It is not issued by Meta. Its only job is to let Meta and your backend prove
they agree when Meta first calls your webhook: you type the *same* string into
Meta's webhook config and into the UPS4ME form, and Meta echoes it back during
verification.

- Pick any hard-to-guess string, e.g. `ups4me_wh_9f3a7c21b8` (letters/digits,
  no spaces). A password generator is fine.
- **UPS4ME field:** *Webhook verify token* → stored as `verify_token`.

### Do you need webhooks at all?

**For outbound sending — the entire purpose of this integration — webhooks are
optional.** UPS4ME only *sends* template messages; it does not require inbound
webhooks to do that. You can leave the webhook unconfigured on Meta's side and
still send everything in [Section 8](#8-message-templates--the-critical-section).

Set up the webhook only if you later want delivery/read receipts or inbound
customer replies:

1. **WhatsApp → Configuration** → **Webhook** → **Edit**.
2. **Callback URL:** your backend's webhook endpoint (ask your ops team for the
   exact path on `erpapi.ups4me.com`).
3. **Verify token:** paste the *same* string you put in UPS4ME's *Webhook verify
   token* field.
4. Click **Verify and save**. Subscribe to the `messages` field if you want
   inbound events.

Even when unused, it is fine (and tidy) to fill the `verify_token` field in
UPS4ME so it is ready if you enable webhooks later.

---

## 7. Register a real business phone number and raise limits

The test number is throwaway. To message real customers you attach a real phone
number to your WABA and register it.

1. **WhatsApp → API Setup** (or **Phone numbers**) → **Add phone number**.
2. Enter your business **display name** (this is what customers see as the
   sender; Meta reviews it — it must reasonably match your business, e.g.
   `UPS4ME`) and business details.
3. Choose the number. It must be a real number that can **receive an SMS or
   voice call** for verification, and must **not** already be active on a normal
   WhatsApp/WhatsApp Business app. (If it is, delete that WhatsApp account first.)
4. Meta sends a code by SMS or call → enter it to **verify** the number.
5. Once verified, the number appears in the **From** dropdown with its own
   **Phone number ID** — **use this new Phone Number ID** in UPS4ME (it is
   different from the test number's ID).

### Messaging limits and quality

- New numbers start in a lower **messaging tier** (e.g. 250 → 1K unique
  customers/day). As you send successfully and maintain a good **quality
  rating** (shown per number under **WhatsApp → Overview / Insights**), Meta
  automatically raises the tier (1K → 10K → 100K → unlimited).
- **Business verification** ([Section 1](#1-prerequisites)) is required to move
  beyond the initial cap. To request a higher tier or restore limits after a
  quality dip, use **WhatsApp Manager → Phone numbers → your number → Messaging
  limits**.
- Keep the quality rating green: only message customers who expect it, use the
  right template category, and avoid spammy content.

---

## 8. Message templates — the critical section

**Business-initiated WhatsApp messages must use a template that Meta has
approved in advance.** UPS4ME references each template **by name** and sends it
a fixed, ordered list of body variables. So for every customer/share event the
app can fire, you must create a template in Meta with:

- the **exact template name** the app expects (e.g. `ups4me_share_invoice`),
- language **English** (language code **`en`**),
- category **Utility**, and
- a body containing **exactly the right number of variables** `{{1}}…{{n}}`,
  where **`{{k}}` means the k-th UPS4ME parameter** in the table below.

> ### The one rule that must never be broken
> UPS4ME fills the template's variables **strictly by position**: it sends
> parameter #1 into `{{1}}`, #2 into `{{2}}`, and so on, in the order shown in
> the tables below. **The count and order of `{{n}}` in your Meta template must
> match exactly.** If they don't:
> - too few/too many variables → Meta rejects the send (parameter-count error),
> - variables in the wrong order → the customer sees the invoice number where
>   the amount should be, the link where the name should be, etc.
>
> The surrounding wording is up to you, but the **easiest and safest choice is
> to paste the reference body text below verbatim**, because it already places
> each `{{n}}` correctly. If Meta objects to your wording, you may re-word the
> static text **as long as you keep the same `{{n}}` variables in the same
> numbered order**.

### How to create each template

1. Go to **WhatsApp Manager** (<https://business.facebook.com/wa/manage/>) →
   **Message Templates** (or in the app: **WhatsApp → Manage templates**).
2. Click **Create template**.
3. Set:
   - **Category:** **Utility** (these are transactional — invoices, order/service
     updates. Do **not** pick Marketing.)
   - **Name:** the exact name from the table (lowercase, underscores — Meta
     requires this format anyway).
   - **Language:** **English** → this must resolve to code **`en`** (the app
     sends `language.code = "en"`). Do **not** use *English (US) / en_US*, or the
     send will not find the template.
4. In the **Body** box, paste the reference body text from the table. Meta shows
   each `{{1}} {{2}} …` as a variable and asks for a **sample value** for each —
   provide any realistic example (suggested samples are in the notes below) so
   the reviewer can preview it.
5. **Do not add a URL button for the document link.** In UPS4ME the link is sent
   as a **plain body text variable** (WhatsApp auto-links URLs in body text), not
   as a media header or button. Just include the `{{n}}` for the link in the
   body exactly as shown. No header, no buttons are required.
6. Submit. Approval for Utility templates is usually quick (often minutes, up to
   ~24h). You can watch status (Pending → Approved / Rejected) in **Message
   Templates**. The app can only send a template once it is **Approved**.

Repeat for **all 15 templates** below. (Several events intentionally share the
same wording but each still needs its **own** template under its own name.)

### 8.1 Template definitions (create every row)

For every template: **Category = Utility**, **Language = English (`en`)**. The
right-hand column shows what each numbered variable is filled with — the source
of truth for the `{{n}}` order.

| # | Template name (exact) | Body text (paste as-is) | Variable → UPS4ME parameter |
|---|---|---|---|
| 1 | `ups4me_consumer_invoice_shared` | `Hi {{1}}, your UPS4ME invoice {{2}} for ₹{{3}} is ready. View it here: {{4}}` | `{{1}}`=customer name · `{{2}}`=invoice/doc number · `{{3}}`=amount (₹) · `{{4}}`=document link |
| 2 | `ups4me_share_invoice` | `Hi {{1}}, your UPS4ME invoice {{2}} for ₹{{3}} is ready. View it here: {{4}}` | `{{1}}`=customer name · `{{2}}`=invoice/doc number · `{{3}}`=amount (₹) · `{{4}}`=document link |
| 3 | `ups4me_consumer_receipt_shared` | `Hi {{1}}, we've received your payment of ₹{{3}} for order {{2}}. Thank you!` | `{{1}}`=customer name · `{{2}}`=order/doc number · `{{3}}`=amount (₹) |
| 4 | `ups4me_consumer_order_confirmed` | `Hi {{1}}, your UPS4ME order {{2}} (₹{{3}}) is confirmed. We'll keep you posted.` | `{{1}}`=customer name · `{{2}}`=order/doc number · `{{3}}`=amount (₹) |
| 5 | `ups4me_consumer_delivery_update` | `Hi {{1}}, order {{2}} is now {{3}}. Delivery details: {{4}}` | `{{1}}`=customer name · `{{2}}`=order/doc number · `{{3}}`=delivery status · `{{4}}`=document link |
| 6 | `ups4me_share_delivery_receipt` | `Hi {{1}}, here is the delivery receipt for order {{2}}: {{3}}` | `{{1}}`=customer name · `{{2}}`=order/doc number · `{{3}}`=document link |
| 7 | `ups4me_consumer_installation_done` | `Hi {{1}}, installation of your {{2}} is complete. Thank you for choosing UPS4ME!` | `{{1}}`=customer name · `{{2}}`=product name |
| 8 | `ups4me_consumer_warranty_registered` | `Hi {{1}}, your {{2}} warranty is registered. Certificate: {{3}}` | `{{1}}`=customer name · `{{2}}`=product name · `{{3}}`=document link |
| 9 | `ups4me_share_warranty_certificate` | `Hi {{1}}, here is your warranty certificate for {{2}}: {{3}}` | `{{1}}`=customer name · `{{2}}`=product name · `{{3}}`=document link |
| 10 | `ups4me_consumer_warranty_expiring` | `Hi {{1}}, the warranty on your {{2}} expires on {{3}}. Consider an extension.` | `{{1}}`=customer name · `{{2}}`=product name · `{{3}}`=expiry date |
| 11 | `ups4me_consumer_amc_renewal_due` | `Hi {{1}}, your UPS4ME AMC is due for renewal on {{2}}. Get in touch to renew.` | `{{1}}`=customer name · `{{2}}`=renewal due date |
| 12 | `ups4me_consumer_service_scheduled` | `Hi {{1}}, your service visit {{2}} is scheduled for {{3}}.` | `{{1}}`=customer name · `{{2}}`=service/doc number · `{{3}}`=scheduled date |
| 13 | `ups4me_consumer_feedback_request` | `Hi {{1}}, how was your recent UPS4ME service ({{2}})? We'd love your feedback.` | `{{1}}`=customer name · `{{2}}`=service/doc number |
| 14 | `ups4me_share_quotation` | `Hi {{1}}, here is your UPS4ME quotation {{2}} for ₹{{3}}: {{4}}` | `{{1}}`=customer name · `{{2}}`=quotation/doc number · `{{3}}`=amount (₹) · `{{4}}`=document link |
| 15 | `ups4me_share_service_summary` | `Hi {{1}}, here is the service summary for {{2}}: {{3}}` | `{{1}}`=customer name · `{{2}}`=service/doc number · `{{3}}`=document link |

**Watch these easy mistakes (they come straight from the app's variable order):**

- **Rows 3 and 4 differ.** In `ups4me_consumer_receipt_shared` (row 3) the
  amount is `{{3}}` and it *appears before* the order number `{{2}}` in the
  sentence — that is intentional. The numbering still follows the parameter
  order (name, order number, amount), **not** the left-to-right reading order.
  Keep `{{3}}` and `{{2}}` exactly where the reference text puts them.
- The **document link is always the last variable** in rows that have one
  (`{{4}}` in rows 1, 2, 5, 14; `{{3}}` in rows 6, 8, 9, 15). It is a plain body
  variable — no button.
- `₹` is **literal text** in the template. The amount variable carries only the
  number (e.g. `12,500`), so the customer sees `₹12,500`.

**Suggested sample values** when Meta asks (any realistic value works):
customer name → `Rahul Sharma`; doc/order/invoice/quotation/service number →
`INV-2026-0142`; amount → `12,500`; status → `Shipped`; product name →
`UPS4ME 5kVA Online UPS`; date → `15 Sep 2026`; link →
`https://erp.ups4me.com/d/abc123`.

> **If Meta rejects a body that ends with a variable.** A few templates end on a
> link/date variable. If the reviewer flags "template cannot end with a
> variable", append a short static sentence *after* the last `{{n}}` (e.g.
> `… {{4}} Thank you.`). This is safe — the app only supplies the variable
> **values**, so extra static text never breaks anything **as long as you do not
> add, remove, or reorder any `{{n}}`**.

---

## 9. Enter everything into UPS4ME

Once you have the five Meta values (App ID, WABA ID, Phone Number ID, Access
Token, App Secret) and your chosen verify token, and your templates are
**Approved**:

1. Sign in to the UPS4ME web admin at <https://erp.ups4me.com> as an
   administrator.
2. Go to **Admin → Notifications** (the **Notification Service** page).
3. Open the **WhatsApp** tab. You'll see the **WhatsApp Business API** card.
4. Fill the fields (each maps to exactly one Meta value):

   | UPS4ME field (form label) | Paste this Meta value | Stored as |
   |---|---|---|
   | **Meta App ID** | App dashboard → App settings → Basic → **App ID** | `app_id` |
   | **WhatsApp Business Account ID** | WhatsApp → API Setup → **WhatsApp Business Account ID** (WABA) | `business_account_id` |
   | **Phone number ID** | WhatsApp → API Setup → **Phone number ID** of the *From* number (use the **real** number's ID in production) | `phone_number_id` |
   | **Webhook verify token** | The arbitrary secret you invented ([Section 6](#6-the-webhook-verify-token)) | `verify_token` |
   | **Access token** | The **permanent** System User token ([Section 5b](#5b-permanent-token-via-a-business-system-user-recommended)) | `access_token` (write-only, encrypted) |
   | **App secret** | App settings → Basic → **App Secret** | `app_secret` (write-only, encrypted) |

   - **Access token** and **App secret** are **write-only**: once saved they show
     *"set — leave blank to keep"* and a masked placeholder. To change them, type
     a new value; leave blank to keep the stored one.
5. Turn on the **Active** toggle. The connector only sends when this is on — if
   it is off, the app treats WhatsApp as disabled and skips it.
6. Click **Save settings**. You should see *"WhatsApp settings saved"*.

From now on, whenever a customer/share event fires (and the routing rule for
that event includes the WhatsApp channel — see **Admin → Notifications →
Routing**), UPS4ME sends the matching approved template to the customer's phone
via the official Cloud API using these credentials.

> **Tip:** Do a live test by triggering one event to a number you control — e.g.
> use a document **Share** action to send an invoice/quotation to a test
> customer whose phone is one of your registered test recipients (or any real
> number once you're on the real phone number). Confirm the message arrives and
> the variables land in the right places.

---

## 10. Troubleshooting

| Symptom / error | Likely cause | Fix |
|---|---|---|
| **"Template name does not exist in the translation" / template not found** | The template isn't approved yet, the **name** doesn't match exactly, or the **language** is `en_US` instead of `en`. | Confirm the template is **Approved** in WhatsApp Manager, the name matches the [Section 8 table](#81-template-definitions-create-every-row) character-for-character, and its language is **English (`en`)`**. |
| **"Number of parameters does not match" / parameter count error** | Your Meta template has a different number of `{{n}}` variables than the app sends. | Edit the template so it has **exactly** the variable count in the table (e.g. 4 for `ups4me_share_invoice`), numbered `{{1}}…{{n}}` with no gaps. |
| **Variables in the wrong place** (name where amount should be, etc.) | The `{{n}}` order in Meta doesn't match the app's parameter order. | Re-check the *Variable → parameter* column and reorder the `{{n}}` in your template body to match. Remember rows 3/4's deliberate `{{3}}`-before-`{{2}}`. |
| **Cannot message a customer / "outside the 24-hour window" / #131047** | You're trying to send a **non-template** message, or template sending is blocked. Business-initiated messages **must** be templates; free-form replies are only allowed within 24h of the customer's last message. | Always send via an **approved template** (the app already does this). Free-form only works to the 5 test recipients in dev, or inside a live 24h customer-service window. |
| **Sends only reach a few numbers** | You're still on the **test number** / business not verified, so only the 5 registered test recipients receive messages. | Register a **real phone number** ([Section 7](#7-register-a-real-business-phone-number-and-raise-limits)) and complete **business verification** ([Section 1](#1-prerequisites)); update the **Phone number ID** in UPS4ME. |
| **Auth errors / "Error validating access token" / #190 / token expired** | You used the **24-hour temporary token**, or a token was revoked/regenerated. | Generate a **permanent System User token** ([Section 5b](#5b-permanent-token-via-a-business-system-user-recommended)) and paste it into **Access token**. |
| **"Insufficient permission" / scope error** | The token is missing a required scope. | Regenerate the System User token with **both** `whatsapp_business_messaging` **and** `whatsapp_business_management` ticked. |
| **Nothing sends at all** | The **Active** toggle is off, or `phone_number_id` / `access_token` is blank in UPS4ME. | Turn on **Active**, and confirm Phone number ID and Access token are saved. The connector errors out as "not configured or inactive" otherwise. |
| **Invalid phone / message not delivered to a customer** | The recipient number isn't valid E.164, or the customer has no WhatsApp. | See the phone-number note below. Confirm the customer's stored phone is correct and on WhatsApp. |
| **Customer got the message but the ₹ amount looks odd** | The `amount` value carries the number only; `₹` is literal in the template. | Ensure the template's static text has `₹` before the amount variable, exactly as in the reference body. |

### Phone number formatting and the `+91` default

UPS4ME normalizes each recipient number to **E.164** (digits only) before
sending, defaulting the country code to **India (+91)**:

- Non-digits are stripped and any leading `0` removed.
- A bare **10-digit** local number is automatically prefixed with **`91`** (e.g.
  `98765 43210` → `919876543210`).
- Numbers that already include a country code are sent as-is (digits only).

So Indian mobile numbers can be stored as plain 10-digit numbers. For customers
in **other countries**, store the number **with its full country code** (the
`+91` default only applies to bare 10-digit numbers). If messages to non-Indian
customers fail, that missing country code is the first thing to check.

---

## Appendix A: Credential mapping cheat sheet

| UPS4ME field | Backend key | Where in Meta |
|---|---|---|
| Meta App ID | `app_id` | App dashboard / App settings → Basic → **App ID** |
| WhatsApp Business Account ID | `business_account_id` | WhatsApp → API Setup → **WABA ID** |
| Phone number ID | `phone_number_id` | WhatsApp → API Setup → **Phone number ID** (of the *From* number) |
| Access token | `access_token` | Business Settings → System Users → **Generate token** (permanent; scopes `whatsapp_business_messaging` + `whatsapp_business_management`) |
| App secret | `app_secret` | App settings → Basic → **App Secret** → *Show* |
| Webhook verify token | `verify_token` | Any secret **you invent** (matched in Meta's webhook config if you enable webhooks) |
| Active | `is_active` | UPS4ME toggle — must be **on** to send |

**Reference — how the app calls Meta:** `POST
https://graph.facebook.com/v21.0/{phone_number_id}/messages` with header
`Authorization: Bearer {access_token}` and a `type: "template"` body that names
the template, sets `language.code = "en"`, and supplies the ordered body
variables. Graph API version: **v21.0**.
