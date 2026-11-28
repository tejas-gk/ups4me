from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class ReportItemIn(BaseModel):
    product_id: uuid.UUID | None = None
    installed: bool = True
    installed_qty: int = Field(default=1, ge=0)
    not_installed_reason: str | None = Field(default=None, max_length=500)
    # {reading_field_name: value} against the product type's reading fields.
    readings: dict[str, Any] = Field(default_factory=dict)


class ReportIn(BaseModel):
    remarks: str | None = Field(default=None, max_length=1000)
    items: list[ReportItemIn] = Field(default_factory=list)
    # When true, the report is validated (≥1 installed, required readings, ≥4 photos)
    # and the job advances to report_submitted; otherwise it is saved as a draft.
    finalize: bool = False


class ReportItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    description: str | None
    installed: bool
    installed_qty: int
    not_installed_reason: str | None
    readings: dict[str, Any]


class ReportOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    remarks: str | None
    commissioned_at: datetime | None
    items: list[ReportItemOut]
