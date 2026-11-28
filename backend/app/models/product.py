from __future__ import annotations

import uuid
from decimal import Decimal

from sqlalchemy import Boolean, ForeignKey, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import ArchivableMixin, TimestampMixin, UUIDPkMixin


class Product(UUIDPkMixin, TimestampMixin, ArchivableMixin, Base):
    """Global product catalog (SOW §14) — master data shared across franchises."""

    __tablename__ = "products"

    code: Mapped[str] = mapped_column(String(60), nullable=False, unique=True, index=True)
    # Links a catalog SKU to an admin-configured product type, which supplies the
    # commissioning "readings" fields captured for this product at installation.
    product_type_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("product_types.id", ondelete="SET NULL"), nullable=True
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    model: Mapped[str | None] = mapped_column(String(120), nullable=True)
    description: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    mrp: Mapped[Decimal] = mapped_column(Numeric(12, 2), nullable=False)
    hsn_code: Mapped[str | None] = mapped_column(String(20), nullable=True)
    # UPS4ME's own product (serial mandatory) vs a third-party brand (serial optional).
    is_own_brand: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    brand: Mapped[str | None] = mapped_column(String(120), nullable=True)
    # NULL → use the company-wide GST rate at pricing time (settings_service).
    gst_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 2), nullable=True)
    franchise_price: Mapped[Decimal | None] = mapped_column(Numeric(12, 2), nullable=True)
    current_stock: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    # UPS4ME warranty for the customer (default cover registered per installed unit).
    warranty_months: Mapped[int] = mapped_column(Integer, default=24, nullable=False)
    # Optional back-to-back warranty from the vendor (stored + carried to the
    # customer record; never shortens the UPS4ME cover).
    vendor_warranty_months: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # Warranty rule (spec: product master): onsite = technician visits the site,
    # offsite = unit is brought in. Copied onto each warranty at registration.
    warranty_coverage: Mapped[str] = mapped_column(
        String(10), default="onsite", server_default="onsite", nullable=False
    )
    # Spare-part billing discounts (0–100%): the % of this part's cost waived when
    # the service it's used on is warranty- / AMC-covered. Spare-part type only.
    warranty_discount_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 2), nullable=True)
    amc_discount_percent: Mapped[Decimal | None] = mapped_column(Numeric(5, 2), nullable=True)
    # Dynamic product-definition values keyed by the product type's REQUIREMENT
    # fields (same field defs used for lead capture, stored separately here).
    values: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
