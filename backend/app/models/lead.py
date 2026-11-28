from __future__ import annotations

import uuid
from datetime import date, datetime
from enum import StrEnum

from sqlalchemy import Date, DateTime, ForeignKey, Integer, String, func, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class LeadStatus(StrEnum):
    """Sales funnel (SOW §2 Leads)."""

    NEW = "new"
    CONTACTED = "contacted"
    REQUIREMENT_COLLECTED = "requirement_collected"
    QUALIFIED = "qualified"
    QUOTATION_SENT = "quotation_sent"
    NEGOTIATION = "negotiation"
    WON = "won"
    LOST = "lost"


class LeadSource(StrEnum):
    DIRECT_CALL = "direct_call"
    REFERENCE = "reference"
    DIGITAL_AD = "digital_ad"
    DEALER = "dealer"
    EXISTING_CUSTOMER = "existing_customer"
    SOCIAL_MEDIA = "social_media"
    WEBSITE_FORM = "website_form"
    WHATSAPP = "whatsapp"
    EMAIL = "email"
    SMS = "sms"
    WALK_IN = "walk_in"


class ApplicationType(StrEnum):
    HOME = "home"
    INDUSTRIAL = "industrial"
    COMMERCIAL = "commercial"
    OFFICE = "office"
    AMC = "amc"
    OTHER = "other"


class Lead(UUIDPkMixin, TimestampMixin, Base):
    """An inquiry entering the CRM funnel (SOW §2/§3)."""

    __tablename__ = "leads"

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("franchises.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    lead_number: Mapped[str] = mapped_column(String(40), nullable=False, unique=True, index=True)
    customer_name: Mapped[str] = mapped_column(String(200), nullable=False)
    phone: Mapped[str | None] = mapped_column(String(50), nullable=True)
    city: Mapped[str | None] = mapped_column(String(120), nullable=True)
    taluk: Mapped[str | None] = mapped_column(String(120), nullable=True)
    # Contact + address captured at lead time (UAT): reused as the customer's
    # site/billing address at convert so it isn't typed again.
    address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    pincode: Mapped[str | None] = mapped_column(String(10), nullable=True)
    email: Mapped[str | None] = mapped_column(String(255), nullable=True)
    # StrEnum values stored as plain strings (validated in the service layer).
    source: Mapped[str | None] = mapped_column(String(40), nullable=True)
    application_type: Mapped[str | None] = mapped_column(String(30), nullable=True)
    franchise_zone: Mapped[str | None] = mapped_column(String(120), nullable=True)
    assigned_to_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    status: Mapped[str] = mapped_column(
        String(30), default=LeadStatus.NEW.value, nullable=False, index=True
    )
    next_follow_up: Mapped[date | None] = mapped_column(Date, nullable=True)
    # Business "Inquiry Date" — defaults to creation time, but is editable
    # (distinct from the immutable created_at audit stamp).
    inquiry_date: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=True
    )
    notes: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    data: Mapped[dict] = mapped_column(
        JSONB, server_default=text("'{}'::jsonb"), nullable=False
    )
    # Set when the lead is Won and a Customer record is created from it.
    converted_customer_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="SET NULL"),
        nullable=True,
    )

    # Structured customer requirement lines: each references an admin-configured
    # product type and stores its dynamic field values. Auto-routing evaluates
    # those values against the product type's per-field routing conditions.
    requirements = relationship(
        "LeadRequirementItem",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="LeadRequirementItem.created_at",
    )
    assigned_to = relationship("User", lazy="joined", foreign_keys=[assigned_to_id])

    @property
    def assigned_to_name(self) -> str | None:
        return self.assigned_to.full_name if self.assigned_to else None


class LeadRequirementItem(UUIDPkMixin, TimestampMixin, Base):
    """One requirement line on a lead: an admin-configured product type, its
    dynamic field values (keyed by field name) and a quantity."""

    __tablename__ = "lead_requirement_items"

    lead_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("leads.id", ondelete="CASCADE"), nullable=False, index=True
    )
    # SET NULL (not RESTRICT) so an admin can retire a product type without being
    # blocked by historical leads; product_type_name keeps the label for display.
    product_type_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("product_types.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    product_type_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    # {field_name: value} captured against the product type's field definitions.
    values: Mapped[dict] = mapped_column(
        JSONB, server_default=text("'{}'::jsonb"), nullable=False
    )
