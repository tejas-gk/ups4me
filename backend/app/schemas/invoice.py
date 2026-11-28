from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field
from app.core.validators import GstinOpt

from app.models.invoice import InvoiceStatus


class CustomerBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    phone: str | None
    site_address: str | None


class InvoiceLineOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None  # source of truth for downstream install selection
    description: str
    hsn_code: str | None
    ups4me_serials: list[str] = []
    unit_price: Decimal
    quantity: int
    discount_percent: Decimal
    gst_percent: Decimal
    line_total: Decimal


class InvoiceCreate(BaseModel):
    order_id: uuid.UUID
    customer_gstin: GstinOpt = None
    notes: str | None = Field(default=None, max_length=1000)


class InvoiceStatusUpdate(BaseModel):
    status: InvoiceStatus


class InvoiceOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    franchise_name: str | None = None
    invoice_number: str
    kind: str
    order_id: uuid.UUID | None
    # From the linked order (batch-attached).
    expected_delivery_on: date | None = None
    customer_id: uuid.UUID
    customer_name: str
    customer_gstin: str | None
    customer_address: str | None
    ship_to_address: str | None = None
    customer_state: str | None
    place_of_supply: str | None
    reverse_charge: bool
    status: str
    subtotal: Decimal
    discount_total: Decimal
    gst_total: Decimal
    cgst: Decimal
    sgst: Decimal
    igst: Decimal
    total: Decimal
    issued_at: datetime | None
    notes: str | None
    customer: CustomerBrief
    lines: list[InvoiceLineOut]
    created_at: datetime
