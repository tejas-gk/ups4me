from __future__ import annotations

import uuid
from datetime import date, datetime
from enum import StrEnum

from sqlalchemy import Date, DateTime, ForeignKey, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class FollowupStatus(StrEnum):
    OPEN = "open"
    DONE = "done"


class LeadFollowup(UUIDPkMixin, TimestampMixin, Base):
    """A scheduled follow-up on a lead. Multiple may be open at once; each can be
    completed or rescheduled independently. lead.next_follow_up is kept as the
    earliest open due date (denormalised for list badges + the reminder cron)."""

    __tablename__ = "lead_followups"

    lead_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("leads.id", ondelete="CASCADE"), nullable=False, index=True
    )
    due_on: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    status: Mapped[str] = mapped_column(
        String(20), default=FollowupStatus.OPEN.value, nullable=False, index=True
    )
    note: Mapped[str | None] = mapped_column(String(500), nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
