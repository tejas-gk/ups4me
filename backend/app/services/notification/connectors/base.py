from __future__ import annotations

from abc import ABC, abstractmethod

from sqlalchemy.ext.asyncio import AsyncSession


class Connector(ABC):
    """Delivery-channel interface. Add a channel = subclass + register in CONNECTORS."""

    key: str

    @abstractmethod
    async def deliver(
        self,
        db: AsyncSession,
        *,
        event_key: str,
        category: str,
        subject: str,
        body: str,
        data: dict,
        # Recipient — a staff User (user_id + email) OR a customer (phone/email/name).
        user_id: str | None = None,
        email: str | None = None,
        phone: str | None = None,
        name: str | None = None,
        # WhatsApp approved-template config for this (event, channel), if any.
        template_meta: dict | None = None,
        # (bytes, filename) files to attach (email), e.g. a rendered document PDF.
        attachments: list[tuple[bytes, str]] | None = None,
    ) -> None:  # pragma: no cover - interface
        ...
