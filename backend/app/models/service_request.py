from __future__ import annotations

import uuid
from datetime import date, datetime
from enum import StrEnum

from sqlalchemy import Boolean, Date, DateTime, ForeignKey, Integer, Numeric, String, Text, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class ServiceStatus(StrEnum):
    """Service-request lifecycle (SOW §22).

    open -> assigned -> inspection_pending -> waiting_approval -> in_progress
    -> completed -> closed. parts_pending and cancelled are side states.
    """

    OPEN = "open"
    ASSIGNED = "assigned"
    INSPECTION_PENDING = "inspection_pending"
    WAITING_APPROVAL = "waiting_approval"
    PARTS_PENDING = "parts_pending"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"
    CLOSED = "closed"
    CANCELLED = "cancelled"


class ServiceType(StrEnum):
    REPAIR = "repair"
    WARRANTY_CLAIM = "warranty_claim"
    SPARE_PART = "spare_part"
    INSPECTION = "inspection"
    OTHER = "other"


class RequestSource(StrEnum):
    CALL = "call"
    WHATSAPP = "whatsapp"
    EMAIL = "email"
    WALK_IN = "walk_in"


class ServicePriority(StrEnum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    URGENT = "urgent"


class ServiceRequest(UUIDPkMixin, TimestampMixin, Base):
    """A post-sale service / support ticket (SOW §22).

    Linked to the customer (required) and optionally the product, order, and
    warranty it concerns. Franchise is derived from the linked customer.
    """

    __tablename__ = "service_requests"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("franchises.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    service_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)

    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    order_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("orders.id", ondelete="SET NULL"), nullable=True
    )
    warranty_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("warranties.id", ondelete="SET NULL"), nullable=True
    )
    amc_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("amc_contracts.id", ondelete="SET NULL"), nullable=True
    )
    # Resolved coverage across the selected products: none | warranty | amc.
    coverage_type: Mapped[str] = mapped_column(String(20), default="none", nullable=False)
    serial_number: Mapped[str | None] = mapped_column(String(100), nullable=True)

    # Editable service/contact snapshot (defaulted from the customer + last invoice).
    service_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    contact_name: Mapped[str | None] = mapped_column(String(200), nullable=True)
    contact_phone: Mapped[str | None] = mapped_column(String(50), nullable=True)

    # --- request ---
    service_type: Mapped[str] = mapped_column(
        String(30), default=ServiceType.REPAIR.value, nullable=False
    )
    service_category: Mapped[str | None] = mapped_column(String(100), nullable=True)
    request_source: Mapped[str] = mapped_column(
        String(20), default=RequestSource.CALL.value, nullable=False
    )
    priority: Mapped[str] = mapped_column(
        String(10), default=ServicePriority.MEDIUM.value, nullable=False, index=True
    )
    complaint: Mapped[str | None] = mapped_column(Text, nullable=True)
    warranty_status: Mapped[str | None] = mapped_column(String(30), nullable=True)
    amc_status: Mapped[str | None] = mapped_column(String(30), nullable=True)

    # --- assignment ---
    technician_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    assigned_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    assigned_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    scheduled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    # Scheduled complaint/support follow-up (SOW §10): a due date that the daily
    # reminder cron flags to the owning technician/support.
    next_follow_up: Mapped[date | None] = mapped_column(Date, nullable=True)
    technician_notes: Mapped[str | None] = mapped_column(Text, nullable=True)

    # --- inspection (gates approval) ---
    inspection_report: Mapped[str | None] = mapped_column(Text, nullable=True)
    estimate_amount: Mapped[float | None] = mapped_column(Numeric(12, 2), nullable=True)
    customer_approved: Mapped[bool | None] = mapped_column(Boolean, nullable=True)

    # --- billing / feedback summary ---
    work_performed: Mapped[str | None] = mapped_column(Text, nullable=True)
    service_charge: Mapped[float | None] = mapped_column(Numeric(12, 2), nullable=True)
    parts_cost: Mapped[float | None] = mapped_column(Numeric(12, 2), nullable=True)
    invoice_number: Mapped[str | None] = mapped_column(String(100), nullable=True)
    invoice_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("invoices.id", ondelete="SET NULL"), nullable=True
    )
    # Technician cost-override → SM approval gate: none | pending | approved | rejected.
    override_amount: Mapped[float | None] = mapped_column(Numeric(12, 2), nullable=True)
    override_status: Mapped[str] = mapped_column(String(20), default="none", nullable=False)
    override_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    override_note: Mapped[str | None] = mapped_column(Text, nullable=True)
    payment_status: Mapped[str | None] = mapped_column(String(20), nullable=True)
    rating: Mapped[int | None] = mapped_column(nullable=True)
    customer_comments: Mapped[str | None] = mapped_column(Text, nullable=True)
    resolution: Mapped[str | None] = mapped_column(String(30), nullable=True)

    status: Mapped[str] = mapped_column(
        String(30), default=ServiceStatus.OPEN.value, nullable=False, index=True
    )
    created_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    data: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )

    customer = relationship("Customer", lazy="joined")
    technician = relationship("User", lazy="joined", foreign_keys=[technician_id])
    # The covering warranty (if any) — read for its onsite/offsite rule.
    warranty = relationship("Warranty", lazy="selectin", foreign_keys=[warranty_id])
    items: Mapped[list["ServiceRequestItem"]] = relationship(
        "ServiceRequestItem",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="ServiceRequestItem.created_at",
    )

    @property
    def warranty_coverage(self) -> str | None:
        """onsite | offsite when the request is warranty-covered, else None."""
        if self.coverage_type != "warranty" or self.warranty is None:
            return None
        return self.warranty.coverage_type


class ServiceRequestItem(UUIDPkMixin, TimestampMixin, Base):
    """A product (+ qty) a service request concerns (mirrors InstallationJobItem)."""

    __tablename__ = "service_request_items"

    service_request_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("service_requests.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
