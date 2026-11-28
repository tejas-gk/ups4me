from __future__ import annotations

import uuid
from datetime import date, datetime
from enum import StrEnum

from sqlalchemy import Date, DateTime, ForeignKey, Integer, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class DispatchStatus(StrEnum):
    """HO warehouse → franchisee serial-tracked transfer (SOW §13).

    requested (franchisee asks) → approved (warehouse picks serials, HO stock
    reserved) → dispatched (shipped, evidence) → received (franchisee confirms,
    stock lands). cancelled reverts reserved stock to HO.
    """

    REQUESTED = "requested"
    APPROVED = "approved"
    DISPATCHED = "dispatched"
    RECEIVED = "received"
    CANCELLED = "cancelled"


class DispatchOrder(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "dispatch_orders"

    dispatch_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)
    # Destination franchisee.
    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    status: Mapped[str] = mapped_column(
        String(20), default=DispatchStatus.REQUESTED.value, nullable=False, index=True
    )
    # Shipping details (set at the dispatched step).
    courier_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    transporter_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    transport_number: Mapped[str | None] = mapped_column(String(120), nullable=True)
    expected_delivery: Mapped[date | None] = mapped_column(Date, nullable=True)
    # Receipt acknowledgement (set at the received step).
    received_by: Mapped[str | None] = mapped_column(String(200), nullable=True)
    damage_report: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    receipt_notes: Mapped[str | None] = mapped_column(String(1000), nullable=True)

    requested_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    approved_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    # Warehouse manager assigns a warehouse executive to physically dispatch (ship).
    assigned_executive_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    # Franchise manager assigns a franchise executive to receive the incoming stock.
    receive_executive_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    dispatched_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    received_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    # Source warehouse the goods ship FROM (reference data only — stock stays
    # one central pool). SET NULL on delete.
    warehouse_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("warehouses.id", ondelete="SET NULL"),
        nullable=True, index=True,
    )
    data: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"), nullable=False)

    warehouse = relationship("Warehouse", lazy="joined")

    assigned_executive = relationship(
        "User", lazy="joined", foreign_keys=[assigned_executive_id]
    )
    receive_executive = relationship(
        "User", lazy="joined", foreign_keys=[receive_executive_id]
    )

    @property
    def assigned_executive_name(self) -> str | None:
        return self.assigned_executive.full_name if self.assigned_executive else None

    @property
    def receive_executive_name(self) -> str | None:
        return self.receive_executive.full_name if self.receive_executive else None

    @property
    def direct(self) -> bool:
        """Warehouse-initiated dispatch (no franchise request, born APPROVED)."""
        return bool((self.data or {}).get("direct"))

    lines: Mapped[list["DispatchOrderLine"]] = relationship(
        "DispatchOrderLine",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="DispatchOrderLine.created_at",
    )
    media: Mapped[list["DispatchMedia"]] = relationship(
        "DispatchMedia",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="DispatchMedia.created_at",
    )


class DispatchOrderLine(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "dispatch_order_lines"

    dispatch_order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("dispatch_orders.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    product_name: Mapped[str] = mapped_column(String(300), nullable=False)
    requested_qty: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    fulfilled_qty: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
