from __future__ import annotations

import uuid
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.order import OrderType
from app.models.quotation import QuotationStatus


class QuotationLineIn(BaseModel):
    # Every line must reference a catalog product (no free-text products). The
    # description is set server-side from the product name; gst_percent is set
    # server-side from the single company GST rate; and the UNIT PRICE is read
    # from the product ledger (a `unit_price` sent by a client is ignored) so a
    # quotation can never be used to manipulate prices. Only the product,
    # quantity and discount are the client's to choose.
    product_id: uuid.UUID
    description: str | None = Field(default=None, max_length=300)
    quantity: int = Field(default=1, ge=1)
    discount_percent: float = Field(default=0, ge=0, le=100)


class QuotationLineOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    description: str
    unit_price: float
    quantity: int
    discount_percent: float
    gst_percent: float
    line_total: float


class QuotationCreate(BaseModel):
    customer_name: str = Field(min_length=1, max_length=200)
    lead_id: uuid.UUID | None = None
    customer_id: uuid.UUID | None = None  # quote raised for an existing customer
    notes: str | None = Field(default=None, max_length=1000)
    delivery_within_days: int | None = Field(default=None, ge=0, le=999)
    lines: list[QuotationLineIn] = Field(default_factory=list)
    franchise_id: uuid.UUID | None = None


class QuotationUpdate(BaseModel):
    """An amendment: applied to the CURRENT revision, it creates a NEW revision."""
    customer_name: str | None = Field(default=None, min_length=1, max_length=200)
    notes: str | None = Field(default=None, max_length=1000)
    delivery_within_days: int | None = Field(default=None, ge=0, le=999)
    reason: str | None = Field(default=None, max_length=500)
    # If provided, replaces the whole line set.
    lines: list[QuotationLineIn] | None = None


class QuotationTransition(BaseModel):
    status: QuotationStatus


class QuotationConvertIn(BaseModel):
    """Body for the lead-less convert path (existing-customer quote → order)."""
    order_type: OrderType = OrderType.CASH
    delivery_address: str | None = Field(default=None, max_length=500)


class QuotationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    franchise_name: str | None = None
    quote_number: str
    lead_id: uuid.UUID | None
    order_id: uuid.UUID | None = None
    order_number: str | None = None
    customer_id: uuid.UUID | None = None
    customer_name: str
    status: str
    created_by_id: uuid.UUID | None
    subtotal: float
    discount_total: float
    gst_total: float
    total: float
    notes: str | None
    delivery_within_days: int | None
    # Derived: raised-on + delivery_within_days (see Quotation.expected_delivery_on).
    expected_delivery_on: date | None = None
    revision_number: int
    is_current: bool
    root_id: uuid.UUID | None
    previous_id: uuid.UUID | None
    created_at: datetime
    lines: list[QuotationLineOut]
