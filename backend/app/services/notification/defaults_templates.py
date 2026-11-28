"""Default message templates for the customer-facing (consumer + share) events.

Only customer events are seeded — internal events keep their per-call code messages
(``context['message']``); editing an internal message creates an override and
"restore to default" deletes that override to revert to the code message.

For WhatsApp, the literal wording is a Meta-approved template referenced by name; our
``meta`` stores the template name/language, the ordered param mapping (→ {{1}},{{2}}…),
and whether a "View document" URL button carries the link. ``body_template`` is a
human-readable reference of that template (see docs/WHATSAPP_SETUP.md).
"""
from __future__ import annotations

from .events import CONNECTOR_EMAIL, CONNECTOR_WHATSAPP, Event


def _wa_name(event_key: str) -> str:
    return "ups4me_" + event_key.replace(".", "_")


# (event_key, wa_param_order, doc_link, wa_reference_body, email_subject, email_html)
_ROWS: list[tuple[str, list[str], bool, str, str, str]] = [
    (Event.CONSUMER_INVOICE_SHARED,
     ["customer_name", "doc_number", "amount", "link"], True,
     "Hi {{1}}, your UPS4ME invoice {{2}} for ₹{{3}} is ready. View it here: {{4}}",
     "Your UPS4ME invoice {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Your invoice <b>{{doc_number}}</b> for ₹{{amount}} is attached. You can also view it online: <a href=\"{{link}}\">View invoice</a>.</p><p>Thank you for choosing UPS4ME.</p>"),
    (Event.SHARE_INVOICE,
     ["customer_name", "doc_number", "amount", "link"], True,
     "Hi {{1}}, your UPS4ME invoice {{2}} for ₹{{3}} is ready. View it here: {{4}}",
     "Your UPS4ME invoice {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Please find your invoice <b>{{doc_number}}</b> for ₹{{amount}} attached, or view it here: <a href=\"{{link}}\">View invoice</a>.</p>"),
    (Event.CONSUMER_RECEIPT_SHARED,
     ["customer_name", "doc_number", "amount"], False,
     "Hi {{1}}, we've received your payment of ₹{{3}} for order {{2}}. Thank you!",
     "Payment received — order {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>We have received your payment of ₹{{amount}} for order <b>{{doc_number}}</b>. Thank you!</p>"),
    (Event.CONSUMER_ORDER_CONFIRMED,
     ["customer_name", "doc_number", "amount"], False,
     "Hi {{1}}, your UPS4ME order {{2}} (₹{{3}}) is confirmed. We'll keep you posted.",
     "Your UPS4ME order {{doc_number}} is confirmed",
     "<p>Dear {{customer_name}},</p><p>Your order <b>{{doc_number}}</b> for ₹{{amount}} is confirmed. We'll notify you as it progresses.</p>"),
    (Event.CONSUMER_DELIVERY_UPDATE,
     ["customer_name", "doc_number", "status", "link"], True,
     "Hi {{1}}, order {{2}} is now {{3}}. Delivery details: {{4}}",
     "Delivery update — order {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Your order <b>{{doc_number}}</b> is now <b>{{status}}</b>. <a href=\"{{link}}\">View the delivery receipt</a>.</p>"),
    (Event.SHARE_DELIVERY_RECEIPT,
     ["customer_name", "doc_number", "link"], True,
     "Hi {{1}}, here is the delivery receipt for order {{2}}: {{3}}",
     "Delivery receipt — order {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Please find the delivery receipt for order <b>{{doc_number}}</b> attached, or view it here: <a href=\"{{link}}\">View receipt</a>.</p>"),
    (Event.CONSUMER_INSTALLATION_DONE,
     ["customer_name", "product_name"], False,
     "Hi {{1}}, installation of your {{2}} is complete. Thank you for choosing UPS4ME!",
     "Installation complete — {{product_name}}",
     "<p>Dear {{customer_name}},</p><p>The installation of your <b>{{product_name}}</b> is complete. Thank you for choosing UPS4ME.</p>"),
    (Event.CONSUMER_WARRANTY_REGISTERED,
     ["customer_name", "product_name", "link"], True,
     "Hi {{1}}, your {{2}} warranty is registered. Certificate: {{3}}",
     "Warranty registered — {{product_name}}",
     "<p>Dear {{customer_name}},</p><p>Your warranty for <b>{{product_name}}</b> is registered. Your certificate is attached, or view it here: <a href=\"{{link}}\">View certificate</a>.</p>"),
    (Event.SHARE_WARRANTY_CERTIFICATE,
     ["customer_name", "product_name", "link"], True,
     "Hi {{1}}, here is your warranty certificate for {{2}}: {{3}}",
     "Your warranty certificate — {{product_name}}",
     "<p>Dear {{customer_name}},</p><p>Please find your warranty certificate for <b>{{product_name}}</b> attached, or view it here: <a href=\"{{link}}\">View certificate</a>.</p>"),
    (Event.CONSUMER_WARRANTY_EXPIRING,
     ["customer_name", "product_name", "date"], False,
     "Hi {{1}}, the warranty on your {{2}} expires on {{3}}. Consider an extension.",
     "Warranty expiring — {{product_name}}",
     "<p>Dear {{customer_name}},</p><p>The warranty on your <b>{{product_name}}</b> expires on <b>{{date}}</b>. Contact us to extend it.</p>"),
    (Event.CONSUMER_AMC_RENEWAL_DUE,
     ["customer_name", "date"], False,
     "Hi {{1}}, your UPS4ME AMC is due for renewal on {{2}}. Get in touch to renew.",
     "AMC renewal due",
     "<p>Dear {{customer_name}},</p><p>Your AMC is due for renewal on <b>{{date}}</b>. Contact us to renew and stay covered.</p>"),
    (Event.CONSUMER_SERVICE_SCHEDULED,
     ["customer_name", "doc_number", "date"], False,
     "Hi {{1}}, your service visit {{2}} is scheduled for {{3}}.",
     "Service visit scheduled — {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Your service visit <b>{{doc_number}}</b> is scheduled for <b>{{date}}</b>.</p>"),
    (Event.CONSUMER_FEEDBACK_REQUEST,
     ["customer_name", "doc_number"], False,
     "Hi {{1}}, how was your recent UPS4ME service ({{2}})? We'd love your feedback.",
     "How did we do? — {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>How was your recent service <b>{{doc_number}}</b>? We'd love your feedback.</p>"),
    (Event.SHARE_QUOTATION,
     ["customer_name", "doc_number", "amount", "link"], True,
     "Hi {{1}}, here is your UPS4ME quotation {{2}} for ₹{{3}}: {{4}}",
     "Your UPS4ME quotation {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Please find your quotation <b>{{doc_number}}</b> for ₹{{amount}} attached, or view it here: <a href=\"{{link}}\">View quotation</a>.</p>"),
    (Event.SHARE_SERVICE_SUMMARY,
     ["customer_name", "doc_number", "link"], True,
     "Hi {{1}}, here is the service summary for {{2}}: {{3}}",
     "Service summary — {{doc_number}}",
     "<p>Dear {{customer_name}},</p><p>Please find the service summary for <b>{{doc_number}}</b> attached, or view it here: <a href=\"{{link}}\">View summary</a>.</p>"),
]


def default_templates() -> list[dict]:
    """Flat list of default template rows (whatsapp + email per customer event)."""
    out: list[dict] = []
    for event_key, wa_order, doc_link, wa_body, email_subject, email_html in _ROWS:
        out.append({
            "event_key": event_key,
            "connector": CONNECTOR_WHATSAPP,
            "locale": "en",
            "subject": None,
            "body_template": wa_body,
            "meta": {
                "template_name": _wa_name(event_key),
                "language": "en",
                "param_order": wa_order,
                "doc_link": doc_link,
            },
        })
        out.append({
            "event_key": event_key,
            "connector": CONNECTOR_EMAIL,
            "locale": "en",
            "subject": email_subject,
            "body_template": email_html,
            "meta": None,
        })
    return out


def default_template(event_key: str, connector: str) -> dict | None:
    """The seed row for one (event, connector), or None (e.g. internal events)."""
    for row in default_templates():
        if row["event_key"] == event_key and row["connector"] == connector:
            return row
    return None
