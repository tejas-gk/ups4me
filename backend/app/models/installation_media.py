from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import ForeignKey, LargeBinary, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class MediaKind(StrEnum):
    """Site photo vs. the customer's acceptance signature (SOW §7, Notes)."""

    PHOTO = "photo"
    SIGNATURE = "signature"


class InstallationMedia(UUIDPkMixin, TimestampMixin, Base):
    """A photo or customer signature attached to an installation job (SOW §7/§19).

    Binary is stored inline (BYTEA) — the deployment has no object store; this keeps
    the feature self-contained. A size cap is enforced in the service layer.
    """

    __tablename__ = "installation_media"

    installation_job_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("installation_jobs.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    kind: Mapped[str] = mapped_column(String(20), nullable=False)
    content_type: Mapped[str] = mapped_column(String(60), nullable=False, default="image/png")
    caption: Mapped[str | None] = mapped_column(String(200), nullable=True)
    data: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
