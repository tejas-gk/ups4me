from __future__ import annotations

from sqlalchemy import String, text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class AppSetting(UUIDPkMixin, TimestampMixin, Base):
    """Generic key/value config store for admin-tunable global settings
    (e.g. the company GST rate). One row per key; value is JSONB."""

    __tablename__ = "app_settings"

    key: Mapped[str] = mapped_column(String(80), nullable=False, unique=True, index=True)
    value: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )
