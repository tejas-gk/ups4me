from __future__ import annotations

import uuid

from pydantic import BaseModel, ConfigDict, Field


class JobChecklistItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    order: int
    label: str
    required: bool
    checked: bool
    note: str | None


class ChecklistItemUpdate(BaseModel):
    id: uuid.UUID
    checked: bool
    note: str | None = Field(default=None, max_length=500)


class ChecklistSubmit(BaseModel):
    items: list[ChecklistItemUpdate]
