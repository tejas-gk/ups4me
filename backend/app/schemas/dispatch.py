from __future__ import annotations

import uuid
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.dispatch_media import DispatchMediaKind
from app.schemas.warehouse import WarehouseBrief


class DispatchLineIn(BaseModel):
    product_id: uuid.UUID
    quantity: int = Field(ge=1)


class DispatchLineOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    product_name: str
    requested_qty: int
    fulfilled_qty: int


class DispatchRequestIn(BaseModel):
    """A franchisee requests stock from the HO warehouse."""
    lines: list[DispatchLineIn] = Field(min_length=1)
    note: str | None = Field(default=None, max_length=1000)


class DispatchUpdateIn(BaseModel):
    """Amend a stock request. Only permitted while the dispatch is still
    REQUESTED (before the warehouse approves/commits the units) — see
    dispatch_service.update_request. `lines` replaces the whole line set."""

    lines: list[DispatchLineIn] | None = Field(default=None, min_length=1)
    note: str | None = Field(default=None, max_length=1000)
    warehouse_id: uuid.UUID | None = None


class DispatchDirectIn(BaseModel):
    """Warehouse ships stock to a franchisee unprompted (no request)."""
    franchise_id: uuid.UUID
    # Source warehouse the goods ship from (reference data; address comes from it).
    warehouse_id: uuid.UUID | None = None
    # Auto-pick these product/qty pairs, and/or send these explicit unit ids.
    lines: list[DispatchLineIn] = Field(default_factory=list)
    item_ids: list[uuid.UUID] = Field(default_factory=list)
    note: str | None = Field(default=None, max_length=1000)


class DispatchFulfillIn(BaseModel):
    """Warehouse fulfils a request by picking exact units (or auto-picking)."""
    item_ids: list[uuid.UUID] = Field(default_factory=list)
    auto: bool = False  # auto-pick each line's requested_qty from available stock
    # Source warehouse the goods ship from.
    warehouse_id: uuid.UUID | None = None


# --- Per-unit serial sheet + lock (mirrors the order Products box) ---
class DispatchStockOptionOut(BaseModel):
    ups4me_serial: str | None = None
    vendor_serial: str | None = None


class DispatchSerialUnitOut(BaseModel):
    unit_index: int
    ups4me_serial: str | None
    vendor_serial: str | None
    auto: bool = False


class DispatchSerialLineOut(BaseModel):
    product_id: uuid.UUID | None
    product_name: str
    requested_qty: int
    available_tagged: list[DispatchStockOptionOut] = []
    untagged_available: int = 0
    units: list[DispatchSerialUnitOut]


class DispatchSerialSheetOut(BaseModel):
    locked: bool = False
    complete: bool
    lines: list[DispatchSerialLineOut]


class DispatchSerialUnitIn(BaseModel):
    product_id: uuid.UUID
    unit_index: int = Field(ge=0)
    ups4me_serial: str | None = Field(default=None, max_length=100)
    vendor_serial: str | None = Field(default=None, max_length=100)


class DispatchSerialsIn(BaseModel):
    units: list[DispatchSerialUnitIn] = Field(default_factory=list)


class DispatchShipIn(BaseModel):
    courier_name: str | None = Field(default=None, max_length=120)
    transporter_name: str | None = Field(default=None, max_length=120)
    transport_number: str | None = Field(default=None, max_length=120)
    expected_delivery: date | None = None


class DispatchReceiveIn(BaseModel):
    received_by: str = Field(min_length=1, max_length=200)
    damage_report: str | None = Field(default=None, max_length=1000)
    receipt_notes: str | None = Field(default=None, max_length=1000)


class DispatchMediaIn(BaseModel):
    kind: DispatchMediaKind
    content_type: str | None = Field(default="image/png", max_length=60)
    data_base64: str
    caption: str | None = Field(default=None, max_length=200)


class DispatchMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    dispatch_order_id: uuid.UUID
    kind: str
    content_type: str
    caption: str | None
    created_at: datetime


class DispatchItemOut(BaseModel):
    """A serial-tracked unit attached to a dispatch."""
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    product_name: str
    ups4me_serial: str | None
    vendor_serial: str | None
    status: str


class DispatchOrderOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    dispatch_number: str
    franchise_id: uuid.UUID
    status: str
    courier_name: str | None
    transporter_name: str | None
    transport_number: str | None
    expected_delivery: date | None
    received_by: str | None
    damage_report: str | None
    receipt_notes: str | None
    dispatched_at: datetime | None
    received_at: datetime | None
    assigned_executive_id: uuid.UUID | None = None
    assigned_executive_name: str | None = None
    receive_executive_id: uuid.UUID | None = None
    receive_executive_name: str | None = None
    franchise_name: str | None = None
    warehouse_id: uuid.UUID | None = None
    warehouse: WarehouseBrief | None = None
    # True for a warehouse-initiated (direct) dispatch, which is born APPROVED
    # and so never passes an approval step (see DispatchOrder.direct).
    direct: bool = False
    lines: list[DispatchLineOut]
    created_at: datetime


class DispatchAssignExecutive(BaseModel):
    # None = auto-assign the least-loaded executive.
    executive_id: uuid.UUID | None = None
