from __future__ import annotations

import uuid
from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.warranty import WarrantyCoverage


class WarrantyOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_name: str | None
    ups4me_serial: str | None
    vendor_serial: str | None = None
    months: int
    extended_months: int
    total_months: int
    vendor_warranty_months: int | None = None
    coverage_type: str
    start_date: date
    end_date: date
    status: str
    registered_at: datetime
    customer_name: str | None = None


class WarrantyUpdate(BaseModel):
    """Classify a warranty as on-site or off-site (SOW §8, Note 08)."""

    coverage_type: WarrantyCoverage


class WarrantyExtend(BaseModel):
    """Add paid extended cover on top of the base warranty (SOW §8)."""

    additional_months: int = Field(ge=1, le=120)


# --- Extended-warranty request flow (technician → finance/HO approval) ---
class WarrantyExtensionRequestIn(BaseModel):
    warranty_ids: list[uuid.UUID] = Field(min_length=1)
    total_months: int = Field(ge=1, le=240)
    note: str | None = Field(default=None, max_length=500)


# --- Customer-scoped extended-warranty sale (customer support / sales) ---
class WarrantyExtensionLineIn(BaseModel):
    warranty_id: uuid.UUID
    extra_months: int = Field(ge=1, le=240)
    cost: float = Field(ge=0)


class WarrantyCustomerExtensionIn(BaseModel):
    customer_id: uuid.UUID
    lines: list[WarrantyExtensionLineIn] = Field(min_length=1)
    note: str | None = Field(default=None, max_length=500)


class WarrantyExtensionDecisionIn(BaseModel):
    approve: bool
    amount: float | None = Field(default=None, ge=0)
    note: str | None = Field(default=None, max_length=500)


class WarrantyExtensionRequestOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    installation_job_id: uuid.UUID | None = None
    customer_id: uuid.UUID
    customer_name: str | None = None
    warranty_ids: list[uuid.UUID]
    product_names: list[str] = []
    total_months: int | None = None
    lines: list[dict] = []
    proposed_amount: float | None = None
    note: str | None
    status: str
    amount: float | None
    invoice_id: uuid.UUID | None
    decision_note: str | None
    created_at: datetime
