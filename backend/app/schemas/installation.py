from __future__ import annotations

import uuid
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field


class CustomerBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    phone: str | None
    site_address: str | None


class WarrantyBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    product_name: str | None
    months: int
    extended_months: int
    start_date: date
    end_date: date
    ups4me_serial: str | None
    status: str


class InstallationJobItemIn(BaseModel):
    product_id: uuid.UUID
    description: str | None = Field(default=None, max_length=300)
    quantity: int = Field(default=1, ge=1)


class InstallationJobItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    description: str | None
    quantity: int


class InstallationJobCreate(BaseModel):
    customer_id: uuid.UUID
    technician_id: uuid.UUID | None = None
    order_id: uuid.UUID | None = None
    invoice_id: uuid.UUID | None = None
    invoice_number: str | None = Field(default=None, max_length=100)
    site_address: str | None = Field(default=None, max_length=500)
    slot_start: datetime | None = None
    slot_end: datetime | None = None
    # Products to install — chosen from the order's invoice lines (no free text).
    items: list[InstallationJobItemIn] = Field(default_factory=list)


class InstallationJobAssign(BaseModel):
    technician_id: uuid.UUID


class InstallationJobReschedule(BaseModel):
    """Edit a not-yet-started installation job: reassign the technician, change the
    date/site, and/or re-pick the products to install. All fields optional."""
    technician_id: uuid.UUID | None = None
    site_address: str | None = Field(default=None, max_length=500)
    slot_start: datetime | None = None
    slot_end: datetime | None = None
    # If provided, replaces the product list (each must be on the order's invoice).
    items: list[InstallationJobItemIn] | None = None


class TechnicianBrief(BaseModel):
    """Assignable technician (for the dispatch picker)."""

    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    full_name: str


class InstallationJobOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    status: str
    order_id: uuid.UUID | None = None
    order_number: str | None = None
    invoice_id: uuid.UUID | None = None
    invoice_number: str | None
    product_name: str | None
    site_address: str | None
    slot_start: datetime | None
    slot_end: datetime | None
    technician_id: uuid.UUID | None
    technician_name: str | None = None
    customer: CustomerBrief
    items: list[InstallationJobItemOut] = []
    created_at: datetime
    completed_at: datetime | None = None
    # Progress (computed on the model)
    checklist_total: int = 0
    checklist_done: int = 0
    has_report: bool = False
    warranties: list[WarrantyBrief] = []
