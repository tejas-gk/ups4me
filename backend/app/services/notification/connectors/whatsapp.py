"""WhatsApp Business Cloud API connector.

Sends Meta pre-approved TEMPLATE messages (business-initiated messaging requires
templates). The literal wording is approved in Meta; we reference the template by
name and fill its body variables ({{1}},{{2}}…) in the order given by the event's
``NotificationTemplate.meta.param_order`` (see docs/WHATSAPP_SETUP.md). Any document
link is passed as a body variable (URLs render clickable in WhatsApp), not media.
Credentials live Fernet-encrypted in the ``connector_configs`` row for ``whatsapp``.
"""
from __future__ import annotations

import httpx
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.crypto import decrypt_secret
from app.core.exceptions import AppError
from app.core.logging import get_logger
from app.models.notification import ConnectorConfig
from app.services.notification.connectors.base import Connector
from app.services.notification.events import CONNECTOR_WHATSAPP
from app.services.notification.templates import render_whatsapp

log = get_logger(__name__)

GRAPH_VERSION = "v21.0"
DEFAULT_COUNTRY_CODE = "91"  # India (₹/GST platform)


def normalize_phone(phone: str) -> str:
    """Best-effort E.164 (digits only). Bare 10-digit locals get the default CC."""
    digits = "".join(ch for ch in (phone or "") if ch.isdigit()).lstrip("0")
    if len(digits) == 10:
        digits = DEFAULT_COUNTRY_CODE + digits
    return digits


async def _load_config(db: AsyncSession) -> dict:
    row = await db.scalar(
        select(ConnectorConfig).where(ConnectorConfig.connector == CONNECTOR_WHATSAPP)
    )
    if not row or not row.is_active:
        raise AppError("WhatsApp connector is not configured or inactive", code="whatsapp_disabled")
    return row.config


async def send_template(
    db: AsyncSession, *, to: str, template_meta: dict | None, params: dict, config: dict | None = None
) -> None:
    cfg = config if config is not None else await _load_config(db)
    phone_number_id = cfg.get("phone_number_id")
    token_enc = cfg.get("access_token")
    token = decrypt_secret(token_enc) if token_enc else None
    if not phone_number_id or not token:
        raise AppError("WhatsApp phone_number_id/access_token not configured", code="whatsapp_incomplete")

    to_e164 = normalize_phone(to)
    if not to_e164:
        raise AppError("No valid WhatsApp phone number for the recipient", code="whatsapp_no_phone")

    meta = template_meta or {}
    name = meta.get("template_name")
    if not name:
        raise AppError("No WhatsApp template configured for this event", code="whatsapp_no_template")
    language = meta.get("language", "en")

    body_vars = render_whatsapp(meta, params)
    components = []
    if body_vars:
        components.append(
            {"type": "body", "parameters": [{"type": "text", "text": v} for v in body_vars]}
        )
    payload = {
        "messaging_product": "whatsapp",
        "to": to_e164,
        "type": "template",
        "template": {"name": name, "language": {"code": language}, "components": components},
    }
    url = f"https://graph.facebook.com/{GRAPH_VERSION}/{phone_number_id}/messages"
    async with httpx.AsyncClient(timeout=30) as client:
        resp = await client.post(url, json=payload, headers={"Authorization": f"Bearer {token}"})
    if resp.status_code >= 300:
        raise AppError(
            f"WhatsApp send failed ({resp.status_code}): {resp.text[:300]}",
            code="whatsapp_send_failed",
        )
    log.info("whatsapp template=%s sent to=%s", name, to_e164)


class WhatsAppConnector(Connector):
    key = CONNECTOR_WHATSAPP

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
        if not phone:
            log.warning("skip whatsapp (no phone) event=%s", event_key)
            return
        await send_template(db, to=phone, template_meta=template_meta, params=data or {})
