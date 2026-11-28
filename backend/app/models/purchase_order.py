from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import Date, DateTime, ForeignKey, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class PurchaseOrderStatus(StrEnum):
    """Procure-to-stock lifecycle (SOW §12).

    requested (franchise/warehouse) -> approved (finance) -> ordered (warehouse
    issues to vendor) -> received (warehouse inward -> stock lands). rejected /
    cancelled are terminal side states.
    """

    REQUESTED = "requested"
    APPROVED = "approved"
    ORDERED = "ordered"
    # Some lines (or part of a line) inwarded; the rest still due from the vendor.
    PARTIALLY_RECEIVED = "partially_received"
    RECEIVED = "received"
    REJECTED = "rejected"
    CANCELLED = "cancelled"


class PurchaseOrder(UUIDPkMixin, TimestampMixin, Base):
    """A purchase order (SOW §12). ``franchise_id`` is the destination that
    receives the stock — denormalized so the raising franchise can track it."""

    __tablename__ = "purchase_orders"

    # NULL = an HO-warehouse vendor PO (procures into central/HO inventory). A
    # non-null franchise_id keeps the legacy franchise-destined behaviour.
    franchise_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=True, index=True
    )
    po_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)
    vendor_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("vendors.id", ondelete="SET NULL"), nullable=True
    )
    status: Mapped[str] = mapped_column(
        String(20), default=PurchaseOrderStatus.REQUESTED.value, nullable=False, index=True
    )
    total_amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    # Destination warehouse (reference data only — stock stays one central pool).
    # SET NULL on delete; `delivery_address` keeps the stamped snapshot.
    warehouse_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("warehouses.id", ondelete="SET NULL"),
        nullable=True, index=True,
    )
    source_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    delivery_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    notes: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    approved_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    # Warehouse manager assigns a warehouse executive to physically obtain (inward) stock.
    assigned_executive_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    received_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    # When the vendor is expected to deliver (set when raising / placing the order).
    expected_delivery_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    data: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"), nullable=False)

    vendor = relationship("Vendor", lazy="joined")
    assigned_executive = relationship(
        "User", lazy="joined", foreign_keys=[assigned_executive_id]
    )

    @property
    def assigned_executive_name(self) -> str | None:
        return self.assigned_executive.full_name if self.assigned_executive else None
    warehouse = relationship("Warehouse", lazy="joined")

    lines: Mapped[list["PurchaseOrderLine"]] = relationship(
        "PurchaseOrderLine",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="PurchaseOrderLine.created_at",
    )
    media: Mapped[list["POMedia"]] = relationship(
        "POMedia",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="POMedia.created_at",
    )


class PurchaseOrderLine(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "purchase_order_lines"

    purchase_order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("purchase_orders.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    # Unit cost is GST-EXCLUSIVE; gst_percent is the input GST on this line
    # (NULL → company rate). line_total stays the taxable (excl-GST) amount.
    unit_cost: Mapped[Decimal] = mapped_column(Numeric(12, 2), default=Decimal("0"), nullable=False)
    gst_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 2), nullable=True)
    line_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    # Units inwarded so far (partial receiving); the line is complete at == quantity.
    received_qty: Mapped[int] = mapped_column(Integer, default=0, server_default="0", nullable=False)
