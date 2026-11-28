from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field

from app.models.po_media import POMediaKind
from app.schemas.vendor import VendorBrief
from app.schemas.warehouse import WarehouseBrief


class PurchaseOrderLineIn(BaseModel):
    product_id: uuid.UUID | None = None
    description: str = Field(min_length=1, max_length=300)
    quantity: int = Field(ge=1)
    unit_cost: Decimal = Field(ge=0)  # GST-EXCLUSIVE
    # None → product's GST%, then the company-wide rate.
    gst_percent: Decimal | None = Field(default=None, ge=0, le=100)


class PurchaseOrderLineOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    description: str
    quantity: int
    unit_cost: Decimal
    gst_percent: Decimal | None
    line_total: Decimal
    # Units inwarded so far (partial receiving); the line is complete at == quantity.
    received_qty: int = 0


class PurchaseOrderCreate(BaseModel):
    franchise_id: uuid.UUID | None = None  # HO/warehouse → None (central); franchise forced to own
    vendor_id: uuid.UUID | None = None
    # Destination warehouse; its address is stamped onto `delivery_address`.
    warehouse_id: uuid.UUID | None = None
    # Goods come FROM the vendor, so the source address defaults to the vendor's
    # own address. Untick to type a different pickup point.
    source_same_as_vendor: bool = True
    source_address: str | None = Field(default=None, max_length=500)
    delivery_address: str | None = Field(default=None, max_length=500)
    notes: str | None = Field(default=None, max_length=1000)
    expected_delivery_on: date | None = None
    lines: list[PurchaseOrderLineIn] = Field(min_length=1)


class PurchaseOrderUpdate(BaseModel):
    """Amend a purchase order. Only permitted while the PO is still REQUESTED
    (i.e. before financial approval) — see procurement_service.update_order.
    Omitted fields are left untouched; `lines` replaces the whole line set.
    The VENDOR is deliberately absent — it is fixed at creation, never reopened."""

    warehouse_id: uuid.UUID | None = None
    source_same_as_vendor: bool | None = None
    source_address: str | None = Field(default=None, max_length=500)
    delivery_address: str | None = Field(default=None, max_length=500)
    notes: str | None = Field(default=None, max_length=1000)
    expected_delivery_on: date | None = None
    lines: list[PurchaseOrderLineIn] | None = Field(default=None, min_length=1)


class PurchaseOrderOrder(BaseModel):
    """Body for the 'order' transition. The vendor is fixed at PO creation and
    cannot be changed here; `vendor_id` is only a fallback for legacy POs that
    were created without one."""

    vendor_id: uuid.UUID | None = None
    # Optional: set/adjust the vendor's expected delivery date while placing the order.
    expected_delivery_on: date | None = None


class POObtainUnit(BaseModel):
    product_id: uuid.UUID
    unit_index: int = Field(ge=0)
    ups4me_serial: str | None = Field(default=None, max_length=100)
    vendor_serial: str | None = Field(default=None, max_length=100)


class POReceiveUnitSerial(BaseModel):
    ups4me_serial: str | None = Field(default=None, max_length=100)
    vendor_serial: str | None = Field(default=None, max_length=100)


class POReceiveLine(BaseModel):
    """Receive part (or all) of one PO line. ``units`` is either empty (land the
    units untagged) or exactly ``quantity`` serial rows."""
    line_id: uuid.UUID
    quantity: int = Field(ge=1)
    units: list[POReceiveUnitSerial] = Field(default_factory=list)


class POObtainIn(BaseModel):
    """Obtain a PO into inventory — per-unit serials + acknowledgement. "Accepted by"
    is auto-stamped server-side with the assigned executive's name (any value sent
    here is ignored)."""
    accepted_by: str | None = Field(default=None, max_length=200)
    delivered_by: str | None = Field(default=None, max_length=200)
    note: str | None = Field(default=None, max_length=1000)
    # Partial receiving (preferred): receive specific lines/quantities. When
    # ``lines`` is omitted the legacy body receives every remaining unit, with
    # optional per-unit ``units`` serials grouped by product.
    lines: list[POReceiveLine] | None = None
    units: list[POObtainUnit] = Field(default_factory=list)


class POAssignExecutive(BaseModel):
    # None = auto-assign the least-loaded warehouse executive.
    executive_id: uuid.UUID | None = None


class POMediaIn(BaseModel):
    kind: POMediaKind
    content_type: str | None = Field(default="image/png", max_length=60)
    data_base64: str
    caption: str | None = Field(default=None, max_length=200)


class POMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    purchase_order_id: uuid.UUID
    kind: str
    content_type: str
    caption: str | None
    created_at: datetime


class PurchaseOrderOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID | None
    po_number: str
    vendor_id: uuid.UUID | None
    vendor: VendorBrief | None = None
    warehouse_id: uuid.UUID | None = None
    warehouse: WarehouseBrief | None = None
    status: str
    total_amount: Decimal
    source_address: str | None = None
    delivery_address: str | None = None
    notes: str | None
    assigned_executive_id: uuid.UUID | None = None
    assigned_executive_name: str | None = None
    expected_delivery_on: date | None = None
    received_at: datetime | None
    lines: list[PurchaseOrderLineOut]
    created_at: datetime
