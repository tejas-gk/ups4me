from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel

from app.models.audit import AuditLog


class AuditEntryOut(BaseModel):
    id: uuid.UUID
    action: str
    resource_type: str | None
    resource_id: str | None
    actor_name: str | None = None
    actor_email: str | None = None
    actor_phone: str | None = None
    actor_role: str | None = None
    status_from: str | None = None
    status_to: str | None = None
    summary: str | None = None
    created_at: datetime

    @classmethod
    def from_model(cls, e: AuditLog) -> "AuditEntryOut":
        m = e.meta or {}
        return cls(
            id=e.id,
            action=e.action,
            resource_type=e.resource_type,
            resource_id=e.resource_id,
            actor_name=m.get("actor_name"),
            actor_email=m.get("actor_email"),
            actor_phone=m.get("actor_phone"),
            actor_role=m.get("actor_role"),
            status_from=m.get("status_from"),
            status_to=m.get("status_to"),
            summary=m.get("summary"),
            created_at=e.created_at,
        )
