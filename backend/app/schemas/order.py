from __future__ import annotations

import uuid
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.order import (
    DeliveryType,
    DispatchStatus,
    OrderType,
    PackingStatus,
)
from app.models.order_media import OrderMediaKind
from app.models.order_payment import PaymentType


class OrderCreateFromQuote(BaseModel):
    quotation_id: uuid.UUID
    order_type: OrderType = OrderType.CASH
    # Where the goods ship (lead-less/existing-customer convert path).
    delivery_address: str | None = Field(default=None, max_length=500)


class OrderStatusUpdate(BaseModel):
    # Payment status is set via the dedicated /payment-status endpoint (Unpaid/Credit;
    # Paid is auto-only), so it is intentionally not settable through this generic PATCH.
    dispatch_status: DispatchStatus | None = None
    order_type: OrderType | None = None
    notes: str | None = Field(default=None, max_length=1000)
    # Packing & dispatch coordination (SOW §6.1)
    packing_status: PackingStatus | None = None
    transport_name: str | None = Field(default=None, max_length=120)
    tracking_no: str | None = Field(default=None, max_length=120)
    dispatched_on: date | None = None
    expected_delivery_on: date | None = None
    # Delivery confirmation (SOW §6.2)
    received_by: str | None = Field(default=None, max_length=200)
    damage_shortage_report: str | None = None
    customer_remarks: str | None = Field(default=None, max_length=1000)


class OrderScheduleInstallItem(BaseModel):
    product_id: uuid.UUID
    description: str | None = Field(default=None, max_length=300)
    quantity: int = Field(default=1, ge=1)


class OrderScheduleInstall(BaseModel):
    # None → auto-assign the least-loaded technician in the franchise.
    technician_id: uuid.UUID | None = None
    site_address: str | None = Field(default=None, max_length=500)
    slot_start: datetime | None = None
    slot_end: datetime | None = None
    # Products come from the order's invoice lines (no manual product entry).
    items: list[OrderScheduleInstallItem] = Field(default_factory=list)


class OrderAssignServiceManager(BaseModel):
    # None → auto-assign the least-loaded service manager in the franchise.
    service_manager_id: uuid.UUID | None = None


class OrderPaymentStatusIn(BaseModel):
    # Only 'unpaid' or 'credit' are accepted; 'paid' is auto-only (rejected server-side).
    payment_status: str = Field(max_length=20)


# --- Per-unit serial numbers, captured before the invoice (SOW §6) ---
class OrderSerialUnitIn(BaseModel):
    product_id: uuid.UUID
    unit_index: int = Field(ge=0)
    ups4me_serial: str | None = Field(default=None, max_length=100)
    vendor_serial: str | None = Field(default=None, max_length=100)


class OrderSerialsIn(BaseModel):
    units: list[OrderSerialUnitIn] = Field(default_factory=list)


class OrderSerialUnitOut(BaseModel):
    unit_index: int
    ups4me_serial: str | None
    vendor_serial: str | None
    auto: bool = False  # suggested from the franchise's stock (not yet saved)


class StockSerialOptionOut(BaseModel):
    ups4me_serial: str | None = None
    vendor_serial: str | None = None


class OrderSerialLineOut(BaseModel):
    product_id: uuid.UUID | None
    product_name: str
    is_own_brand: bool
    quantity: int
    # Prices from the approved quotation (never the ledger).
    unit_price: float = 0
    discount_percent: float = 0
    gst_percent: float = 0
    line_total: float = 0
    available_tagged: list[StockSerialOptionOut] = []
    untagged_available: int = 0
    units: list[OrderSerialUnitOut]


class OrderSerialSheetOut(BaseModel):
    invoiced: bool
    locked: bool = False
    complete: bool
    lines: list[OrderSerialLineOut]


class OrderEscalateIn(BaseModel):
    note: str = Field(min_length=1, max_length=1000)


class OrderAssignLogisticsIn(BaseModel):
    # None = auto-assign the least-loaded logistics executive in the franchise.
    logistics_executive_id: uuid.UUID | None = None


class WorkloadBrief(BaseModel):
    """A user eligible for assignment plus their current live workload."""

    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    full_name: str
    role: str
    workload: int = 0


# --- Payments (SOW §6) ---
class OrderPaymentIn(BaseModel):
    payment_type: PaymentType
    # Ignored for a 'full' payment (server sets it to the remaining balance).
    amount: float = Field(default=0, ge=0)
    paid_on: date | None = None


class OrderPaymentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    order_id: uuid.UUID
    paid_on: date
    payment_type: str
    amount: float
    created_at: datetime


# --- Delivery configuration + confirmation (SOW §6) ---
class OrderDeliveryIn(BaseModel):
    delivery_type: DeliveryType
    courier_name: str | None = Field(default=None, max_length=120)
    transporter_name: str | None = Field(default=None, max_length=120)
    transport_number: str | None = Field(default=None, max_length=120)
    expected_delivery_on: date | None = None
    # Shipping address is fixed at order creation and NOT editable here.


class OrderDeliverConfirmIn(BaseModel):
    received_by: str = Field(min_length=1, max_length=200)
    damage_shortage_report: str | None = None
    customer_remarks: str | None = Field(default=None, max_length=1000)


# --- Delivery media (photos + acknowledger signature) ---
class OrderMediaIn(BaseModel):
    kind: OrderMediaKind
    content_type: str | None = Field(default="image/png", max_length=60)
    data_base64: str
    caption: str | None = Field(default=None, max_length=200)


class OrderMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    order_id: uuid.UUID
    kind: str
    content_type: str
    caption: str | None
    created_at: datetime


class OrderOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    # Populated by attach_franchise_names on list endpoints; MUST be declared here or
    # FastAPI's response_model strips it (all-franchises viewers show a franchise badge).
    franchise_name: str | None = None
    order_number: str
    quotation_id: uuid.UUID | None
    customer_id: uuid.UUID
    customer_name: str
    owner_id: uuid.UUID | None = None
    owner_name: str | None = None
    assigned_service_manager_id: uuid.UUID | None
    assigned_service_manager_name: str | None = None
    # The logistics executive running this order's delivery (assigned by the handler).
    assigned_logistics_executive_id: uuid.UUID | None = None
    assigned_logistics_executive_name: str | None = None
    # Escalation (customer support flagged it for the handler's attention).
    escalated: bool = False
    escalated_at: datetime | None = None
    escalation_note: str | None = None
    # True once transferred to a service manager (owner then goes read-only).
    transferred: bool = False
    # Who currently controls the order: the service manager if transferred, else the owner.
    handled_by: str | None = None
    # Newest audit entry (detail view only).
    last_action: str | None = None
    last_action_by: str | None = None
    last_action_at: datetime | None = None
    order_type: str
    total_amount: float
    amount_paid: float
    payment_status: str
    dispatch_status: str
    installation_status: str
    installation_job_id: uuid.UUID | None
    packing_status: str
    delivery_type: str | None
    courier_name: str | None
    transporter_name: str | None
    transport_number: str | None
    shipping_address: str | None
    transport_name: str | None
    tracking_no: str | None
    dispatched_on: date | None
    expected_delivery_on: date | None
    delivery_committed_on: date | None
    delivered_on: date | None
    received_by: str | None
    damage_shortage_report: str | None
    customer_remarks: str | None
    notes: str | None
    created_at: datetime
