"""Roles, tenancy scope classification, and the RBAC permission matrix."""

from __future__ import annotations

from enum import StrEnum


class Role(StrEnum):
    ADMIN = "admin"
    HO_EXECUTIVE = "ho_executive"
    FINANCE = "finance"
    # Supply side: the manager plans/approves on web; the executive fulfils on mobile.
    WAREHOUSE_MANAGER = "warehouse_manager"
    WAREHOUSE_EXECUTIVE = "warehouse_executive"
    # Franchise side: the manager runs the branch on web; the executive does
    # inventory + receives dispatches on mobile.
    FRANCHISE_MANAGER = "franchise_manager"
    FRANCHISE_EXECUTIVE = "franchise_executive"
    # Brand-shop operator: same franchise-scoped field permissions as the
    # franchise executive.
    SHOP_EXECUTIVE = "shop_executive"
    # Handles the delivery process of orders end-to-end (mobile, assigned per order).
    LOGISTICS_EXECUTIVE = "logistics_executive"
    SALES_EXECUTIVE = "sales_executive"
    SERVICE_MANAGER = "service_manager"
    CUSTOMER_SUPPORT = "customer_support"
    TECHNICIAN = "technician"


# Head-office roles normally see across ALL franchises. Any role may now be
# created unbound (franchise_id NULL = all franchises) or bound to one franchise.
HO_ROLES: frozenset[Role] = frozenset(
    {
        Role.ADMIN,
        Role.HO_EXECUTIVE,
        Role.FINANCE,
        Role.WAREHOUSE_MANAGER,
        Role.WAREHOUSE_EXECUTIVE,
    }
)
# Franchise-level roles are scoped to their own franchise when franchise_id is set;
# unbound instances see across all franchises. service_manager is the branch
# head-of-technicians.
FRANCHISE_ROLES: frozenset[Role] = frozenset(
    {
        Role.FRANCHISE_MANAGER,
        Role.FRANCHISE_EXECUTIVE,
        Role.SHOP_EXECUTIVE,
        Role.LOGISTICS_EXECUTIVE,
        Role.SALES_EXECUTIVE,
        Role.SERVICE_MANAGER,
        Role.CUSTOMER_SUPPORT,
        Role.TECHNICIAN,
    }
)
def is_ho_role(role: Role | str) -> bool:
    return Role(role) in HO_ROLES


# --- Delegated user management -------------------------------------------------
# Which roles each role may CRUD in the user admin. Admin manages everyone; the
# managers below get a narrow, franchise-locked slice so they can staff their own
# team without reaching anyone else's. Enforced in user_service (create / update /
# deactivate / delete / list) and mirrored in apps/web/lib/rbac.ts.
# User provisioning is a SUPERADMIN-only job (the user was explicit: new users,
# warehouses and franchises are admin-level). Admin is not listed here because
# it holds every USER_* perm outright; everyone else manages nobody.
MANAGEABLE_ROLES: dict[Role, frozenset[Role]] = {}



def manageable_roles(role: Role | str) -> frozenset[Role]:
    """Roles this role may create/update/deactivate/delete. Admin manages every role."""
    r = Role(role)
    if r == Role.ADMIN:
        return frozenset(Role)
    return MANAGEABLE_ROLES.get(r, frozenset())


def can_manage_role(actor_role: Role | str, target_role: Role | str) -> bool:
    return Role(target_role) in manageable_roles(actor_role)


def is_delegated_user_manager(role: Role | str) -> bool:
    """A non-admin role with a restricted user-management slice — their user list is
    filtered to the roles they can actually manage."""
    return Role(role) in MANAGEABLE_ROLES


# --- Permissions -----------------------------------------------------------
# Fine-grained "resource:action" strings. The matrix is code-defined (versioned,
# auditable); can migrate to DB-backed custom roles later without API changes.

class Perm(StrEnum):
    USER_CREATE = "user:create"
    USER_READ = "user:read"
    USER_UPDATE = "user:update"
    USER_DEACTIVATE = "user:deactivate"
    USER_DELETE = "user:delete"
    FRANCHISE_MANAGE = "franchise:manage"
    FRANCHISE_READ = "franchise:read"
    NOTIFICATION_CONFIG = "notification_config:manage"
    # Installation / customer domain
    CUSTOMER_READ = "customer:read"
    CUSTOMER_MANAGE = "customer:manage"
    INSTALL_READ = "install:read"
    INSTALL_UPDATE = "install:update"
    INSTALL_ASSIGN = "install:assign"
    INSTALL_SCHEDULE = "install:schedule"  # create/schedule an install job (HO/service-manager)
    # Sales funnel (leads)
    LEAD_READ = "lead:read"
    LEAD_MANAGE = "lead:manage"
    LEAD_ASSIGN = "lead:assign"
    # Product catalog (global master data)
    PRODUCT_READ = "product:read"
    PRODUCT_MANAGE = "product:manage"
    # Admin-configurable end-user product types + global settings (GST etc.)
    PRODUCT_TYPE_MANAGE = "product_type:manage"
    SETTINGS_MANAGE = "settings:manage"
    # Quotations
    QUOTE_READ = "quote:read"
    QUOTE_MANAGE = "quote:manage"
    QUOTE_APPROVE = "quote:approve"
    # Orders (post-sale spine)
    ORDER_READ = "order:read"
    ORDER_MANAGE = "order:manage"
    ORDER_PAYMENT = "order:payment"  # record/read payments (finance + full-control roles)
    ORDER_SERIALIZE = "order:serialize"  # tag order unit serials + trigger the auto-invoice
    #   (sales who converted the quote, plus the order handlers)
    ORDER_ASSIGN = "order:assign"  # assign an order's service manager / logistics executive
    ORDER_DELIVER = "order:deliver"  # run set-delivery→dispatch→deliver (logistics executive)
    ORDER_ESCALATE = "order:escalate"  # customer support flags an in-process order for attention
    # Service / customer support (post-sale service loop)
    SERVICE_READ = "service:read"
    SERVICE_UPDATE = "service:update"
    SERVICE_ASSIGN = "service:assign"
    # Support cases (customer-support tickets, transferable HO → franchise support)
    SUPPORT_CASE_READ = "support_case:read"
    SUPPORT_CASE_MANAGE = "support_case:manage"
    # Invoices (GST billing)
    INVOICE_READ = "invoice:read"
    INVOICE_MANAGE = "invoice:manage"
    # AMC (annual maintenance contracts)
    AMC_READ = "amc:read"
    AMC_MANAGE = "amc:manage"
    AMC_PLAN_MANAGE = "amc_plan:manage"  # configure AMC plans (admin/HO)
    AMC_SELL = "amc:sell"  # sell an AMC to a customer (technician + AMC managers)
    # Warranty (certificate, on/off-site classification, extended cover)
    WARRANTY_MANAGE = "warranty:manage"
    WARRANTY_APPROVE = "warranty:approve"  # approve extended-warranty requests (finance/HO)
    WARRANTY_EXT_SELL = "warranty_ext:sell"  # sell extended warranty against a customer's products
    # Reports / analytics
    REPORT_READ = "report:read"
    SALE_REGISTRY_READ = "sale_registry:read"  # per-franchise register of all products sold
    # Procurement + inventory (supply side)
    PROCUREMENT_READ = "procurement:read"
    PROCUREMENT_RAISE = "procurement:raise"
    PROCUREMENT_APPROVE = "procurement:approve"
    PROCUREMENT_FULFILL = "procurement:fulfill"  # manager: order + assign an executive
    PROCUREMENT_OBTAIN = "procurement:obtain"  # executive: inward stock (serials/photos/sign)
    INVENTORY_READ = "inventory:read"
    INVENTORY_MANAGE = "inventory:manage"
    VENDOR_READ = "vendor:read"
    VENDOR_MANAGE = "vendor:manage"
    # Warehouse master data — a reference list only; nothing is scoped to it.
    WAREHOUSE_READ = "warehouse:read"  # needed to pick one on a PO / dispatch
    WAREHOUSE_MANAGE = "warehouse:manage"  # ADMIN ONLY — maintaining the ledger
    # Stock dispatch (HO warehouse → franchisee, serial-tracked transfers)
    DISPATCH_READ = "dispatch:read"
    DISPATCH_MANAGE = "dispatch:manage"  # warehouse: fulfil requests, pick serials, dispatch
    DISPATCH_RECEIVE = "dispatch:receive"  # franchise: mark an incoming dispatch received
    DISPATCH_REQUEST = "dispatch:request"  # franchise: request stock replenishment from HO
    # Spare parts (technician request → service-manager approve/fulfil) + faulty returns
    SPARE_PART_REQUEST = "spare_part:request"  # technician requests parts on a service
    SPARE_PART_APPROVE = "spare_part:approve"  # service manager approves/fulfils/reviews returns
    FAULTY_MANAGE = "faulty:manage"  # fix / discard faulty units


# Admin is locked to the Administration surface only: users, franchises, master
# data (products/product-types/AMC plans/vendors), notification config, settings.
# No operational (orders/leads/service/dispatch/…) or analytics access.
_ADMIN_PERMS: set[Perm] = {
    Perm.USER_CREATE,
    Perm.USER_READ,
    Perm.USER_UPDATE,
    Perm.USER_DEACTIVATE,
    Perm.USER_DELETE,
    Perm.FRANCHISE_MANAGE,
    Perm.FRANCHISE_READ,
    Perm.NOTIFICATION_CONFIG,
    Perm.PRODUCT_READ,
    Perm.PRODUCT_MANAGE,
    Perm.PRODUCT_TYPE_MANAGE,
    Perm.AMC_READ,
    Perm.AMC_PLAN_MANAGE,
    Perm.VENDOR_READ,
    Perm.VENDOR_MANAGE,
    Perm.WAREHOUSE_READ,
    Perm.WAREHOUSE_MANAGE,
    Perm.SETTINGS_MANAGE,
}

ROLE_PERMISSIONS: dict[Role, set[Perm]] = {
    Role.ADMIN: _ADMIN_PERMS,
    # HO Executive coordinates the funnel across franchises (SOW §3: first
    # contact, above-10kVA involvement) — a full operator, not just a viewer.
    Role.HO_EXECUTIVE: {
        Perm.USER_READ,
        Perm.FRANCHISE_READ,
        Perm.CUSTOMER_READ,
        Perm.CUSTOMER_MANAGE,
        Perm.INSTALL_READ,
        Perm.INSTALL_ASSIGN,
        Perm.INSTALL_SCHEDULE,
        Perm.LEAD_READ,
        Perm.LEAD_MANAGE,
        Perm.LEAD_ASSIGN,
        Perm.PRODUCT_READ,
        Perm.PRODUCT_MANAGE,
        Perm.PRODUCT_TYPE_MANAGE,
        Perm.SETTINGS_MANAGE,
        Perm.QUOTE_READ,
        Perm.QUOTE_MANAGE,
        Perm.QUOTE_APPROVE,
        Perm.ORDER_READ,
        Perm.ORDER_MANAGE,
        Perm.ORDER_PAYMENT,
        Perm.ORDER_SERIALIZE,
        Perm.ORDER_ASSIGN,
        Perm.SERVICE_READ,
        Perm.SERVICE_ASSIGN,
        Perm.SUPPORT_CASE_READ,
        Perm.INVOICE_READ,
        Perm.INVOICE_MANAGE,
        Perm.AMC_READ,
        Perm.AMC_MANAGE,
        Perm.AMC_PLAN_MANAGE,
        Perm.AMC_SELL,
        Perm.WARRANTY_MANAGE,
        Perm.WARRANTY_APPROVE,
        Perm.REPORT_READ,
        Perm.PROCUREMENT_READ,
        Perm.PROCUREMENT_APPROVE,
        # HO manager can onboard vendors too (UAT round 1).
        Perm.VENDOR_READ,
        Perm.VENDOR_MANAGE,
        Perm.INVENTORY_READ,
        Perm.DISPATCH_READ,
        Perm.SALE_REGISTRY_READ,
        Perm.WAREHOUSE_READ,
    },
    # Finance owns billing (SOW §10/§11) + procurement approvals (SOW §12). On a
    # converted order Finance sees the order and owns only the payments block.
    # Finance is optionally franchise-scoped (all franchises OR one).
    Role.FINANCE: {
        Perm.FRANCHISE_READ,
        # Finance needs full visibility of the money surface — customers, orders,
        # invoices — even though they don't edit customer master data (spec 8.1).
        Perm.CUSTOMER_READ,
        # Finance are primary quotation approvers (esp. discounted quotes).
        Perm.QUOTE_READ,
        Perm.QUOTE_APPROVE,
        Perm.ORDER_READ,
        Perm.ORDER_PAYMENT,
        Perm.INVOICE_READ,
        Perm.INVOICE_MANAGE,
        Perm.WARRANTY_APPROVE,
        Perm.AMC_READ,
        Perm.REPORT_READ,
        Perm.PROCUREMENT_READ,
        Perm.PROCUREMENT_APPROVE,
        Perm.SALE_REGISTRY_READ,
    },
    # Warehouse Manager plans the supply side on web — vendors, purchase orders,
    # approvals, serial-lock — and ASSIGNS a warehouse executive to do the
    # physical inward (obtain) + dispatch in the field (SOW §12/§13).
    Role.WAREHOUSE_MANAGER: {
        Perm.USER_READ,
        Perm.FRANCHISE_READ,
        Perm.INSTALL_READ,
        Perm.PRODUCT_READ,
        Perm.PRODUCT_MANAGE,
        Perm.ORDER_READ,  # see order demand for fulfilment (WS1)
        Perm.PROCUREMENT_READ,
        Perm.PROCUREMENT_RAISE,
        Perm.PROCUREMENT_FULFILL,  # approve→order + assign an executive to obtain
        Perm.INVENTORY_READ,
        Perm.INVENTORY_MANAGE,
        Perm.VENDOR_READ,
        Perm.VENDOR_MANAGE,
        Perm.DISPATCH_READ,
        Perm.DISPATCH_MANAGE,  # fulfil + serial-lock + assign an executive to dispatch
        Perm.WARRANTY_MANAGE,
        Perm.FAULTY_MANAGE,  # fix / discard HO-owned faulty units
        Perm.SALE_REGISTRY_READ,
        Perm.WAREHOUSE_READ,
    },
    # Warehouse Executive (mobile-only) does the physical work the manager assigns:
    # obtain stock into HO inventory + dispatch approved orders to franchises. Gated
    # per-record to the assigned executive in the service layer.
    Role.WAREHOUSE_EXECUTIVE: {
        Perm.FRANCHISE_READ,
        Perm.PRODUCT_READ,
        Perm.ORDER_READ,
        Perm.PROCUREMENT_READ,
        Perm.PROCUREMENT_OBTAIN,
        Perm.INVENTORY_READ,
        Perm.INVENTORY_MANAGE,  # tag units mid-flow
        Perm.DISPATCH_READ,
        Perm.DISPATCH_MANAGE,
        Perm.SALE_REGISTRY_READ,
    },
    # Franchise Manager is the branch head-admin on web — a full localized mirror
    # of the HO Executive (same operational control, scoped to their own franchise).
    # Supply side: they REQUEST stock from HO (dispatch:request) and ASSIGN a
    # franchise executive to receive it; vendor-facing procurement is HO-only.
    # Deliberately WITHOUT global/cross-tenant perms (PRODUCT_MANAGE,
    # PRODUCT_TYPE_MANAGE, SETTINGS_MANAGE, AMC_PLAN_MANAGE, FRANCHISE_MANAGE).
    # Technician work flows Franchise Manager -> Service Manager -> Technician
    # (UAT E4): they hand the order to a service manager, who schedules and
    # assigns. So no INSTALL_ASSIGN / INSTALL_SCHEDULE, and SERVICE_ASSIGN is kept
    # only for raising requests / override decisions (assigning a technician to a
    # service request is refused in service_request_service.assign_request).
    Role.FRANCHISE_MANAGER: {
        Perm.USER_READ,
        Perm.FRANCHISE_READ,
        Perm.CUSTOMER_READ,
        Perm.CUSTOMER_MANAGE,
        Perm.INSTALL_READ,
        Perm.LEAD_READ,
        Perm.LEAD_MANAGE,
        Perm.LEAD_ASSIGN,
        Perm.PRODUCT_READ,
        Perm.QUOTE_READ,
        Perm.QUOTE_MANAGE,
        Perm.QUOTE_APPROVE,
        # Full owner control of orders in their franchise (mirrors HO exec).
        Perm.ORDER_READ,
        Perm.ORDER_MANAGE,
        Perm.ORDER_PAYMENT,
        Perm.ORDER_SERIALIZE,
        Perm.ORDER_ASSIGN,
        Perm.SERVICE_READ,
        Perm.SERVICE_ASSIGN,
        Perm.SUPPORT_CASE_READ,
        Perm.INVOICE_READ,
        Perm.INVOICE_MANAGE,
        Perm.AMC_READ,
        Perm.AMC_MANAGE,
        Perm.AMC_SELL,
        Perm.WARRANTY_MANAGE,
        Perm.WARRANTY_APPROVE,
        Perm.REPORT_READ,
        Perm.INVENTORY_READ,
        Perm.DISPATCH_READ,
        Perm.DISPATCH_REQUEST,
        Perm.DISPATCH_RECEIVE,  # to ASSIGN a receive-executive (actual receive gated to them)
        Perm.FAULTY_MANAGE,
        Perm.SALE_REGISTRY_READ,
    },
    # Franchise Executive (mobile-only) manages the franchise's inventory (tagging)
    # and accepts deliveries + stock of dispatch orders. Cannot request stock.
    Role.FRANCHISE_EXECUTIVE: {
        Perm.FRANCHISE_READ,
        Perm.PRODUCT_READ,
        Perm.INVENTORY_READ,
        Perm.INVENTORY_MANAGE,
        Perm.DISPATCH_READ,
        Perm.DISPATCH_RECEIVE,
        Perm.SALE_REGISTRY_READ,
    },
    # Shop Executive — brand-shop counterpart of the franchise executive.
    Role.SHOP_EXECUTIVE: {
        Perm.FRANCHISE_READ,
        Perm.PRODUCT_READ,
        Perm.INVENTORY_READ,
        Perm.INVENTORY_MANAGE,
        Perm.DISPATCH_READ,
        Perm.DISPATCH_RECEIVE,
        Perm.SALE_REGISTRY_READ,
    },
    # Logistics Executive (mobile-only) runs the delivery process of the orders it
    # is assigned: set delivery → dispatch → delivered. View-only elsewhere.
    Role.LOGISTICS_EXECUTIVE: {
        Perm.FRANCHISE_READ,
        Perm.CUSTOMER_READ,
        Perm.PRODUCT_READ,
        Perm.ORDER_READ,
        Perm.ORDER_DELIVER,
        Perm.INVOICE_READ,
        Perm.SALE_REGISTRY_READ,
    },
    # Sales executive runs the pre-sale funnel (leads → quotes → convert), then
    # hands the order off (assigns a logistics executive for delivery, transfers to
    # a service manager). They capture serials + payments but do not run delivery.
    Role.SALES_EXECUTIVE: {
        Perm.CUSTOMER_READ,
        Perm.CUSTOMER_MANAGE,
        Perm.INSTALL_READ,
        Perm.LEAD_READ,
        Perm.LEAD_MANAGE,
        Perm.PRODUCT_READ,
        Perm.QUOTE_READ,
        Perm.QUOTE_MANAGE,
        Perm.ORDER_READ,
        Perm.ORDER_SERIALIZE,
        Perm.ORDER_PAYMENT,
        Perm.ORDER_ASSIGN,  # assign a logistics executive + transfer to a service manager
        Perm.SERVICE_READ,
        Perm.INVOICE_READ,
        Perm.AMC_READ,
        Perm.AMC_MANAGE,
        Perm.WARRANTY_EXT_SELL,  # sell extended warranty against a customer's products
        Perm.SALE_REGISTRY_READ,
    },
    # Service Manager — the branch head of technicians: owns installation
    # scheduling + technician/service assignment (SOW §5/§7). Franchise-scoped.
    Role.SERVICE_MANAGER: {
        Perm.USER_READ,
        Perm.CUSTOMER_READ,
        Perm.PRODUCT_READ,
        Perm.INSTALL_READ,
        Perm.INSTALL_ASSIGN,
        Perm.INSTALL_SCHEDULE,
        Perm.SERVICE_READ,
        Perm.SERVICE_ASSIGN,
        Perm.SERVICE_UPDATE,
        # Full control of the orders assigned to them (scoped in the service layer).
        Perm.ORDER_READ,
        Perm.ORDER_MANAGE,
        Perm.ORDER_PAYMENT,
        Perm.ORDER_SERIALIZE,
        Perm.ORDER_ASSIGN,
        Perm.INVOICE_READ,
        Perm.SPARE_PART_APPROVE,
        Perm.SALE_REGISTRY_READ,
    },
    # Customer support is a VIEW-ONLY role over the money/sales surface (orders,
    # invoices, customers, sale registry) that ACTS only on: service requests,
    # AMC + extended-warranty selling, order escalation, and support cases.
    # Optionally franchise-scoped (all franchises OR one).
    Role.CUSTOMER_SUPPORT: {
        Perm.CUSTOMER_READ,
        Perm.INSTALL_READ,
        Perm.PRODUCT_READ,
        Perm.ORDER_READ,
        Perm.ORDER_ESCALATE,
        Perm.SERVICE_READ,
        Perm.SERVICE_ASSIGN,
        Perm.SERVICE_UPDATE,
        Perm.SUPPORT_CASE_READ,
        Perm.SUPPORT_CASE_MANAGE,
        Perm.INVOICE_READ,
        Perm.AMC_READ,
        Perm.AMC_MANAGE,
        Perm.AMC_SELL,
        Perm.WARRANTY_MANAGE,
        Perm.WARRANTY_EXT_SELL,
        Perm.SALE_REGISTRY_READ,
    },
    # Technician works their own assigned jobs & service visits; on site they can
    # register warranties, request extensions, and sell an AMC (SOW §9).
    Role.TECHNICIAN: {
        Perm.INSTALL_READ,
        Perm.INSTALL_UPDATE,
        Perm.SERVICE_READ,
        Perm.SERVICE_UPDATE,
        Perm.CUSTOMER_READ,
        Perm.PRODUCT_READ,
        # See/download the warranty + AMC invoices they generate on-site.
        Perm.INVOICE_READ,
        Perm.AMC_READ,
        Perm.AMC_SELL,
        Perm.SPARE_PART_REQUEST,
    },
}


def has_permission(role: Role | str, perm: Perm | str) -> bool:
    return Perm(perm) in ROLE_PERMISSIONS.get(Role(role), set())
