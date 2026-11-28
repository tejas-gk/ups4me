"""Email (SMTP) connector + transactional send helper.

SMTP settings live in the ``connector_configs`` row for connector ``email``; the
password is stored Fernet-encrypted. ``send_email`` is used both by the connector
(routed notifications) and directly for transactional auth emails.
"""

from __future__ import annotations

from email.message import EmailMessage

import aiosmtplib
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.crypto import decrypt_secret
from app.core.exceptions import AppError
from app.core.logging import get_logger
from app.models.notification import ConnectorConfig
from app.services.notification.connectors.base import Connector
from app.services.notification.events import CONNECTOR_EMAIL

log = get_logger(__name__)


async def _load_smtp(db: AsyncSession) -> dict:
    row = await db.scalar(
        select(ConnectorConfig).where(ConnectorConfig.connector == CONNECTOR_EMAIL)
    )
    if not row or not row.is_active:
        raise AppError("Email connector is not configured or inactive", code="smtp_disabled")
    return row.config


async def send_email(
    db: AsyncSession,
    *,
    to: str,
    subject: str,
    html_body: str,
    config: dict | None = None,
    attachments: list[tuple[bytes, str]] | None = None,
) -> None:
    cfg = config if config is not None else await _load_smtp(db)
    host = cfg.get("host")
    port = int(cfg.get("port", 587))
    username = cfg.get("username")
    password_enc = cfg.get("password")
    password = decrypt_secret(password_enc) if password_enc else None
    use_tls = bool(cfg.get("use_tls", False))  # implicit TLS (port 465)
    start_tls = bool(cfg.get("start_tls", True))  # STARTTLS (port 587)
    from_email = cfg.get("from_email") or username
    from_name = cfg.get("from_name") or "UPS4ME"

    if not host or not from_email:
        raise AppError("SMTP host/from address not configured", code="smtp_incomplete")

    msg = EmailMessage()
    msg["From"] = f"{from_name} <{from_email}>"
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content("This message requires an HTML-capable email client.")
    msg.add_alternative(html_body, subtype="html")
    for pdf_bytes, filename in (attachments or []):
        msg.add_attachment(
            pdf_bytes, maintype="application", subtype="pdf", filename=filename
        )

    await aiosmtplib.send(
        msg,
        hostname=host,
        port=port,
        username=username or None,
        password=password,
        use_tls=use_tls,
        start_tls=start_tls if not use_tls else False,
        timeout=30,
    )
    log.info("email sent to=%s subject=%s", to, subject)


class EmailConnector(Connector):
    key = CONNECTOR_EMAIL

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
        if not email:
            log.warning("skip email for recipient=%s (no address)", user_id or name)
            return
        await send_email(db, to=email, subject=subject, html_body=body, attachments=attachments)
