from __future__ import annotations

import uuid
from datetime import date, datetime
from enum import StrEnum

from sqlalchemy import Date, DateTime, ForeignKey, Integer, String, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class WarrantyCoverage(StrEnum):
    """On-site vs off-site (carry-in) service classification (SOW §8, Note 08)."""

    ONSITE = "onsite"
    OFFSITE = "offsite"


class Warranty(UUIDPkMixin, TimestampMixin, Base):
    """Auto-registered when an installation job is completed."""

    __tablename__ = "warranties"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("franchises.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    installation_job_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("installation_jobs.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    # One warranty per installed product on the job.
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    ups4me_serial: Mapped[str | None] = mapped_column(String(100), nullable=True, index=True)
    vendor_serial: Mapped[str | None] = mapped_column(String(100), nullable=True)
    product_name: Mapped[str | None] = mapped_column(String(200), nullable=True)
    # Base cover granted at registration; `extended_months` is any paid extension
    # added on top (SOW §8: extended-warranty management, e.g. +2 years).
    months: Mapped[int] = mapped_column(Integer, nullable=False)
    # Back-to-back vendor cover (informational; carried from the product/unit).
    vendor_warranty_months: Mapped[int | None] = mapped_column(Integer, nullable=True)
    extended_months: Mapped[int] = mapped_column(
        Integer, default=0, server_default=text("0"), nullable=False
    )
    coverage_type: Mapped[str] = mapped_column(
        String(20), default=WarrantyCoverage.ONSITE.value,
        server_default=text("'onsite'"), nullable=False,
    )
    start_date: Mapped[date] = mapped_column(Date, nullable=False)
    end_date: Mapped[date] = mapped_column(Date, nullable=False)
    registered_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    status: Mapped[str] = mapped_column(String(20), default="active", nullable=False)

    # Eager-loaded so the list endpoint can surface the customer name without a
    # lazy load in the async request path.
    customer = relationship("Customer", lazy="selectin")

    @property
    def customer_name(self) -> str | None:
        return self.customer.name if self.customer else None

    @property
    def total_months(self) -> int:
        return self.months + (self.extended_months or 0)
