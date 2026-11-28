from __future__ import annotations

from sqlalchemy import Boolean, String
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class Warehouse(UUIDPkMixin, TimestampMixin, Base):
    """Warehouse master — a plain reference list of physical warehouse sites.

    This is bookkeeping only: the system still models **one** logical warehouse and
    a single central stock pool. A warehouse row is used solely to stamp an address
    onto a purchase order (delivery) or a dispatch (source); nothing scopes
    inventory, permissions or users to it.
    """

    __tablename__ = "warehouses"

    code: Mapped[str] = mapped_column(String(60), nullable=False, unique=True, index=True)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    contact_person: Mapped[str | None] = mapped_column(String(200), nullable=True)
    phone: Mapped[str | None] = mapped_column(String(50), nullable=True)
    email: Mapped[str | None] = mapped_column(String(255), nullable=True)
    gstin: Mapped[str | None] = mapped_column(String(20), nullable=True)
    pan: Mapped[str | None] = mapped_column(String(15), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
