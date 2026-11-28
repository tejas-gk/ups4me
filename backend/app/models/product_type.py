from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import Boolean, ForeignKey, Integer, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class FieldDataType(StrEnum):
    TEXT = "text"
    NUMBER = "number"
    DROPDOWN = "dropdown"


class FieldGroup(StrEnum):
    """Which part of the flow a product-type field belongs to.

    - requirement: captured on a lead requirement; may carry condition→role routing.
    - reading:     captured in the installation commissioning report (no routing).
    """

    REQUIREMENT = "requirement"
    READING = "reading"


class ProductType(UUIDPkMixin, TimestampMixin, Base):
    """An admin-configurable end-user product type captured on a lead requirement
    (e.g. UPS, Battery). Replaces the old hardcoded UPS/Battery enum (SOW §1)."""

    __tablename__ = "product_types"

    name: Mapped[str] = mapped_column(String(120), nullable=False)
    # Alphanumeric code prefix for products of this type: every product is coded
    # <PREFIX>-00001 (auto-incremented). NULL → products fall back to "PRD".
    prefix: Mapped[str | None] = mapped_column(String(8), nullable=True)
    qty_enabled: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default=text("true"), nullable=False
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default=text("true"), nullable=False
    )
    sort: Mapped[int] = mapped_column(Integer, default=0, server_default=text("0"), nullable=False)

    fields = relationship(
        "ProductTypeField",
        lazy="selectin",
        cascade="all, delete-orphan",
        order_by="ProductTypeField.sort",
    )


class ProductTypeField(UUIDPkMixin, TimestampMixin, Base):
    """A dynamic field on a product type (text / number / dropdown), with optional
    condition→role routing used to auto-assign the lead.

    routing JSONB:
      - number:   {"threshold": 10, "role_below": "sales_executive", "role_at_or_above": "ho_executive"}
      - dropdown: {"options": {"<option value>": "<role>"}}
    """

    __tablename__ = "product_type_fields"

    product_type_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("product_types.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    # 'requirement' (lead requirement + routing) or 'reading' (commissioning report).
    group: Mapped[str] = mapped_column(
        String(20), default=FieldGroup.REQUIREMENT.value,
        server_default=text("'requirement'"), nullable=False,
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    datatype: Mapped[str] = mapped_column(String(20), nullable=False)  # text | number | dropdown
    options: Mapped[list] = mapped_column(
        JSONB, default=list, server_default=text("'[]'::jsonb"), nullable=False
    )
    routing: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )
    required: Mapped[bool] = mapped_column(
        Boolean, default=False, server_default=text("false"), nullable=False
    )
    sort: Mapped[int] = mapped_column(Integer, default=0, server_default=text("0"), nullable=False)
