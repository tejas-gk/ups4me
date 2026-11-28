from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal

from pydantic import BaseModel, ConfigDict, Field


class SparePartItemIn(BaseModel):
    product_id: uuid.UUID
    quantity: int = Field(default=1, ge=1)


class SparePartItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    product_name: str
    quantity: int
    unit_price: Decimal


class SparePartRequestCreate(BaseModel):
    service_request_id: uuid.UUID
    items: list[SparePartItemIn] = Field(min_length=1)
    note: str | None = Field(default=None, max_length=1000)


class SparePartDecision(BaseModel):
    approve: bool
    note: str | None = Field(default=None, max_length=1000)


class SparePartRequestOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    service_request_id: uuid.UUID
    franchise_id: uuid.UUID
    status: str
    note: str | None
    decision_note: str | None
    items: list[SparePartItemOut]
    created_at: datetime


class SparePartReturnCreate(BaseModel):
    service_request_id: uuid.UUID | None = None
    product_id: uuid.UUID | None = None
    name: str = Field(min_length=1, max_length=300)
    description: str | None = Field(default=None, max_length=2000)
    serial: str | None = Field(default=None, max_length=100)
    fault: str = Field(min_length=1, max_length=2000)


class SparePartReturnOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    service_request_id: uuid.UUID | None
    franchise_id: uuid.UUID
    product_id: uuid.UUID | None
    name: str
    description: str | None
    serial: str | None
    fault: str
    status: str
    created_at: datetime


class SparePartReturnMediaIn(BaseModel):
    content_type: str | None = Field(default="image/png", max_length=60)
    data_base64: str
    caption: str | None = Field(default=None, max_length=200)


class SparePartReturnMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    spare_part_return_id: uuid.UUID
    kind: str
    content_type: str
    created_at: datetime
