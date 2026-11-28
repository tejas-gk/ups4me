from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import (
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class AMCPlanType(StrEnum):
    """AMC plans (SOW §9). The 3-year plan is called out explicitly in the SOW."""

    STANDARD = "standard"            # 1 year, preventive-maintenance labour
    COMPREHENSIVE = "comprehensive"  # 1 year, labour + parts
    THREE_YEAR = "three_year"        # 3-year AMC


class AMCStatus(StrEnum):
    ACTIVE = "active"
    EXPIRED = "expired"      # end_date passed (set by the daily reminder job)
    RENEWED = "renewed"      # superseded by a follow-on contract
    CANCELLED = "cancelled"


# Default preventive-maintenance visit allowance per plan.
DEFAULT_VISITS: dict[AMCPlanType, int] = {
    AMCPlanType.STANDARD: 2,
    AMCPlanType.COMPREHENSIVE: 4,
    AMCPlanType.THREE_YEAR: 12,
}
# Default coverage length (months) per plan.
DEFAULT_MONTHS: dict[AMCPlanType, int] = {
    AMCPlanType.STANDARD: 12,
    AMCPlanType.COMPREHENSIVE: 12,
    AMCPlanType.THREE_YEAR: 36,
}


class AMCContract(UUIDPkMixin, TimestampMixin, Base):
    """A paid Annual Maintenance Contract for a customer's UPS (SOW §9).

    Sold post-warranty (or alongside it); a contract covers a fixed number of
    preventive-maintenance visits over its term. ``previous_contract_id`` chains a
    renewal to the contract it replaces so the history is walkable.
    """

    __tablename__ = "amc_contracts"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("franchises.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    contract_number: Mapped[str] = mapped_column(String(30), unique=True, index=True, nullable=False)
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    warranty_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("warranties.id", ondelete="SET NULL"), nullable=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    product_name: Mapped[str | None] = mapped_column(String(200), nullable=True)
    ups4me_serial: Mapped[str | None] = mapped_column(String(100), nullable=True, index=True)

    plan_type: Mapped[str] = mapped_column(
        String(20), default=AMCPlanType.STANDARD.value,
        server_default=text("'standard'"), nullable=False,
    )
    # Admin-configured plan this contract was sold from (SOW §9). payment must be
    # marked complete before an AMC invoice can be generated.
    amc_plan_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("amc_plans.id", ondelete="SET NULL"), nullable=True
    )
    payment_completed: Mapped[bool] = mapped_column(
        Boolean, default=False, server_default=text("false"), nullable=False
    )
    invoice_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("invoices.id", ondelete="SET NULL"), nullable=True
    )
    status: Mapped[str] = mapped_column(
        String(20), default=AMCStatus.ACTIVE.value,
        server_default=text("'active'"), nullable=False, index=True,
    )
    months: Mapped[int] = mapped_column(Integer, nullable=False)
    start_date: Mapped[date] = mapped_column(Date, nullable=False)
    end_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    amount: Mapped[Decimal] = mapped_column(
        Numeric(12, 2), default=Decimal("0"), server_default=text("0"), nullable=False
    )
    visits_included: Mapped[int] = mapped_column(
        Integer, default=0, server_default=text("0"), nullable=False
    )
    visits_used: Mapped[int] = mapped_column(
        Integer, default=0, server_default=text("0"), nullable=False
    )
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    previous_contract_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("amc_contracts.id", ondelete="SET NULL"), nullable=True
    )
    registered_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    data: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )

    customer = relationship("Customer", lazy="selectin")
    plan = relationship("AMCPlan", lazy="selectin")  # admin-configured plan (authoritative)
    visits = relationship(
        "AMCVisit",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="AMCVisit.visited_on.desc()",
    )

    @property
    def customer_name(self) -> str | None:
        return self.customer.name if self.customer else None

    @property
    def visits_remaining(self) -> int:
        return max(0, self.visits_included - self.visits_used)

    @property
    def cancellation(self) -> dict | None:
        """Reason + refund decision recorded when the contract was cancelled."""
        return (self.data or {}).get("cancellation")


class AMCVisit(UUIDPkMixin, TimestampMixin, Base):
    """A preventive-maintenance visit logged against an AMC (SOW §9: service history)."""

    __tablename__ = "amc_visits"

    amc_contract_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("amc_contracts.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    visited_on: Mapped[date] = mapped_column(Date, nullable=False)
    summary: Mapped[str | None] = mapped_column(Text, nullable=True)
    service_request_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("service_requests.id", ondelete="SET NULL"), nullable=True
    )
    technician_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
