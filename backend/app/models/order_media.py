from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import ForeignKey, LargeBinary, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class OrderMediaKind(StrEnum):
    """Delivery evidence (SOW §6). Cargo photos + acknowledger signature gate the
    dispatch step; proof-of-delivery photos gate the delivered step."""

    CARGO_PHOTO = "cargo_photo"
    ACK_SIGNATURE = "ack_signature"
    POD_PHOTO = "pod_photo"
    # Customer/receiver signs on delivery (UAT: captured by the logistics executive).
    RECEIVER_SIGNATURE = "receiver_signature"


class OrderMedia(UUIDPkMixin, TimestampMixin, Base):
    """A photo or signature attached to an order's delivery flow. Binary stored inline
    (BYTEA) — mirrors installation_media; a size cap is enforced in the service layer."""

    __tablename__ = "order_media"

    order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("orders.id", ondelete="CASCADE"),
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
