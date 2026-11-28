from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import DateTime, ForeignKey, Integer, LargeBinary, Numeric, String, Text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class SparePartRequestStatus(StrEnum):
    PENDING = "pending"      # technician requested, awaiting service-manager decision
    APPROVED = "approved"    # SM approved (not yet fulfilled)
    FULFILLED = "fulfilled"  # SM picked franchise stock → consumed on the service
    REJECTED = "rejected"
    CANCELLED = "cancelled"  # technician withdrew the request


class SparePartRequest(UUIDPkMixin, TimestampMixin, Base):
    """A technician's request for spare parts during a service (SOW §22)."""

    __tablename__ = "spare_part_requests"

    service_request_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("service_requests.id", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    status: Mapped[str] = mapped_column(
        String(20), default=SparePartRequestStatus.PENDING.value, nullable=False, index=True
    )
    note: Mapped[str | None] = mapped_column(Text, nullable=True)
    requested_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    decided_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    decision_note: Mapped[str | None] = mapped_column(Text, nullable=True)

    items: Mapped[list["SparePartRequestItem"]] = relationship(
        "SparePartRequestItem",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="SparePartRequestItem.created_at",
    )


class SparePartRequestItem(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "spare_part_request_items"

    spare_part_request_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("spare_part_requests.id", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    product_name: Mapped[str] = mapped_column(String(300), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    unit_price: Mapped[Decimal] = mapped_column(Numeric(12, 2), default=Decimal("0"), nullable=False)


class SparePartReturnStatus(StrEnum):
    PENDING = "pending"    # technician submitted, awaiting SM review
    ACCEPTED = "accepted"  # SM accepted → landed as a faulty inventory unit


class SparePartReturn(UUIDPkMixin, TimestampMixin, Base):
    """A faulty spare part returned from the field (SOW §22). On SM acceptance it
    becomes a franchise-owned inventory unit tagged 'faulty'."""

    __tablename__ = "spare_part_returns"

    service_request_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("service_requests.id", ondelete="SET NULL"), nullable=True, index=True
    )
    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    name: Mapped[str] = mapped_column(String(300), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    serial: Mapped[str | None] = mapped_column(String(100), nullable=True)
    fault: Mapped[str] = mapped_column(Text, nullable=False)
    status: Mapped[str] = mapped_column(
        String(20), default=SparePartReturnStatus.PENDING.value, nullable=False, index=True
    )
    requested_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    decided_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    inventory_item_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("inventory_items.id", ondelete="SET NULL"), nullable=True
    )

    media: Mapped[list["SparePartReturnMedia"]] = relationship(
        "SparePartReturnMedia",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="SparePartReturnMedia.created_at",
    )


class SparePartReturnMedia(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "spare_part_return_media"

    spare_part_return_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("spare_part_returns.id", ondelete="CASCADE"),
        nullable=False, index=True,
    )
    kind: Mapped[str] = mapped_column(String(20), nullable=False, default="return_photo")
    content_type: Mapped[str] = mapped_column(String(60), nullable=False, default="image/png")
    caption: Mapped[str | None] = mapped_column(String(200), nullable=True)
    data: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
