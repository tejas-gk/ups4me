from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, EmailStr, Field

from app.core.permissions import Role
from app.core.validators import PhoneOpt


class FranchiseBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    code: str


class UserBase(BaseModel):
    email: EmailStr
    full_name: str = Field(min_length=1, max_length=200)
    phone: PhoneOpt = None
    role: Role
    franchise_id: uuid.UUID | None = None


class UserCreate(UserBase):
    # Optional; if omitted the user gets a set-password email on first login.
    password: str | None = Field(default=None, min_length=8, max_length=128)


class UserUpdate(BaseModel):
    full_name: str | None = Field(default=None, min_length=1, max_length=200)
    phone: PhoneOpt = None
    role: Role | None = None
    franchise_id: uuid.UUID | None = None
    is_active: bool | None = None


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    email: EmailStr
    full_name: str
    phone: str | None
    role: Role
    franchise_id: uuid.UUID | None
    franchise: FranchiseBrief | None
    active_franchise_ids: list[uuid.UUID] = []
    is_active: bool
    is_verified: bool
    avatar_url: str | None
    accent_color: str
    theme: str
    last_login_at: datetime | None
    created_at: datetime
