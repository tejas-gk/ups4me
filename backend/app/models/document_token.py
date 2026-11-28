from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum

from sqlalchemy import Boolean, DateTime, String, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class DocumentType(StrEnum):
    QUOTATION = "quotation"
    INVOICE = "invoice"
    DELIVERY_RECEIPT = "delivery_receipt"
    PURCHASE_ORDER = "purchase_order"
    DISPATCH_NOTE = "dispatch_note"
    WARRANTY_CERTIFICATE = "warranty_certificate"
    SERVICE_SUMMARY = "service_summary"


class DocumentToken(UUIDPkMixin, TimestampMixin, Base):
    """An unguessable, revocable token that lets a customer fetch a rendered PDF
    (quotation / invoice / delivery receipt) over the public GET /d/{token} route
    with no login. PDFs are re-rendered on demand — the token stores only a pointer."""

    __tablename__ = "document_tokens"

    token: Mapped[str] = mapped_column(String(64), nullable=False, unique=True, index=True)
    doc_type: Mapped[str] = mapped_column(String(30), nullable=False)
    ref_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False, index=True)
    expires_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now() + interval '7 days'"),
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, server_default=text("true"), nullable=False
    )
