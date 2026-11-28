from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field

from app.models.service_report import ServiceMediaKind


# --- Checklist ---
class ServiceChecklistItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    order: int
    label: str
    required: bool
    checked: bool
    note: str | None


class ServiceChecklistItemUpdate(BaseModel):
    id: uuid.UUID
    checked: bool
    note: str | None = Field(default=None, max_length=300)


class ServiceChecklistSubmit(BaseModel):
    items: list[ServiceChecklistItemUpdate]


# --- Report ---
class ServiceReportItemIn(BaseModel):
    product_id: uuid.UUID | None = None
    note: str | None = Field(default=None, max_length=1000)
    readings: dict[str, Any] = Field(default_factory=dict)


class ServiceReportIn(BaseModel):
    issue_summary: str | None = Field(default=None, max_length=2000)
    fix_summary: str | None = Field(default=None, max_length=2000)
    remarks: str | None = Field(default=None, max_length=1000)
    items: list[ServiceReportItemIn] = Field(default_factory=list)
    # When true, validate (issue+fix, required readings, ≥N photos) and mark in_progress → done-ready.
    finalize: bool = False


class ServiceReportItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    description: str
    note: str | None
    readings: dict[str, Any]


class ServiceReportOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    issue_summary: str | None
    fix_summary: str | None
    remarks: str | None
    commissioned_at: datetime | None
    items: list[ServiceReportItemOut]


# --- Media ---
class ServiceMediaIn(BaseModel):
    kind: ServiceMediaKind
    content_type: str | None = Field(default="image/png", max_length=60)
    data_base64: str
    caption: str | None = Field(default=None, max_length=200)


class ServiceMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    service_request_id: uuid.UUID
    kind: str
    content_type: str
    caption: str | None
    created_at: datetime
