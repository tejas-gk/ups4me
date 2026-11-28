from __future__ import annotations

import uuid
from datetime import date
from decimal import Decimal
from enum import StrEnum

from sqlalchemy import Boolean, Date, DateTime, ForeignKey, Numeric, String, Text, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin

# Note 13: damage/shortage claims require an unboxing video. The upload channel is
# deferred (needs media storage); the policy text is shown at dispatch + delivery so
# staff can relay it to the customer.
UNBOXING_CLAIM_POLICY = (
    "Damage or shortage claims are accepted only with a complete, unedited unboxing "
    "video recorded while opening the sealed package. Please advise the customer to "
    "record the full unboxing before installation."
)


class OrderType(StrEnum):
    CASH = "cash"
    CREDIT = "credit"


class PaymentStatus(StrEnum):
    # Unpaid: nothing (or only a partial) recorded, not on credit terms.
    # Credit: a deliberate deferred-payment choice (order proceeds unpaid).
    # Paid: auto-set once cumulative payments settle the full balance (never manual).
    UNPAID = "unpaid"
    CREDIT = "credit"
    PAID = "paid"


class DispatchStatus(StrEnum):
    PENDING = "pending"
    DISPATCHED = "dispatched"
    IN_TRANSIT = "in_transit"
    DELIVERED = "delivered"


class DeliveryType(StrEnum):
    """How the goods reach the customer (SOW §6)."""

    SELF = "self"  # customer picks up
    THIRD_PARTY = "third_party"  # external courier
    COMPANY_DISPATCHED = "company_dispatched"  # own/hired transport


class PackingStatus(StrEnum):
    NOT_STARTED = "not_started"
    PACKED = "packed"


class InstallStatus(StrEnum):
    NOT_REQUIRED = "not_required"
    PENDING = "pending"
    SCHEDULED = "scheduled"
    COMPLETED = "completed"


class Order(UUIDPkMixin, TimestampMixin, Base):
    """The central post-sale record (SOW §8/§9). Each stage is a status field;
    the installation stage links to the technician's `InstallationJob`."""

    __tablename__ = "orders"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    order_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)
    quotation_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("quotations.id", ondelete="SET NULL"), nullable=True
    )
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("customers.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    customer_name: Mapped[str] = mapped_column(String(200), nullable=False)
    # The handler who created/converted the order (sales/finance/HO/franchisee). They
    # own it until it is explicitly transferred to a service manager, after which they
    # keep read-only visibility but can no longer influence it (SOW hand-off).
    owner_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    # Set only by an explicit "Transfer to service manager" action (no auto-assign).
    # Its presence means the order has been handed to the service side.
    assigned_service_manager_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    # The logistics executive assigned to run this order's delivery (set-delivery →
    # dispatch → delivered). Assigned by the order handler; the handler tracks only.
    assigned_logistics_executive_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    order_type: Mapped[str] = mapped_column(String(10), default=OrderType.CASH.value, nullable=False)
    total_amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"), nullable=False)
    # Cumulative recorded payments (denormalised from the order_payments ledger).
    amount_paid: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), default=Decimal("0"), server_default=text("0"), nullable=False
    )
    payment_status: Mapped[str] = mapped_column(
        String(20), default=PaymentStatus.UNPAID.value, nullable=False, index=True
    )
    dispatch_status: Mapped[str] = mapped_column(
        String(20), default=DispatchStatus.PENDING.value, nullable=False
    )
    installation_status: Mapped[str] = mapped_column(
        String(20), default=InstallStatus.PENDING.value, nullable=False
    )
    installation_job_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("installation_jobs.id", ondelete="SET NULL"), nullable=True
    )
    # --- Packing & dispatch coordination (SOW §6.1) ---
    packing_status: Mapped[str] = mapped_column(
        String(20), default=PackingStatus.NOT_STARTED.value,
        server_default=text("'not_started'"), nullable=False,
    )
    # --- Delivery configuration (SOW §6): self pickup / third-party / company ---
    delivery_type: Mapped[str | None] = mapped_column(String(30), nullable=True)
    courier_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    transporter_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    transport_number: Mapped[str | None] = mapped_column(String(120), nullable=True)
    shipping_address: Mapped[str | None] = mapped_column(Text, nullable=True)
    transport_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    tracking_no: Mapped[str | None] = mapped_column(String(120), nullable=True)
    dispatched_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    expected_delivery_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    # Delivery commitment tracking (SOW §2.3 → §6): promised (from quote) vs actual.
    delivery_committed_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    delivered_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    # --- Delivery confirmation (SOW §6.2). Proof-of-delivery / unboxing-video
    # uploads are deferred (need media storage); see UNBOXING_CLAIM_POLICY. ---
    received_by: Mapped[str | None] = mapped_column(String(200), nullable=True)
    damage_shortage_report: Mapped[str | None] = mapped_column(Text, nullable=True)
    customer_remarks: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    notes: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    # --- Escalation (customer support flags an in-process order for attention) ---
    escalated: Mapped[bool] = mapped_column(
        Boolean, default=False, server_default=text("false"), nullable=False
    )
    escalated_at: Mapped["date | None"] = mapped_column(DateTime(timezone=True), nullable=True)
    escalation_note: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    escalated_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    data: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"), nullable=False)

    assigned_service_manager = relationship(
        "User", lazy="joined", foreign_keys=[assigned_service_manager_id]
    )
    assigned_logistics_executive = relationship(
        "User", lazy="joined", foreign_keys=[assigned_logistics_executive_id]
    )
    owner = relationship("User", lazy="joined", foreign_keys=[owner_id])

    @property
    def assigned_service_manager_name(self) -> str | None:
        return (
            self.assigned_service_manager.full_name
            if self.assigned_service_manager
            else None
        )

    @property
    def assigned_logistics_executive_name(self) -> str | None:
        return (
            self.assigned_logistics_executive.full_name
            if self.assigned_logistics_executive
            else None
        )

    @property
    def owner_name(self) -> str | None:
        return self.owner.full_name if self.owner else None

    @property
    def transferred(self) -> bool:
        """The order has been handed to the service side."""
        return self.assigned_service_manager_id is not None

    @property
    def handled_by(self) -> str | None:
        """Who currently controls the order."""
        return self.assigned_service_manager_name if self.transferred else self.owner_name
