from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import DateTime, ForeignKey, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class ExtensionStatus(StrEnum):
    PENDING = "pending"
    APPROVED = "approved"
    REJECTED = "rejected"


class WarrantyExtensionRequest(UUIDPkMixin, TimestampMixin, Base):
    """A technician's on-the-spot request to extend warranty on one or more of a
    job's products. Finance (primary) or HO approve it, set the price, and an
    order-less warranty invoice is generated."""

    __tablename__ = "warranty_extension_requests"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    # NULL for a customer-scoped sale by customer support / sales (no install job);
    # set for the technician's on-the-job request.
    installation_job_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("installation_jobs.id", ondelete="CASCADE"), nullable=True, index=True
    )
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("customers.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    # Warranty ids the extension applies to (multiselect of the customer's products).
    warranty_ids: Mapped[list] = mapped_column(
        JSONB, default=list, server_default=text("'[]'::jsonb"), nullable=False
    )
    # Technician path: total desired warranty duration in months (uniform across the
    # selected warranties). NULL for the customer path, which uses per-line `lines`.
    total_months: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # Customer path: per-line [{warranty_id, extra_months, cost}] — each product's
    # extra time + proposed cost (finance approves the total cost).
    lines: Mapped[list] = mapped_column(
        JSONB, default=list, server_default=text("'[]'::jsonb"), nullable=False
    )
    # Sum of the proposed per-line costs (finance may set a different final amount).
    proposed_amount: Mapped[Decimal | None] = mapped_column(Numeric(12, 2), nullable=True)
    note: Mapped[str | None] = mapped_column(String(500), nullable=True)
    status: Mapped[str] = mapped_column(
        String(20), default=ExtensionStatus.PENDING.value,
        server_default=text("'pending'"), nullable=False, index=True,
    )
    amount: Mapped[Decimal | None] = mapped_column(Numeric(12, 2), nullable=True)
    invoice_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("invoices.id", ondelete="SET NULL"), nullable=True
    )
    requested_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    decided_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    decision_note: Mapped[str | None] = mapped_column(String(500), nullable=True)
