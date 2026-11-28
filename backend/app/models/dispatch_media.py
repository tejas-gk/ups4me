from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import ForeignKey, LargeBinary, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class DispatchMediaKind(StrEnum):
    """Dispatch evidence: cargo photos gate the dispatched step; POD photos +
    receiver signature gate the received step (SOW §13)."""

    SHIPMENT_PHOTO = "shipment_photo"
    POD_PHOTO = "pod_photo"
    RECEIVER_SIGNATURE = "receiver_signature"
    CARGO_PHOTO = "cargo_photo"  # legacy — superseded by SHIPMENT_PHOTO


class DispatchMedia(UUIDPkMixin, TimestampMixin, Base):
    """A photo or signature on a dispatch order (inline BYTEA)."""

    __tablename__ = "dispatch_media"

    dispatch_order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("dispatch_orders.id", ondelete="CASCADE"),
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
