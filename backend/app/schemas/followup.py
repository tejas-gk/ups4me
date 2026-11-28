from __future__ import annotations

import uuid
from datetime import date, datetime

from typing import Annotated

from pydantic import AfterValidator, BaseModel, ConfigDict, Field


def _not_past(value: date) -> date:
    """A follow-up is a future commitment — a date already gone cannot be actioned."""
    if value < date.today():
        raise ValueError("Follow-up date cannot be in the past — pick today or a later date")
    return value


FutureDate = Annotated[date, AfterValidator(_not_past)]


class FollowupCreate(BaseModel):
    due_on: FutureDate
    note: str | None = Field(default=None, max_length=500)


class FollowupReschedule(BaseModel):
    due_on: FutureDate
    note: str | None = Field(default=None, max_length=500)


class FollowupOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    lead_id: uuid.UUID
    due_on: date
    status: str
    note: str | None
    completed_at: datetime | None
    created_at: datetime
