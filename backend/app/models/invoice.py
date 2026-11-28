from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class InvoiceStatus(StrEnum):
    """GST invoice lifecycle (SOW §10/§11)."""

    ISSUED = "issued"
    PAID = "paid"
    CANCELLED = "cancelled"


class InvoiceKind(StrEnum):
    """What an invoice bills for. Sale invoices come from an order's quotation;
    warranty/amc invoices are single-line, order-less (raised on the spot)."""

    SALE = "sale"
    WARRANTY = "warranty"
    AMC = "amc"
    SERVICE = "service"


class Invoice(UUIDPkMixin, TimestampMixin, Base):
    """A GST invoice generated from an order. Line items are snapshotted from the
    order's quotation at generation time so the invoice stays immutable."""

    __tablename__ = "invoices"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    invoice_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)
    kind: Mapped[str] = mapped_column(
        String(20), default=InvoiceKind.SALE.value,
        server_default=text("'sale'"), nullable=False, index=True,
    )
    # Sale invoices link to an order; warranty/amc invoices are order-less.
    order_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("orders.id", ondelete="RESTRICT"), nullable=True, index=True
    )
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("customers.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    customer_name: Mapped[str] = mapped_column(String(200), nullable=False)
    customer_gstin: Mapped[str | None] = mapped_column(String(20), nullable=True)
    # Buyer snapshot + GST place-of-supply (immutable on the invoice).
    customer_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    # Ship-To (delivery) address snapshot; falls back to the billing address view-side.
    ship_to_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    customer_state: Mapped[str | None] = mapped_column(String(100), nullable=True)
    place_of_supply: Mapped[str | None] = mapped_column(String(100), nullable=True)
    reverse_charge: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)

    status: Mapped[str] = mapped_column(
        String(20), default=InvoiceStatus.ISSUED.value, nullable=False, index=True
    )
    subtotal: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    discount_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    gst_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    # GST split: intra-state → cgst+sgst; inter-state → igst.
    cgst: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    sgst: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    igst: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)

    issued_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    notes: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    data: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"), nullable=False)

    customer = relationship("Customer", lazy="joined")
    lines: Mapped[list["InvoiceLine"]] = relationship(
        "InvoiceLine",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="InvoiceLine.created_at",
    )


class InvoiceLine(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "invoice_lines"

    invoice_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("invoices.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    hsn_code: Mapped[str | None] = mapped_column(String(20), nullable=True)
    # UPS4ME serial numbers for this line's units (own-brand). Shown on the invoice
    # PDF; vendor serials are never invoiced (kept only in the customer record).
    ups4me_serials: Mapped[list] = mapped_column(
        JSONB, default=list, server_default=text("'[]'::jsonb"), nullable=False
    )
    unit_price: Mapped[Decimal] = mapped_column(Numeric(12, 2), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    discount_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal("0"), nullable=False)
    gst_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal("18"), nullable=False)
    line_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
