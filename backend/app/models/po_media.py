from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import ForeignKey, LargeBinary, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class POMediaKind(StrEnum):
    """Obtain-evidence for a vendor purchase order (SOW §12): ≥1 label photo +
    ≥2 product photos + the receiver's signature gate the 'obtained' step."""

    # Order-level evidence. The per-unit label/product shots moved to
    # inventory_item_media (they belong to the unit, not the paperwork);
    # the two legacy kinds stay readable so historical POs still render.
    SHIPMENT_PHOTO = "shipment_photo"
    RECEIVER_SIGNATURE = "receiver_signature"
    LABEL_PHOTO = "label_photo"  # legacy
    PRODUCT_PHOTO = "product_photo"  # legacy


class POMedia(UUIDPkMixin, TimestampMixin, Base):
    """A photo or signature attached to a purchase order's obtain flow (inline BYTEA)."""

    __tablename__ = "po_media"

    purchase_order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("purchase_orders.id", ondelete="CASCADE"),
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
