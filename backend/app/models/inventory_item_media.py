from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import ForeignKey, LargeBinary, String, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class InventoryItemMediaKind(StrEnum):
    """Per-unit evidence captured while serialising a unit. Both are OPTIONAL —
    tagging never blocks on a photo."""

    LABEL_PHOTO = "label_photo"
    PRODUCT_PHOTO = "product_photo"


class InventoryItemMedia(UUIDPkMixin, TimestampMixin, Base):
    """A photo bound to ONE serialised unit (inline BYTEA), so the label and the
    product shot travel with the unit rather than with the purchase order or
    dispatch it happened to arrive on.

    At most one of each kind per unit — re-uploading replaces the existing row.
    """

    __tablename__ = "inventory_item_media"
    __table_args__ = (
        UniqueConstraint("inventory_item_id", "kind", name="uq_inventory_item_media_kind"),
    )

    inventory_item_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("inventory_items.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    kind: Mapped[str] = mapped_column(String(20), nullable=False)
    content_type: Mapped[str] = mapped_column(String(60), nullable=False, default="image/png")
    data: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
