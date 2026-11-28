from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.installation_media import MediaKind


class InstallationMediaCreate(BaseModel):
    kind: MediaKind
    content_type: str = Field(default="image/png", max_length=60)
    caption: str | None = Field(default=None, max_length=200)
    data_base64: str = Field(min_length=1)


class InstallationMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    installation_job_id: uuid.UUID
    kind: str
    content_type: str
    caption: str | None
    created_at: datetime
