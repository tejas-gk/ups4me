from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.support_case import SupportCaseStatus


class SupportCaseCreate(BaseModel):
    # Target franchise whose customer support will handle it (HO CS chooses; a
    # franchise-bound CS is pinned to their own franchise server-side).
    franchise_id: uuid.UUID | None = None
    customer_id: uuid.UUID | None = None
    customer_name: str | None = Field(default=None, max_length=200)
    customer_phone: str | None = Field(default=None, max_length=50)
    subject: str = Field(min_length=1, max_length=300)
    details: str = Field(min_length=1)
    ref_order_id: uuid.UUID | None = None
    ref_service_request_id: uuid.UUID | None = None
    # None = auto-assign the least-loaded customer support in the target franchise.
    assigned_to_id: uuid.UUID | None = None


class SupportCaseAssign(BaseModel):
    assigned_to_id: uuid.UUID | None = None  # None → auto-assign least-loaded


class SupportCaseUpdate(BaseModel):
    status: SupportCaseStatus | None = None
    resolution_note: str | None = None
    subject: str | None = Field(default=None, max_length=300)
    details: str | None = None


class SupportCaseOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    case_number: str
    franchise_id: uuid.UUID
    franchise_name: str | None = None
    customer_id: uuid.UUID | None
    customer_name: str | None = None
    display_customer_name: str | None = None
    customer_phone: str | None = None
    subject: str
    details: str
    ref_order_id: uuid.UUID | None = None
    ref_service_request_id: uuid.UUID | None = None
    status: str
    assigned_to_id: uuid.UUID | None = None
    assigned_to_name: str | None = None
    created_by_id: uuid.UUID | None = None
    resolution_note: str | None = None
    created_at: datetime
