"""Event registry + the public ``emit`` API that modules call to fire notifications.

A module produces a notification by calling ``emit(event=..., context=...,
audience=...)``. ``emit`` validates the event is registered and enqueues an arq
job so the request returns immediately; the worker resolves routing and delivers.

Adding a new source = add an ``EventSpec`` here and call ``emit``. No dispatcher
changes needed.
"""

from __future__ import annotations

import uuid
from dataclasses import dataclass, field

from app.core.logging import get_logger

log = get_logger(__name__)

# --- Connectors (delivery channels) ---
CONNECTOR_EMAIL = "email"
CONNECTOR_IN_APP = "in_app"
# WhatsApp Business — front-shell only for now (not in ALL_CONNECTORS, so it is
# never dispatched until wired). Used by the seeded CONSUMER routing rules.
CONNECTOR_WHATSAPP = "whatsapp"
ALL_CONNECTORS = (CONNECTOR_EMAIL, CONNECTOR_IN_APP)
# Every channel the dispatcher can actually deliver on (WhatsApp is now wired).
DISPATCHABLE_CONNECTORS = (CONNECTOR_EMAIL, CONNECTOR_IN_APP, CONNECTOR_WHATSAPP)

# Notification audience scope: internal staff vs external consumers (customers).
SCOPE_INTERNAL = "internal"
SCOPE_CONSUMER = "consumer"

# Computed params the dispatcher injects for every event (in addition to context data).
COMPUTED_PARAMS: tuple[tuple[str, str], ...] = (
    ("customer_name", "The customer's name (when the event is about a customer)"),
    ("franchise_name", "The franchise/branch name"),
    ("link", "Public link to the related document (when the event has one)"),
)

# Customer-facing events default to both WhatsApp and Email.
_CUSTOMER_CHANNELS = (CONNECTOR_WHATSAPP, CONNECTOR_EMAIL)
# The common params carried by document/customer events.
_DOC_PARAMS: tuple[tuple[str, str], ...] = (
    ("doc_number", "The document's number/reference"),
    ("amount", "The amount in ₹, where applicable"),
)


@dataclass(frozen=True)
class EventSpec:
    key: str
    source_module: str
    title: str
    description: str
    default_connectors: tuple[str, ...] = ALL_CONNECTORS
    scope: str = SCOPE_INTERNAL
    # Placeholder params available in this event's message templates: (name, description).
    params: tuple[tuple[str, str], ...] = ()
    # The document (DocumentType value) attached/linked for this event, if any.
    document: str | None = None


# --- Event keys (constants — reference these, don't hardcode strings) ---
class Event:
    USER_CREATED = "auth.user_created"
    USER_WELCOME = "auth.user_welcome"
    PASSWORD_CHANGED = "auth.password_changed"
    EMAIL_CHANGED = "auth.email_changed"
    # Sales funnel (leads)
    LEAD_CREATED = "lead.created"
    LEAD_ASSIGNED = "lead.assigned"
    LEAD_WON = "lead.won"
    LEAD_LOST = "lead.lost"
    LEAD_FOLLOWUP_DUE = "lead.followup_due"
    # Quotations
    QUOTE_SUBMITTED = "quotation.submitted"
    QUOTE_APPROVED = "quotation.approved"
    QUOTE_REJECTED = "quotation.rejected"
    QUOTE_RECONFIRMATION_REQUIRED = "quotation.reconfirmation_required"
    # Orders (post-sale spine)
    ORDER_CREATED = "order.created"
    ORDER_PAYMENT_UPDATED = "order.payment_updated"
    ORDER_DISPATCH_UPDATED = "order.dispatch_updated"
    ORDER_HANDOVER = "order.handover"  # billing → customer-support handover
    ORDER_SM_ASSIGNED = "order.sm_assigned"  # direct: order handed to a service manager
    ORDER_LOGISTICS_ASSIGNED = "order.logistics_assigned"  # direct: delivery handed to a logistics exec
    ORDER_ESCALATED = "order.escalated"  # direct: customer support flagged the order for attention
    # Invoices (GST billing)
    INVOICE_GENERATED = "invoice.generated"
    # Procurement + inventory (supply side)
    PROCUREMENT_RAISED = "procurement.raised"
    PROCUREMENT_APPROVED = "procurement.approved"
    PROCUREMENT_ORDERED = "procurement.ordered"
    STOCK_INWARD = "inventory.stock_inward"
    STOCK_DISPATCHED = "inventory.stock_dispatched"  # 2-tier central→franchise push
    STOCK_SHORTAGE = "inventory.stock_shortage"
    # Executive assignment (direct: manager assigns a mobile executive to the field work)
    PROCUREMENT_OBTAIN_ASSIGNED = "procurement.obtain_assigned"  # → warehouse executive
    DISPATCH_EXEC_ASSIGNED = "dispatch.exec_assigned"  # → warehouse executive (ship side)
    DISPATCH_RECEIVE_ASSIGNED = "dispatch.receive_assigned"  # → franchise executive (receive)
    # Dispatch-order lifecycle (each step has a distinct audience → distinct event)
    DISPATCH_REQUESTED = "dispatch.requested"   # franchise → warehouse
    DISPATCH_APPROVED = "dispatch.approved"     # warehouse approved a request
    DISPATCH_SHIPPED = "dispatch.shipped"       # stock in transit to the franchise
    DISPATCH_RECEIVED = "dispatch.received"     # franchise confirmed receipt
    # Installations
    INSTALL_ASSIGNED = "installation.assigned"
    INSTALL_COMPLETED = "installation.completed"
    INSTALL_FOLLOWUP = "installation.followup"  # post-install courtesy-call reminder
    # Warranty
    WARRANTY_REGISTERED = "warranty.registered"
    WARRANTY_EXTENDED = "warranty.extended"
    WARRANTY_EXTENSION_REQUESTED = "warranty.extension_requested"  # → finance/HO to approve
    WARRANTY_EXTENSION_DECIDED = "warranty.extension_decided"      # → the requester
    WARRANTY_EXPIRING = "warranty.expiring"
    WARRANTY_EXPIRED = "warranty.expired"
    # AMC (annual maintenance contracts)
    AMC_REGISTERED = "amc.registered"
    AMC_RENEWED = "amc.renewed"
    AMC_RENEWAL_DUE = "amc.renewal_due"
    AMC_EXPIRED = "amc.expired"
    # Service loop (post-sale support)
    SERVICE_CREATED = "service.created"
    SERVICE_ASSIGNED = "service.assigned"
    SERVICE_COMPLETED = "service.completed"
    SERVICE_FOLLOWUP_DUE = "service.followup_due"
    SPARE_PART_REQUESTED = "service.spare_requested"     # → service manager to approve
    SERVICE_OVERRIDE_REQUESTED = "service.override_requested"  # → service manager to approve
    SUPPORT_CASE_ASSIGNED = "support_case.assigned"  # direct: a support case handed to a CS user

    # --- Consumer events (sent to the CUSTOMER, not staff) — WhatsApp shell ---
    CONSUMER_INVOICE_SHARED = "consumer.invoice_shared"
    CONSUMER_RECEIPT_SHARED = "consumer.receipt_shared"
    CONSUMER_ORDER_CONFIRMED = "consumer.order_confirmed"
    CONSUMER_DELIVERY_UPDATE = "consumer.delivery_update"
    CONSUMER_INSTALLATION_DONE = "consumer.installation_done"
    CONSUMER_WARRANTY_REGISTERED = "consumer.warranty_registered"
    CONSUMER_WARRANTY_EXPIRING = "consumer.warranty_expiring"
    CONSUMER_AMC_RENEWAL_DUE = "consumer.amc_renewal_due"
    CONSUMER_SERVICE_SCHEDULED = "consumer.service_scheduled"
    CONSUMER_FEEDBACK_REQUEST = "consumer.feedback_request"

    # --- Document-share events (staff clicks "Share" → send the doc to the customer) ---
    SHARE_INVOICE = "share.invoice"
    SHARE_QUOTATION = "share.quotation"
    SHARE_DELIVERY_RECEIPT = "share.delivery_receipt"
    SHARE_WARRANTY_CERTIFICATE = "share.warranty_certificate"
    SHARE_SERVICE_SUMMARY = "share.service_summary"


EVENT_REGISTRY: dict[str, EventSpec] = {
    e.key: e
    for e in [
        EventSpec(
            Event.USER_CREATED,
            "auth",
            "New user created",
            "A new user account was created by an administrator.",
        ),
        EventSpec(
            Event.USER_WELCOME,
            "auth",
            "Welcome",
            "Welcome message sent to a newly activated user.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.PASSWORD_CHANGED,
            "auth",
            "Password changed",
            "A user's password was changed.",
        ),
        EventSpec(
            Event.EMAIL_CHANGED,
            "auth",
            "Email changed",
            "A user's email address was changed.",
        ),
        # --- Domain events (in-app only; email stays an admin routing opt-in) ---
        # Recipients are internal staff who read the in-app pane; email needs SMTP
        # configured and would spam worker logs if misconfigured. Good future email
        # candidates: quotation.approved/rejected, order.created.
        EventSpec(
            Event.LEAD_CREATED,
            "lead",
            "New lead",
            "A new lead entered the funnel and needs an owner.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.LEAD_ASSIGNED,
            "lead",
            "Lead assigned to you",
            "A lead was assigned to you.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.LEAD_WON,
            "lead",
            "Lead won",
            "A lead was won and converted to a customer.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.LEAD_LOST,
            "lead",
            "Lead lost",
            "A lead was marked lost.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.LEAD_FOLLOWUP_DUE,
            "lead",
            "Lead follow-up due",
            "A lead assigned to you is due for follow-up.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.QUOTE_SUBMITTED,
            "quotation",
            "Quotation submitted for approval",
            "A quotation was submitted and needs approval.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.QUOTE_APPROVED,
            "quotation",
            "Quotation approved",
            "Your quotation was approved.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.QUOTE_REJECTED,
            "quotation",
            "Quotation rejected",
            "Your quotation was rejected.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.QUOTE_RECONFIRMATION_REQUIRED,
            "quotation",
            "Quotation re-confirmation required",
            "An approved quotation was changed and needs re-approval before it can "
            "be converted to an order.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_CREATED,
            "order",
            "New order",
            "An order was created from a quotation.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_SM_ASSIGNED,
            "order",
            "Order assigned to you",
            "An order was assigned to you to fulfil.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_LOGISTICS_ASSIGNED,
            "order",
            "Delivery assigned to you",
            "An order's delivery was assigned to you to complete.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_ESCALATED,
            "order",
            "Order escalated",
            "Customer support flagged an in-process order that needs your attention.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_PAYMENT_UPDATED,
            "order",
            "Order payment updated",
            "An order's payment status changed.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_DISPATCH_UPDATED,
            "order",
            "Order dispatch updated",
            "An order's dispatch status changed.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.ORDER_HANDOVER,
            "order",
            "Customer handover",
            "An order was billed and is ready for customer handover — coordinate "
            "installation scheduling and ongoing support.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.INVOICE_GENERATED,
            "invoice",
            "Invoice generated",
            "A GST invoice was generated for an order.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.PROCUREMENT_RAISED,
            "procurement",
            "Purchase order raised",
            "A purchase order was raised and needs approval.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.PROCUREMENT_APPROVED,
            "procurement",
            "Purchase order approved",
            "A purchase order was approved for ordering.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.PROCUREMENT_ORDERED,
            "procurement",
            "Purchase order placed",
            "A purchase order was placed with the vendor.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.STOCK_INWARD,
            "inventory",
            "Stock received",
            "Goods were received into inventory.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.STOCK_DISPATCHED,
            "inventory",
            "Stock dispatched to your franchise",
            "The warehouse dispatched stock to your franchise.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.STOCK_SHORTAGE,
            "inventory",
            "Stock shortage",
            "An order was placed against stock the franchise does not have on hand.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.PROCUREMENT_OBTAIN_ASSIGNED,
            "procurement",
            "Stock obtain assigned to you",
            "A purchase order was assigned to you to obtain (inward) into stock.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.DISPATCH_EXEC_ASSIGNED,
            "dispatch",
            "Dispatch assigned to you",
            "A dispatch was assigned to you to ship to the franchise.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.DISPATCH_RECEIVE_ASSIGNED,
            "dispatch",
            "Delivery receipt assigned to you",
            "An incoming dispatch was assigned to you to receive into stock.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.DISPATCH_REQUESTED,
            "dispatch",
            "Stock request raised",
            "A franchise requested stock from the HO warehouse.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.DISPATCH_APPROVED,
            "dispatch",
            "Stock request approved",
            "The warehouse approved a stock request.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.DISPATCH_SHIPPED,
            "dispatch",
            "Stock dispatched to your franchise",
            "Stock is on its way to the franchise.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.DISPATCH_RECEIVED,
            "dispatch",
            "Dispatch received",
            "A franchise confirmed receipt of a dispatch.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.INSTALL_ASSIGNED,
            "installation",
            "Installation assigned to you",
            "An installation job was assigned to you.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.INSTALL_COMPLETED,
            "installation",
            "Installation completed",
            "An installation job was completed.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.INSTALL_FOLLOWUP,
            "installation",
            "Post-install follow-up",
            "An installation completed — schedule the customer courtesy calls.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.WARRANTY_REGISTERED,
            "warranty",
            "Warranty registered",
            "A warranty was registered for a completed installation.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.WARRANTY_EXTENDED,
            "warranty",
            "Warranty extended",
            "A warranty's coverage was extended.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.WARRANTY_EXTENSION_REQUESTED,
            "warranty",
            "Warranty extension requested",
            "An extended-warranty request needs approval.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.WARRANTY_EXTENSION_DECIDED,
            "warranty",
            "Warranty extension decided",
            "Your extended-warranty request was approved or declined.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.WARRANTY_EXPIRING,
            "warranty",
            "Warranty expiring",
            "A warranty is nearing its expiry date.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.WARRANTY_EXPIRED,
            "warranty",
            "Warranty expired",
            "A warranty has expired.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.AMC_REGISTERED,
            "amc",
            "AMC registered",
            "A new annual maintenance contract was registered.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.AMC_RENEWED,
            "amc",
            "AMC renewed",
            "An annual maintenance contract was renewed for a new term.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.AMC_RENEWAL_DUE,
            "amc",
            "AMC renewal due",
            "An annual maintenance contract is nearing expiry and needs renewal.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.AMC_EXPIRED,
            "amc",
            "AMC expired",
            "An annual maintenance contract has expired.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SERVICE_CREATED,
            "service",
            "New service request",
            "A new service request was logged.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SERVICE_ASSIGNED,
            "service",
            "Service request assigned to you",
            "A service request was assigned to you.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SERVICE_COMPLETED,
            "service",
            "Service request completed",
            "A service request was completed.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SERVICE_FOLLOWUP_DUE,
            "service",
            "Service follow-up due",
            "A service request is due for follow-up.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SUPPORT_CASE_ASSIGNED,
            "service",
            "Support case assigned to you",
            "A customer-support case was assigned to you.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SPARE_PART_REQUESTED,
            "service",
            "Spare part requested",
            "A technician requested spare parts on a service — needs approval.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        EventSpec(
            Event.SERVICE_OVERRIDE_REQUESTED,
            "service",
            "Service cost override requested",
            "A service cost override needs a manager's approval.",
            default_connectors=(CONNECTOR_IN_APP,),
        ),
        # --- Consumer events (to the CUSTOMER via WhatsApp + email) ---
        EventSpec(
            Event.CONSUMER_INVOICE_SHARED, "consumer",
            "Invoice shared with customer",
            "Send the GST invoice to the customer after a sale.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS, document="invoice",
        ),
        EventSpec(
            Event.CONSUMER_RECEIPT_SHARED, "consumer",
            "Payment receipt shared",
            "Send a payment receipt to the customer when a payment is recorded.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS,
        ),
        EventSpec(
            Event.CONSUMER_ORDER_CONFIRMED, "consumer",
            "Order confirmation",
            "Confirm the order to the customer once it is placed.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS,
        ),
        EventSpec(
            Event.CONSUMER_DELIVERY_UPDATE, "consumer",
            "Delivery update",
            "Tell the customer when their order is dispatched / delivered.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("status", "The delivery status"),),
            document="delivery_receipt",
        ),
        EventSpec(
            Event.CONSUMER_INSTALLATION_DONE, "consumer",
            "Installation completed",
            "Share the commissioning report + acknowledgement with the customer.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("product_name", "The installed product"),),
        ),
        EventSpec(
            Event.CONSUMER_WARRANTY_REGISTERED, "consumer",
            "Warranty registered",
            "Send warranty details to the customer after registration.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("product_name", "The covered product"),),
            document="warranty_certificate",
        ),
        EventSpec(
            Event.CONSUMER_WARRANTY_EXPIRING, "consumer",
            "Warranty expiring soon",
            "Remind the customer that their warranty is about to expire.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("product_name", "The covered product"), ("date", "The expiry date")),
        ),
        EventSpec(
            Event.CONSUMER_AMC_RENEWAL_DUE, "consumer",
            "AMC renewal reminder",
            "Remind the customer to renew their AMC contract.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("date", "The renewal due date"),),
        ),
        EventSpec(
            Event.CONSUMER_SERVICE_SCHEDULED, "consumer",
            "Service visit scheduled",
            "Notify the customer of an upcoming service/AMC visit.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("date", "The scheduled visit date"),),
        ),
        EventSpec(
            Event.CONSUMER_FEEDBACK_REQUEST, "consumer",
            "Feedback request",
            "Ask the customer for feedback after a completed service.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS,
        ),

        # --- Document-share events (staff "Share" → send the doc to the customer) ---
        EventSpec(
            Event.SHARE_INVOICE, "consumer", "Share: Invoice",
            "Sent when staff shares an invoice with the customer.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS, document="invoice",
        ),
        EventSpec(
            Event.SHARE_QUOTATION, "consumer", "Share: Quotation",
            "Sent when staff shares a quotation with the customer.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS, document="quotation",
        ),
        EventSpec(
            Event.SHARE_DELIVERY_RECEIPT, "consumer", "Share: Delivery receipt",
            "Sent when staff shares a delivery receipt with the customer.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS, document="delivery_receipt",
        ),
        EventSpec(
            Event.SHARE_WARRANTY_CERTIFICATE, "consumer", "Share: Warranty certificate",
            "Sent when staff shares a warranty certificate with the customer.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS + (("product_name", "The covered product"),),
            document="warranty_certificate",
        ),
        EventSpec(
            Event.SHARE_SERVICE_SUMMARY, "consumer", "Share: Service summary",
            "Sent when staff shares a service summary with the customer.",
            default_connectors=_CUSTOMER_CHANNELS, scope=SCOPE_CONSUMER,
            params=_DOC_PARAMS, document="service_summary",
        ),
    ]
}

# Event keys per scope — used to seed/restore the two routing matrices separately.
CONSUMER_EVENT_KEYS = {k for k, s in EVENT_REGISTRY.items() if s.scope == SCOPE_CONSUMER}
INTERNAL_EVENT_KEYS = {k for k, s in EVENT_REGISTRY.items() if s.scope == SCOPE_INTERNAL}


@dataclass
class Audience:
    """Who should receive an event. Resolved to concrete users by the dispatcher."""

    all: bool = False
    roles: list[str] = field(default_factory=list)
    user_ids: list[str] = field(default_factory=list)
    franchise_id: str | None = None  # restrict role-expansion to this franchise

    def to_dict(self) -> dict:
        return {
            "all": self.all,
            "roles": self.roles,
            "user_ids": self.user_ids,
            "franchise_id": self.franchise_id,
        }


async def emit(*, event: str, context: dict, audience: Audience) -> None:
    """Validate + enqueue a notification dispatch job."""
    if event not in EVENT_REGISTRY:
        raise ValueError(f"Unknown notification event: {event}")

    from app.worker.queue import enqueue

    dispatch_id = uuid.uuid4().hex
    await enqueue(
        "dispatch_notification",
        dispatch_id=dispatch_id,
        event_key=event,
        context=context,
        audience=audience.to_dict(),
    )
    log.info("emit %s dispatch=%s", event, dispatch_id)


async def emit_safe(*, event: str, context: dict, audience: Audience) -> None:
    """Best-effort emit for domain call sites.

    Notifications are a side effect: they run *after* the core ``db.commit()``, so a
    failure to enqueue (e.g. Redis down) must never turn a successful write into a 500.
    ``emit`` stays strict (tests assert on it); domain services call this wrapper.
    """
    try:
        await emit(event=event, context=context, audience=audience)
    except Exception:  # noqa: BLE001 — notifications are best-effort
        log.warning("emit_safe: failed to enqueue %s", event, exc_info=True)
