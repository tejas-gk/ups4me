"""In-app connector — writes a notification row read by the notification pane."""

from __future__ import annotations

import uuid

from sqlalchemy.ext.asyncio import AsyncSession

from app.models.notification import InAppNotification
from app.services.notification.connectors.base import Connector
from app.services.notification.events import CONNECTOR_IN_APP


class InAppConnector(Connector):
    key = CONNECTOR_IN_APP

    async def deliver(
        self,
        db: AsyncSession,
        *,
        event_key: str,
        category: str,
        subject: str,
        body: str,
        data: dict,
        user_id: str | None = None,
        email: str | None = None,
        phone: str | None = None,
        name: str | None = None,
        template_meta: dict | None = None,
        attachments: list[tuple[bytes, str]] | None = None,
    ) -> None:
        if not user_id:
            return  # in-app is staff-only (customers have no account)
        db.add(
            InAppNotification(
                user_id=uuid.UUID(user_id),
                event_key=event_key,
                category=category,
                title=subject,
                body=body,
                data=data or {},
            )
        )
        await db.flush()
