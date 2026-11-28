"""Import all models so Alembic autogenerate and metadata see them."""

from app.models.amc import AMCContract, AMCVisit
from app.models.amc_plan import AMCPlan
from app.models.app_setting import AppSetting
from app.models.audit import AuditLog
from app.models.checklist import JobChecklistItem
from app.models.code_counter import CodeCounter
from app.models.customer import Customer
from app.models.dispatch_media import DispatchMedia
from app.models.dispatch_order import DispatchOrder, DispatchOrderLine
from app.models.document_token import DocumentToken
from app.models.franchise import Franchise
from app.models.inventory_item_media import InventoryItemMedia, InventoryItemMediaKind
from app.models.inventory_item import InventoryItem, InventoryStatus
from app.models.installation import (
    InstallationJob,
    InstallationJobItem,
    InstallationReport,
    InstallationReportItem,
)
from app.models.installation_media import InstallationMedia
from app.models.invoice import Invoice, InvoiceLine
from app.models.lead import Lead, LeadRequirementItem
from app.models.lead_followup import LeadFollowup
from app.models.notification import (
    ConnectorConfig,
    InAppNotification,
    NotificationEvent,
    NotificationRoutingRule,
    NotificationTemplate,
)
from app.models.order import Order
from app.models.order_media import OrderMedia
from app.models.order_payment import OrderPayment
from app.models.order_product_serial import OrderProductSerial
from app.models.po_media import POMedia
from app.models.product import Product
from app.models.product_type import ProductType, ProductTypeField
from app.models.purchase_order import PurchaseOrder, PurchaseOrderLine
from app.models.quotation import Quotation, QuotationLine
from app.models.quotation_revision import QuotationRevision
from app.models.service_report import (
    ServiceChecklistItem,
    ServiceMedia,
    ServiceReport,
    ServiceReportItem,
)
from app.models.spare_part import (
    SparePartRequest,
    SparePartRequestItem,
    SparePartReturn,
    SparePartReturnMedia,
)
from app.models.service_request import ServiceRequest, ServiceRequestItem
from app.models.stock_level import StockLevel
from app.models.support_case import SupportCase, SupportCaseStatus
from app.models.user import User
from app.models.vendor import Vendor
from app.models.warehouse import Warehouse
from app.models.warranty import Warranty
from app.models.warranty_extension import WarrantyExtensionRequest

__all__ = [
    "AMCContract",
    "AMCVisit",
    "AMCPlan",
    "AppSetting",
    "AuditLog",
    "CodeCounter",
    "Customer",
    "DispatchMedia",
    "DispatchOrder",
    "DispatchOrderLine",
    "DocumentToken",
    "Franchise",
    "InstallationJob",
    "InstallationJobItem",
    "InstallationReport",
    "InstallationReportItem",
    "InstallationMedia",
    "InventoryItem",
    "InventoryItemMedia",
    "InventoryItemMediaKind",
    "InventoryStatus",
    "Invoice",
    "InvoiceLine",
    "JobChecklistItem",
    "Lead",
    "LeadRequirementItem",
    "LeadFollowup",
    "Order",
    "OrderMedia",
    "OrderPayment",
    "OrderProductSerial",
    "POMedia",
    "Product",
    "ProductType",
    "ProductTypeField",
    "PurchaseOrder",
    "PurchaseOrderLine",
    "Quotation",
    "QuotationLine",
    "QuotationRevision",
    "ServiceChecklistItem",
    "ServiceMedia",
    "ServiceReport",
    "ServiceReportItem",
    "ServiceRequest",
    "ServiceRequestItem",
    "SparePartRequest",
    "SparePartRequestItem",
    "SparePartReturn",
    "SparePartReturnMedia",
    "StockLevel",
    "Vendor",
    "Warehouse",
    "Warranty",
    "WarrantyExtensionRequest",
    "User",
    "ConnectorConfig",
    "InAppNotification",
    "NotificationEvent",
    "NotificationRoutingRule",
    "NotificationTemplate",
]
