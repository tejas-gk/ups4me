from __future__ import annotations

import re
import uuid
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.core.validators import PhoneOpt
from app.models.lead import ApplicationType, LeadSource, LeadStatus
from app.models.order import OrderType
from app.schemas.customer import CustomerOut
from app.schemas.followup import FutureDate
from app.schemas.invoice import InvoiceOut
from app.schemas.order import OrderOut


_PINCODE_RE = re.compile(r"^[1-9][0-9]{5}$")
_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


class _LeadContactMixin(BaseModel):
    """Address / pincode / email captured at lead time. Optional at the API level
    (website-form intake may lack them; the UI forms require address + pincode).
    Blank strings are normalised to None; when given, they're format-checked."""

    address: str | None = Field(default=None, max_length=500)
    pincode: str | None = Field(default=None, max_length=10)
    email: str | None = Field(default=None, max_length=255)

    @field_validator("address", "pincode", "email", mode="before")
    @classmethod
    def _blank_to_none(cls, v):
        if isinstance(v, str):
            v = v.strip()
            return v or None
        return v

    @field_validator("pincode")
    @classmethod
    def _check_pincode(cls, v: str | None) -> str | None:
        if v is not None and not _PINCODE_RE.match(v):
            raise ValueError("Pincode must be a 6-digit Indian pincode")
        return v

    @field_validator("email")
    @classmethod
    def _check_email(cls, v: str | None) -> str | None:
        if v is not None and not _EMAIL_RE.match(v):
            raise ValueError("Enter a valid email address")
        return v


class LeadRequirementItemIn(BaseModel):
    product_type_id: uuid.UUID
    quantity: int = Field(default=1, ge=1)
    # {field_name: value} against the product type's configured fields.
    values: dict[str, object] = Field(default_factory=dict)


class LeadRequirementItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_type_id: uuid.UUID | None
    product_type_name: str | None
    quantity: int
    values: dict[str, object] = {}


class LeadCreate(_LeadContactMixin):
    customer_name: str = Field(min_length=1, max_length=200)
    phone: PhoneOpt = None
    city: str | None = Field(default=None, max_length=120)
    taluk: str | None = Field(default=None, max_length=120)
    source: LeadSource | None = None
    application_type: ApplicationType | None = None
    requirements: list[LeadRequirementItemIn] = Field(default_factory=list)
    franchise_zone: str | None = Field(default=None, max_length=120)
    assigned_to_id: uuid.UUID | None = None
    next_follow_up: FutureDate | None = None
    # "Inquiry Date" — defaults to now (server) when omitted; editable.
    inquiry_date: datetime | None = None
    notes: str | None = Field(default=None, max_length=1000)
    # HO roles may target a franchise; franchise roles are forced to their own.
    franchise_id: uuid.UUID | None = None


class LeadUpdate(_LeadContactMixin):
    customer_name: str | None = Field(default=None, min_length=1, max_length=200)
    phone: PhoneOpt = None
    city: str | None = Field(default=None, max_length=120)
    taluk: str | None = Field(default=None, max_length=120)
    source: LeadSource | None = None
    application_type: ApplicationType | None = None
    requirements: list[LeadRequirementItemIn] | None = None  # replace-all when provided
    franchise_zone: str | None = Field(default=None, max_length=120)
    next_follow_up: FutureDate | None = None
    inquiry_date: datetime | None = None
    notes: str | None = Field(default=None, max_length=1000)


class LeadAssign(BaseModel):
    assigned_to_id: uuid.UUID


class LeadAssigneeBrief(BaseModel):
    """An executive eligible to own a lead, with their current active-lead load."""

    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    full_name: str
    role: str
    active_lead_count: int = 0


class LeadTransition(BaseModel):
    status: LeadStatus


class LeadConvert(BaseModel):
    """Convert an accepted lead → customer + order + invoice from an approved quote."""
    quotation_id: uuid.UUID
    order_type: OrderType = OrderType.CASH
    # Complete billing address captured on the conversion summary screen.
    billing_address: str | None = Field(default=None, max_length=500)
    # Where the goods ship — captured up front so the invoice can show Ship-To and
    # the delivery step is pre-filled (never asked again).
    delivery_address: str | None = Field(default=None, max_length=500)


class LeadOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    franchise_name: str | None = None
    lead_number: str
    customer_name: str
    phone: str | None
    city: str | None
    taluk: str | None
    address: str | None = None
    pincode: str | None = None
    email: str | None = None
    source: str | None
    application_type: str | None
    requirements: list[LeadRequirementItemOut] = []
    franchise_zone: str | None
    assigned_to_id: uuid.UUID | None
    assigned_to_name: str | None = None
    status: str
    next_follow_up: date | None
    # From the order this lead converted into (batch-attached; None until then).
    expected_delivery_on: date | None = None
    inquiry_date: datetime | None = None
    notes: str | None
    converted_customer_id: uuid.UUID | None
    created_at: datetime


class LeadConvertOut(BaseModel):
    """Result of converting a lead: the created customer + order. The invoice is
    generated later, after the order's serial numbers are captured."""
    customer: CustomerOut
    order: OrderOut
    invoice: InvoiceOut | None = None
