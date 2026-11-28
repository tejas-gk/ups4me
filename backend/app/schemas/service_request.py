from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field

from app.models.service_request import (
    RequestSource,
    ServicePriority,
    ServiceType,
)


class CustomerBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    phone: str | None
    site_address: str | None


class TechnicianBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    full_name: str


class ServiceItemIn(BaseModel):
    product_id: uuid.UUID
    quantity: int = Field(default=1, ge=1)


class ServiceItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    description: str
    quantity: int


class ServiceRequestCreate(BaseModel):
    customer_id: uuid.UUID
    order_id: uuid.UUID | None = None
    items: list[ServiceItemIn] = Field(default_factory=list)
    serial_number: str | None = Field(default=None, max_length=100)
    service_type: ServiceType = ServiceType.REPAIR
    service_category: str | None = Field(default=None, max_length=100)
    request_source: RequestSource = RequestSource.CALL
    priority: ServicePriority = ServicePriority.MEDIUM
    complaint: str | None = None
    # Editable contact/address snapshot (defaulted from customer + last invoice).
    service_address: str | None = Field(default=None, max_length=500)
    contact_name: str | None = Field(default=None, max_length=200)
    contact_phone: str | None = Field(default=None, max_length=50)
    scheduled_at: datetime | None = None


class ServiceRequestAssign(BaseModel):
    technician_id: uuid.UUID
    scheduled_at: datetime | None = None


class ServiceOverrideIn(BaseModel):
    amount: Decimal = Field(ge=0)
    note: str | None = Field(default=None, max_length=1000)


class ServiceOverrideDecision(BaseModel):
    approve: bool
    note: str | None = Field(default=None, max_length=1000)


class ServiceCoveragePreviewOut(BaseModel):
    """What a new request for (customer, products) would resolve to, before creation."""

    coverage_type: str  # none | warranty | amc
    warranty_coverage: str | None = None  # onsite | offsite when warranty-covered
    service_charge: Decimal


class ServiceInvoiceLineOut(BaseModel):
    description: str
    amount: Decimal


class ServiceInvoicePreviewOut(BaseModel):
    coverage_type: str
    service_charge: Decimal
    parts_cost: Decimal
    lines: list[ServiceInvoiceLineOut]
    subtotal: Decimal
    override_amount: Decimal | None
    override_status: str
    invoice_id: uuid.UUID | None


class ServiceStageUpdate(BaseModel):
    """Partial update of stage fields (inspection / execution / billing / feedback)."""

    technician_notes: str | None = None
    inspection_report: str | None = None
    estimate_amount: Decimal | None = None
    customer_approved: bool | None = None
    work_performed: str | None = None
    service_charge: Decimal | None = None
    parts_cost: Decimal | None = None
    invoice_number: str | None = Field(default=None, max_length=100)
    payment_status: str | None = Field(default=None, max_length=20)
    rating: int | None = Field(default=None, ge=1, le=5)
    customer_comments: str | None = None
    resolution: str | None = Field(default=None, max_length=30)
    next_follow_up: date | None = None


class ServiceRequestOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    franchise_name: str | None = None
    service_number: str
    status: str
    service_type: str
    service_category: str | None
    request_source: str
    priority: str
    complaint: str | None
    warranty_status: str | None
    amc_status: str | None
    serial_number: str | None
    product_id: uuid.UUID | None
    order_id: uuid.UUID | None = None
    warranty_id: uuid.UUID | None = None
    amc_id: uuid.UUID | None = None
    coverage_type: str = "none"
    # onsite | offsite when warranty-covered (technician visit vs unit brought in).
    warranty_coverage: str | None = None
    invoice_id: uuid.UUID | None = None
    service_address: str | None = None
    contact_name: str | None = None
    contact_phone: str | None = None
    items: list[ServiceItemOut] = []
    customer: CustomerBrief
    technician: TechnicianBrief | None = None
    technician_id: uuid.UUID | None
    scheduled_at: datetime | None
    technician_notes: str | None
    inspection_report: str | None
    estimate_amount: Decimal | None
    customer_approved: bool | None
    work_performed: str | None
    service_charge: Decimal | None
    parts_cost: Decimal | None
    invoice_number: str | None
    override_amount: Decimal | None = None
    override_status: str = "none"
    payment_status: str | None
    rating: int | None
    customer_comments: str | None
    resolution: str | None
    next_follow_up: date | None = None
    created_at: datetime
    completed_at: datetime | None = None
