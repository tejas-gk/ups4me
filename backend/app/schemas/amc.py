from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal

from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

class CustomerBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    phone: str | None = None


class AMCPlanBrief(BaseModel):
    """The admin-configured plan a contract was sold from (authoritative terms)."""
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    months: int
    visits_included: int
    cost: Decimal


class AMCContractCreate(BaseModel):
    customer_id: uuid.UUID
    amc_plan_id: uuid.UUID  # the admin-configured plan this contract is sold from
    product_id: uuid.UUID | None = None  # the installed unit this AMC covers
    product_name: str | None = Field(default=None, max_length=200)
    ups4me_serial: str | None = Field(default=None, max_length=100)
    warranty_id: uuid.UUID | None = None
    amount: Decimal | None = Field(default=None, ge=0)  # override; defaults to the plan cost
    start_date: date | None = None  # defaults to today
    notes: str | None = None
    franchise_id: uuid.UUID | None = None  # HO may set; franchise users forced to own


class AMCRenew(BaseModel):
    """Renew an active/expired contract into a new term (SOW §9: renewals)."""

    amc_plan_id: uuid.UUID | None = None  # defaults to the previous contract's plan
    amount: Decimal | None = Field(default=None, ge=0)  # override; defaults to the plan cost
    start_date: date | None = None  # defaults to max(today, previous end_date)
    notes: str | None = None


class AMCVisitCreate(BaseModel):
    visited_on: date | None = None  # defaults to today
    summary: str | None = None
    service_request_id: uuid.UUID | None = None
    technician_id: uuid.UUID | None = None


class AMCVisitOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    visited_on: date
    summary: str | None
    service_request_id: uuid.UUID | None
    technician_id: uuid.UUID | None
    created_at: datetime


class AMCCancelIn(BaseModel):
    """Cancel a contract. An unpaid AMC just needs an optional reason; a PAID one
    (HO / Finance only) must record why and what is refunded (UAT E2)."""

    reason: str | None = Field(default=None, max_length=500)
    refund: Literal["full", "partial", "none"] | None = None
    refund_amount: Decimal | None = Field(default=None, ge=0)

    @model_validator(mode="after")
    def _partial_needs_amount(self) -> "AMCCancelIn":
        if self.refund == "partial" and not self.refund_amount:
            raise ValueError("Enter the partial refund amount")
        return self


class AMCCancellationOut(BaseModel):
    reason: str | None = None
    refund: str | None = None
    refund_amount: Decimal | None = None
    cancelled_by: str | None = None
    cancelled_at: datetime | None = None


class AMCContractOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    contract_number: str
    customer_id: uuid.UUID
    customer: CustomerBrief | None = None
    warranty_id: uuid.UUID | None
    product_id: uuid.UUID | None = None
    product_name: str | None
    ups4me_serial: str | None
    plan_type: str  # legacy/vestigial — `plan` is authoritative
    amc_plan_id: uuid.UUID | None = None
    plan: AMCPlanBrief | None = None
    payment_completed: bool = False
    invoice_id: uuid.UUID | None = None
    status: str
    months: int
    start_date: date
    end_date: date
    amount: Decimal
    visits_included: int
    visits_used: int
    visits_remaining: int
    notes: str | None
    previous_contract_id: uuid.UUID | None
    registered_at: datetime
    created_at: datetime
    visits: list[AMCVisitOut] = []
    # Set once cancelled: reason + refund decision (paid contracts).
    cancellation: AMCCancellationOut | None = None


class AMCStatusCount(BaseModel):
    status: str
    count: int


class AMCSummaryOut(BaseModel):
    by_status: list[AMCStatusCount]
    active: int
    expiring_soon: int  # active & end_date within the reminder window
    expired: int
    total: int
