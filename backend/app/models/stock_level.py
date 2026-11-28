from __future__ import annotations

import uuid

from sqlalchemy import ForeignKey, Integer, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class StockLevel(UUIDPkMixin, TimestampMixin, Base):
    """Per-franchise inventory (SOW §13): quantity of a product held at a
    franchise. Incremented on purchase-order inward."""

    __tablename__ = "stock_levels"
    __table_args__ = (
        UniqueConstraint("franchise_id", "product_id", name="uq_stock_levels_franchise_id_product_id"),
    )

    franchise_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="CASCADE"), nullable=False, index=True
    )
    quantity: Mapped[int] = mapped_column(Integer, default=0, nullable=False)

    product = relationship("Product", lazy="joined")
