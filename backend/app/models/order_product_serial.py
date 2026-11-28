from __future__ import annotations

import uuid

from sqlalchemy import ForeignKey, Integer, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class OrderProductSerial(UUIDPkMixin, TimestampMixin, Base):
    """One physical unit's serials, captured on the order before the invoice is
    generated. UPS4ME serial goes on the invoice; the vendor serial is kept only
    for our records (surfaced in the customer database)."""

    __tablename__ = "order_product_serials"

    order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("orders.id", ondelete="CASCADE"), nullable=False, index=True
    )
    customer_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("customers.id", ondelete="SET NULL"), nullable=True, index=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    product_name: Mapped[str | None] = mapped_column(String(300), nullable=True)
    unit_index: Mapped[int] = mapped_column(Integer, default=0, nullable=False)  # 0-based within a line
    ups4me_serial: Mapped[str | None] = mapped_column(String(100), nullable=True, index=True)
    vendor_serial: Mapped[str | None] = mapped_column(String(100), nullable=True)
