from __future__ import annotations

import uuid
from datetime import datetime

from sqlalchemy import (
    Boolean,
    DateTime,
    ForeignKey,
    Index,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY, JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class NotificationEvent(UUIDPkMixin, TimestampMixin, Base):
    """Catalog of emittable events, synced from the code registry for the admin UI."""

    __tablename__ = "notification_events"

    key: Mapped[str] = mapped_column(String(120), unique=True, nullable=False, index=True)
    source_module: Mapped[str] = mapped_column(String(80), nullable=False)
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str | None] = mapped_column(String(500), nullable=True)
    default_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    # 'internal' (staff) or 'consumer' (customer-facing) — drives the admin tabs.
    scope: Mapped[str] = mapped_column(String(20), default="internal", server_default="internal", nullable=False)


class NotificationTemplate(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "notification_templates"
    __table_args__ = (
        UniqueConstraint("event_key", "connector", "locale", name="template_key"),
    )

    event_key: Mapped[str] = mapped_column(String(120), nullable=False, index=True)
    connector: Mapped[str] = mapped_column(String(30), nullable=False)
    locale: Mapped[str] = mapped_column(String(10), default="en", nullable=False)
    # Email carries a subject; in-app/whatsapp do not (nullable).
    subject: Mapped[str | None] = mapped_column(String(300), nullable=True)
    body_template: Mapped[str] = mapped_column(Text, nullable=False)
    # WhatsApp template config lives here: {template_name, language, param_order[], doc_link}.
    # NULL for in_app/email (which use subject + body_template directly).
    meta: Mapped[dict | None] = mapped_column(JSONB, nullable=True)
    # True while the row still matches the seeded default (drives the "modified" badge);
    # set False on any admin edit, reset True on restore-to-default.
    is_default: Mapped[bool] = mapped_column(
        Boolean, default=True, server_default=text("true"), nullable=False
    )
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)


class ConnectorConfig(UUIDPkMixin, TimestampMixin, Base):
    """Per-connector configuration; secrets in ``config`` are encrypted at rest."""

    __tablename__ = "connector_configs"

    connector: Mapped[str] = mapped_column(
        String(30), unique=True, nullable=False, index=True
    )
    config: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )
    is_active: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)


class NotificationRoutingRule(UUIDPkMixin, TimestampMixin, Base):
    __tablename__ = "notification_routing_rules"

    event_key: Mapped[str] = mapped_column(String(120), nullable=False, index=True)
    # One rule fans out to MULTIPLE channels (email | in_app | whatsapp).
    channels: Mapped[list[str]] = mapped_column(
        ARRAY(String(30)), server_default=text("'{}'"), nullable=False
    )
    # target_type: 'all' | 'role' | 'user' | 'customer'
    target_type: Mapped[str] = mapped_column(String(10), nullable=False)
    target_role: Mapped[str | None] = mapped_column(String(50), nullable=True)
    target_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=True
    )
    is_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)


class InAppNotification(UUIDPkMixin, Base):
    __tablename__ = "in_app_notifications"
    __table_args__ = (
        Index("ix_inapp_user_read", "user_id", "is_read", "created_at"),
    )

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    event_key: Mapped[str] = mapped_column(String(120), nullable=False)
    category: Mapped[str] = mapped_column(String(50), default="system", nullable=False)
    title: Mapped[str] = mapped_column(String(300), nullable=False)
    body: Mapped[str | None] = mapped_column(Text, nullable=True)
    data: Mapped[dict] = mapped_column(
        JSONB, default=dict, server_default=text("'{}'::jsonb"), nullable=False
    )
    is_read: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False, index=True)
    read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=text("now()"), nullable=False
    )
