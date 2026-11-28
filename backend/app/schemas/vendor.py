from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field
from app.core.validators import GstinOpt, PanOpt, PhoneOpt


class VendorCreate(BaseModel):
    # `code` is auto-generated (VN-00001).
    name: str = Field(min_length=1, max_length=200)
    contact_person: str | None = Field(default=None, max_length=120)
    phone: PhoneOpt = None
    email: str | None = Field(default=None, max_length=255)
    address: str | None = Field(default=None, max_length=500)
    gstin: GstinOpt = None
    pan: PanOpt = None
    is_active: bool = True


class VendorUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    contact_person: str | None = Field(default=None, max_length=120)
    phone: PhoneOpt = None
    email: str | None = Field(default=None, max_length=255)
    address: str | None = Field(default=None, max_length=500)
    gstin: GstinOpt = None
    pan: PanOpt = None
    is_active: bool | None = None


class VendorOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    code: str
    name: str
    contact_person: str | None
    phone: str | None
    email: str | None
    address: str | None
    gstin: str | None
    pan: str | None
    is_active: bool
    archived_at: datetime | None = None
    created_at: datetime


class VendorBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    code: str
