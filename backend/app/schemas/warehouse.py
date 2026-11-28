from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.core.validators import GstinOpt, PanOpt, PhoneOpt


class WarehouseCreate(BaseModel):
    # `code` is auto-generated (WH-00001).
    name: str = Field(min_length=1, max_length=200)
    address: str | None = Field(default=None, max_length=500)
    contact_person: str | None = Field(default=None, max_length=200)
    phone: PhoneOpt = None
    email: str | None = Field(default=None, max_length=255)
    gstin: GstinOpt = None
    pan: PanOpt = None
    is_active: bool = True


class WarehouseUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    address: str | None = Field(default=None, max_length=500)
    contact_person: str | None = Field(default=None, max_length=200)
    phone: PhoneOpt = None
    email: str | None = Field(default=None, max_length=255)
    gstin: GstinOpt = None
    pan: PanOpt = None
    is_active: bool | None = None


class WarehouseOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    code: str
    name: str
    address: str | None
    contact_person: str | None
    phone: str | None
    email: str | None
    gstin: str | None
    pan: str | None
    is_active: bool
    created_at: datetime


class WarehouseBrief(BaseModel):
    """Embedded on purchase orders / dispatches so the UI can label the source."""

    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    code: str
