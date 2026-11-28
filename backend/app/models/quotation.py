from __future__ import annotations

import uuid
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import Boolean, ForeignKey, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class QuotationStatus(StrEnum):
    """Quotation approval funnel (SOW §7)."""

    DRAFT = "draft"
    SUBMITTED = "submitted"
    APPROVED = "approved"
    REJECTED = "rejected"
    SENT = "sent"
    CONVERTED = "converted"
    EXPIRED = "expired"


class Quotation(UUIDPkMixin, TimestampMixin, Base):
    """A quotation for a lead/customer (SOW §6/§7)."""

    __tablename__ = "quotations"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("franchises.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    quote_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)
    lead_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("leads.id", ondelete="SET NULL"), nullable=True, index=True
    )
    # A quote raised directly for an EXISTING customer (no lead) binds here, so
    # conversion reuses that customer instead of creating a duplicate.
    customer_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("customers.id", ondelete="SET NULL"), nullable=True, index=True
    )
    customer_name: Mapped[str] = mapped_column(String(200), nullable=False)
    status: Mapped[str] = mapped_column(
        String(20), default=QuotationStatus.DRAFT.value, nullable=False, index=True
    )
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    # Totals (recomputed from lines on every save).
    subtotal: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    discount_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    gst_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    notes: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    # Delivery commitment as N days from the order date (SOW §2.3); the order
    # materialises this into a concrete date at conversion time.
    delivery_within_days: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # --- Versioning chain (rev 1, rev 2, …) ---
    # Every amendment/revert creates a NEW quotation row in the same chain; exactly
    # one row per chain is is_current. Older rows are read-only history.
    revision_number: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    is_current: Mapped[bool] = mapped_column(
        Boolean, server_default=text("true"), nullable=False, index=True
    )
    # Chain key = the first (rev 1) quotation's id. NULL means this row is its own
    # root (rev 1 not yet stamped); resolved to self by the service.
    root_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("quotations.id", ondelete="SET NULL"), nullable=True, index=True
    )
    previous_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("quotations.id", ondelete="SET NULL"), nullable=True
    )
    data: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"), nullable=False)

    @property
    def expected_delivery_on(self):
        """The delivery date this quote promises: raised-on + `delivery_within_days`.
        The order materialises a concrete date at conversion; until then this is
        what the customer was told."""
        if self.delivery_within_days is None or self.created_at is None:
            return None
        from datetime import timedelta

        return (self.created_at + timedelta(days=self.delivery_within_days)).date()

    lines: Mapped[list["QuotationLine"]] = relationship(
        "QuotationLine",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="QuotationLine.created_at",
    )
    # Orders converted from this quotation (0 or 1) — for the quote→order link.
    orders = relationship(
        "Order", lazy="selectin", viewonly=True,
        primaryjoin="Quotation.id == foreign(Order.quotation_id)",
    )

    @property
    def chain_id(self) -> uuid.UUID:
        """The chain key: root_id, or this row's own id when it is rev 1."""
        return self.root_id or self.id

    @property
    def order_id(self) -> uuid.UUID | None:
        return self.orders[0].id if self.orders else None

    @property
    def order_number(self) -> str | None:
        return self.orders[0].order_number if self.orders else None


class QuotationLine(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "quotation_lines"

    quotation_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("quotations.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    unit_price: Mapped[Decimal] = mapped_column(Numeric(12, 2), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    discount_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal("0"), nullable=False)
    gst_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal("18"), nullable=False)
    line_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
