"""Canonical default notification routing — the single source of truth for which
ROLES receive each event, over which connector. Seeded into
``notification_routing_rules`` at bootstrap and re-applied by "Restore defaults".

Only role-based routing lives here. Dynamic recipients (the assignee of a lead /
job / service, the requester of an extension) are delivered from the emit call's
``user_ids`` regardless of the matrix — they are the subject of the event, not a
configurable audience. Franchise scoping is applied at dispatch from the emit's
``franchise_id`` (franchise roles are scoped to it; HO roles are global).

In-app only for now; add ``CONNECTOR_EMAIL`` rules here (or via the admin UI)
to enable email per event.
"""

from __future__ import annotations

from app.core.permissions import Role
from app.services.notification.events import (
    CONNECTOR_EMAIL,
    CONNECTOR_IN_APP,
    CONNECTOR_WHATSAPP,
    CONSUMER_EVENT_KEYS,
    Event,
)

R = Role

# event_key -> list of roles that receive it in-app (the default matrix).
DEFAULT_ROLE_ROUTES: dict[str, list[str]] = {
    Event.USER_CREATED: [R.ADMIN.value],
    # Sales funnel
    Event.LEAD_CREATED: [R.FRANCHISE_MANAGER.value, R.SALES_EXECUTIVE.value, R.CUSTOMER_SUPPORT.value],
    Event.LEAD_WON: [R.FRANCHISE_MANAGER.value],
    Event.LEAD_LOST: [R.FRANCHISE_MANAGER.value],
    # Quotations
    Event.QUOTE_SUBMITTED: [R.HO_EXECUTIVE.value, R.FRANCHISE_MANAGER.value],
    # Orders
    Event.ORDER_CREATED: [R.FRANCHISE_MANAGER.value, R.FINANCE.value, R.HO_EXECUTIVE.value],
    Event.ORDER_PAYMENT_UPDATED: [R.FRANCHISE_MANAGER.value, R.FINANCE.value],
    Event.ORDER_DISPATCH_UPDATED: [R.FRANCHISE_MANAGER.value, R.CUSTOMER_SUPPORT.value],
    Event.ORDER_HANDOVER: [R.CUSTOMER_SUPPORT.value],
    # Invoices
    Event.INVOICE_GENERATED: [R.FRANCHISE_MANAGER.value, R.FINANCE.value, R.HO_EXECUTIVE.value],
    # Procurement + inventory
    Event.PROCUREMENT_RAISED: [R.FINANCE.value, R.HO_EXECUTIVE.value],
    Event.PROCUREMENT_APPROVED: [R.FRANCHISE_MANAGER.value, R.WAREHOUSE_MANAGER.value],
    Event.PROCUREMENT_ORDERED: [R.FRANCHISE_MANAGER.value],
    Event.STOCK_INWARD: [R.WAREHOUSE_MANAGER.value],
    Event.STOCK_DISPATCHED: [R.FRANCHISE_MANAGER.value, R.SALES_EXECUTIVE.value],
    Event.STOCK_SHORTAGE: [R.WAREHOUSE_MANAGER.value],
    # Dispatch-order lifecycle
    Event.DISPATCH_REQUESTED: [R.WAREHOUSE_MANAGER.value],
    Event.DISPATCH_APPROVED: [R.FRANCHISE_MANAGER.value],
    Event.DISPATCH_SHIPPED: [R.FRANCHISE_MANAGER.value],
    Event.DISPATCH_RECEIVED: [R.WAREHOUSE_MANAGER.value],
    # Installations
    Event.INSTALL_COMPLETED: [R.FRANCHISE_MANAGER.value, R.CUSTOMER_SUPPORT.value],
    Event.INSTALL_FOLLOWUP: [R.CUSTOMER_SUPPORT.value],
    # Warranty
    Event.WARRANTY_REGISTERED: [R.WAREHOUSE_MANAGER.value],
    Event.WARRANTY_EXTENDED: [R.CUSTOMER_SUPPORT.value, R.FRANCHISE_MANAGER.value],
    Event.WARRANTY_EXTENSION_REQUESTED: [R.FINANCE.value, R.HO_EXECUTIVE.value],
    Event.WARRANTY_EXPIRING: [R.CUSTOMER_SUPPORT.value, R.FRANCHISE_MANAGER.value],
    Event.WARRANTY_EXPIRED: [R.CUSTOMER_SUPPORT.value, R.FRANCHISE_MANAGER.value],
    # AMC
    Event.AMC_REGISTERED: [R.CUSTOMER_SUPPORT.value, R.SALES_EXECUTIVE.value, R.FRANCHISE_MANAGER.value],
    Event.AMC_RENEWED: [R.CUSTOMER_SUPPORT.value, R.SALES_EXECUTIVE.value, R.FRANCHISE_MANAGER.value],
    Event.AMC_RENEWAL_DUE: [R.CUSTOMER_SUPPORT.value, R.SALES_EXECUTIVE.value, R.FRANCHISE_MANAGER.value],
    Event.AMC_EXPIRED: [R.CUSTOMER_SUPPORT.value, R.SALES_EXECUTIVE.value, R.FRANCHISE_MANAGER.value],
    # Service loop
    Event.SERVICE_CREATED: [R.SERVICE_MANAGER.value, R.CUSTOMER_SUPPORT.value, R.FRANCHISE_MANAGER.value],
    Event.SERVICE_COMPLETED: [R.CUSTOMER_SUPPORT.value, R.FRANCHISE_MANAGER.value],
    Event.SERVICE_FOLLOWUP_DUE: [R.CUSTOMER_SUPPORT.value],
    Event.SPARE_PART_REQUESTED: [R.SERVICE_MANAGER.value],
    Event.SERVICE_OVERRIDE_REQUESTED: [R.SERVICE_MANAGER.value],
    # Direct-only events (LEAD_ASSIGNED, LEAD_FOLLOWUP_DUE, QUOTE_APPROVED,
    # QUOTE_REJECTED, INSTALL_ASSIGNED, SERVICE_ASSIGNED,
    # WARRANTY_EXTENSION_DECIDED) carry no role rule — the emit's user_ids drive them.
}


def default_rules() -> list[dict]:
    """Flatten the internal default map into rule dicts (in-app, role-based)."""
    return [
        {
            "event_key": event_key,
            "channels": [CONNECTOR_IN_APP],
            "target_type": "role",
            "target_role": role,
            "target_user_id": None,
            "is_enabled": True,
        }
        for event_key, roles in DEFAULT_ROLE_ROUTES.items()
        for role in roles
    ]


def consumer_default_rules() -> list[dict]:
    """One default rule per CONSUMER/SHARE event — deliver to the customer over both
    WhatsApp and Email. target_type='customer' means "the customer the event is about",
    resolved from the emit context at send time."""
    return [
        {
            "event_key": key,
            "channels": [CONNECTOR_WHATSAPP, CONNECTOR_EMAIL],
            "target_type": "customer",
            "target_role": None,
            "target_user_id": None,
            "is_enabled": True,
        }
        for key in sorted(CONSUMER_EVENT_KEYS)
    ]
