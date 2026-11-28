from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field
from app.core.validators import GstinOpt, PhoneOpt


class CustomerCreate(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    phone: PhoneOpt = None
    email: str | None = None
    site_address: str | None = None
    billing_address: str | None = None
    notes: str | None = None
    gstin: GstinOpt = None
    state: str | None = Field(default=None, max_length=100)
    state_code: str | None = Field(default=None, max_length=2)
    # HO roles may target a franchise; franchise roles are forced to their own.
    franchise_id: uuid.UUID | None = None


class CustomerUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    phone: PhoneOpt = None
    email: str | None = None
    site_address: str | None = None
    billing_address: str | None = None
    notes: str | None = None
    gstin: GstinOpt = None
    state: str | None = Field(default=None, max_length=100)
    state_code: str | None = Field(default=None, max_length=2)


class CustomerOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    franchise_name: str | None = None
    code: str | None = None
    name: str
    phone: str | None
    email: str | None
    site_address: str | None
    billing_address: str | None
    notes: str | None = None
    gstin: str | None
    state: str | None
    state_code: str | None
    created_at: datetime


class CustomerSerialOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    order_id: uuid.UUID
    product_id: uuid.UUID | None
    product_name: str | None
    unit_index: int
    ups4me_serial: str | None
    vendor_serial: str | None


class CustomerProductOut(BaseModel):
    """A product the customer owns, derived from their SALE invoices (serials
    attached when captured). Independent of whether serial rows exist."""
    product_id: uuid.UUID | None = None
    product_name: str
    quantity: int
    ups4me_serials: list[str] = []
    vendor_serials: list[str] = []
    invoice_number: str | None = None
    order_number: str | None = None
    issued_at: datetime | None = None
