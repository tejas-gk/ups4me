from __future__ import annotations

import uuid
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class AMCPlanIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    months: int = Field(default=12, ge=1, le=240)
    visits_included: int = Field(default=0, ge=0, le=100)
    cost: float = Field(default=0, ge=0)
    params: dict[str, Any] = Field(default_factory=dict)
    is_active: bool = True
    sort: int = 0


class AMCPlanOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    months: int
    visits_included: int
    cost: float
    params: dict[str, Any]
    is_active: bool
    sort: int


class AMCPurchaseIn(BaseModel):
    customer_id: uuid.UUID
    amc_plan_id: uuid.UUID
    amount: float | None = Field(default=None, ge=0)  # defaults to the plan's cost
    note: str | None = Field(default=None, max_length=500)
