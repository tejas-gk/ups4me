from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum

from sqlalchemy import DateTime, ForeignKey, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class JobStatus(StrEnum):
    """Installation job lifecycle — mirrors the SOW on-site flow order.

    assigned -> site_verified (checklist) -> in_progress (install) ->
    report_submitted (commissioning report) -> completed (warranty registers).
    """

    ASSIGNED = "assigned"
    SITE_VERIFIED = "site_verified"
    IN_PROGRESS = "in_progress"
    REPORT_SUBMITTED = "report_submitted"
    COMPLETED = "completed"
    ON_HOLD = "on_hold"
    CANCELLED = "cancelled"


class InstallationJob(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "installation_jobs"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("franchises.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    technician_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    status: Mapped[str] = mapped_column(
        String(30), default=JobStatus.ASSIGNED.value, nullable=False, index=True
    )

    # Links back to the sale — products come from the order's invoice (source of truth).
    order_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("orders.id", ondelete="SET NULL"), nullable=True
    )
    invoice_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("invoices.id", ondelete="SET NULL"), nullable=True
    )
    # Handover details the technician needs on-site. product_name is a human summary
    # derived from the job items (kept for warranty registration + notifications).
    invoice_number: Mapped[str | None] = mapped_column(String(100), nullable=True)
    product_name: Mapped[str | None] = mapped_column(String(200), nullable=True)
    site_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    slot_start: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    slot_end: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    assigned_by_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    assigned_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    data: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )

    customer = relationship("Customer", lazy="joined")
    technician = relationship("User", lazy="joined", foreign_keys=[technician_id])
    order = relationship("Order", lazy="joined", foreign_keys=[order_id])
    checklist_items = relationship(
        "JobChecklistItem",
        lazy="selectin",
        order_by="JobChecklistItem.order",
        cascade="all, delete-orphan",
    )
    items = relationship(
        "InstallationJobItem",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="InstallationJobItem.created_at",
    )
    report = relationship(
        "InstallationReport", lazy="selectin", uselist=False, cascade="all, delete-orphan"
    )
    warranties = relationship(
        "Warranty", lazy="selectin", cascade="all, delete-orphan"
    )

    # --- progress helpers surfaced in the detail response ---
    @property
    def checklist_total(self) -> int:
        return len(self.checklist_items)

    @property
    def checklist_done(self) -> int:
        return sum(1 for i in self.checklist_items if i.checked)

    @property
    def has_report(self) -> bool:
        return self.report is not None

    @property
    def technician_name(self) -> str | None:
        return self.technician.full_name if self.technician else None

    @property
    def order_number(self) -> str | None:
        return self.order.order_number if self.order else None


class InstallationJobItem(UUIDPkMixin, TimestampMixin, Base):
    """A product to install on a job — selected from the order's invoice lines
    (the product source of truth), never entered by hand."""

    __tablename__ = "installation_job_items"

    installation_job_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("installation_jobs.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str | None] = mapped_column(String(300), nullable=True)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)


class InstallationReportItem(UUIDPkMixin, TimestampMixin, Base):
    """One installed (or not-installed) product on a commissioning report, plus the
    dynamic readings captured for it (keyed by the product type's reading fields).
    Serials are NOT stored here — they are auto-assumed from the order."""

    __tablename__ = "installation_report_items"

    installation_report_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("installation_reports.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    description: Mapped[str | None] = mapped_column(String(300), nullable=True)
    installed: Mapped[bool] = mapped_column(default=True, nullable=False)
    installed_qty: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    not_installed_reason: Mapped[str | None] = mapped_column(String(500), nullable=True)
    readings: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )


class InstallationReport(UUIDPkMixin, TimestampMixin, Base):
    """The UPS installation & commissioning report (1:1 with a job)."""

    __tablename__ = "installation_reports"

    installation_job_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("installation_jobs.id", ondelete="CASCADE"),
        nullable=False,
        unique=True,
        index=True,
    )
    # The installed product — drives the serial-mandatory rule (own-brand vs 3rd-party).
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    input_voltage: Mapped[float | None] = mapped_column(Numeric(6, 1), nullable=True)
    output_voltage: Mapped[float | None] = mapped_column(Numeric(6, 1), nullable=True)
    load_percent: Mapped[float | None] = mapped_column(Numeric(5, 1), nullable=True)
    battery_backup_min: Mapped[int | None] = mapped_column(nullable=True)
    ups4me_serial: Mapped[str | None] = mapped_column(String(100), nullable=True)
    vendor_serial: Mapped[str | None] = mapped_column(String(100), nullable=True)
    warranty_months: Mapped[int] = mapped_column(default=24, nullable=False)
    remarks: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    commissioned_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    data: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )

    items = relationship(
        "InstallationReportItem",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="InstallationReportItem.created_at",
    )
