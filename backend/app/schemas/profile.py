from __future__ import annotations

import uuid

from pydantic import BaseModel, EmailStr, Field, field_validator


class ProfileUpdate(BaseModel):
    full_name: str | None = Field(default=None, min_length=1, max_length=200)
    phone: str | None = None
    avatar_url: str | None = None
    accent_color: str | None = Field(default=None, max_length=9)
    theme: str | None = Field(default=None, pattern="^(light|dark|system)$")
    locale: str | None = None
    timezone: str | None = None

    @field_validator("accent_color")
    @classmethod
    def _hex(cls, v: str | None) -> str | None:
        if v is None:
            return v
        if not v.startswith("#") or len(v) not in (4, 7):
            raise ValueError("accent_color must be a hex color like #7A5AF8")
        return v


class ChangePasswordRequest(BaseModel):
    current_password: str
    new_password: str = Field(min_length=8, max_length=128)


class ChangeEmailRequest(BaseModel):
    new_email: EmailStr
    current_password: str


class FranchiseScopeIn(BaseModel):
    """HO Executive's persisted franchise selection (empty = all franchises)."""
    franchise_ids: list[uuid.UUID] = Field(default_factory=list)


class FranchiseScopeOut(BaseModel):
    franchise_ids: list[uuid.UUID]
