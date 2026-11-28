from __future__ import annotations

from decimal import Decimal

from sqlalchemy import Boolean, Integer, Numeric, String, text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class AMCPlan(UUIDPkMixin, TimestampMixin, Base):
    """An admin-configured AMC plan (SOW §9). AMC is not a product — plans define
    the coverage months, included visits, and price a technician sells to a customer."""

    __tablename__ = "amc_plans"

    name: Mapped[str] = mapped_column(String(120), nullable=False)
    months: Mapped[int] = mapped_column(Integer, default=12, nullable=False)
    visits_included: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    cost: Mapped[Decimal] = mapped_column(
        Numeric(12, 2), default=Decimal("0"), server_default=text("0"), nullable=False
    )
    # Free-form parameters (e.g. what's covered) — reserved for future use.
    params: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default=text("true"), nullable=False
    )
    sort: Mapped[int] = mapped_column(Integer, default=0, server_default=text("0"), nullable=False)
