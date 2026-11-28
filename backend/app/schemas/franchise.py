from __future__ import annotations

import uuid
from datetime import datetime
from typing import Annotated

from pydantic import BaseModel, BeforeValidator, ConfigDict, Field

from app.core.validators import GstinOpt, IfscOpt, PanOpt, PhoneOpt, validate_code
from app.models.franchise import FranchiseType


class _GstSeller(BaseModel):
    gstin: GstinOpt = None
    state: str | None = Field(default=None, max_length=100)
    state_code: str | None = Field(default=None, max_length=2)
    pan: PanOpt = None
    bank_name: str | None = Field(default=None, max_length=120)
    bank_account: str | None = Field(default=None, max_length=40)
    bank_ifsc: IfscOpt = None


class FranchiseCreate(_GstSeller):
    name: str = Field(min_length=1, max_length=200)
    type: FranchiseType = FranchiseType.FRANCHISE
    # Manual, short, alphanumeric — it prefixes every franchise-scoped code
    # (<CODE>-ORD-00001, etc.), so it is capped at 5 chars.
    # Validated via validate_code so the error names the rule instead of printing a regex.
    code: Annotated[str, BeforeValidator(validate_code("Franchise code", max_length=5))] = Field(
        min_length=1
    )
    contact_person: str | None = Field(default=None, max_length=200)
    address: str | None = None
    phone: PhoneOpt = None
    email: str | None = None


class FranchiseUpdate(_GstSeller):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    type: FranchiseType | None = None
    contact_person: str | None = Field(default=None, max_length=200)
    address: str | None = None
    phone: PhoneOpt = None
    email: str | None = None
    is_active: bool | None = None


class FranchiseDeleteOut(BaseModel):
    """Summary of a hard franchise purge — what was irreversibly wiped."""
    message: str
    wiped: dict[str, int]


class FranchiseOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    code: str
    type: str
    contact_person: str | None
    address: str | None
    phone: str | None
    email: str | None
    is_active: bool
    gstin: str | None
    state: str | None
    state_code: str | None
    pan: str | None
    bank_name: str | None
    bank_account: str | None
    bank_ifsc: str | None
    created_at: datetime
