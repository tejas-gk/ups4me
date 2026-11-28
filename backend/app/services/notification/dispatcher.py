"""Resolve routing rules -> recipients (staff users + the customer) -> render ->
deliver via connectors (in-app, email, WhatsApp).

Invoked by the arq worker task ``dispatch_notification``. Idempotent per
(dispatch_id, recipient, channel) so arq retries never double-deliver.

In-app is delivered first and committed immediately, so the bell/popup shows
the notification without waiting on slow channels (SMTP / WhatsApp, 30s
timeouts each), and a later failure or job timeout can't roll it back. A
recipient/channel is only marked done *after* its delivery succeeded (and, for
in-app, after the commit), so a failed/timed-out job's retry re-delivers
whatever didn't land instead of silently skipping it.
"""
from __future__ import annotations

import uuid
from dataclasses import dataclass

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.logging import get_logger
from app.core.permissions import HO_ROLES, Role
from app.db.redis import get_redis
from app.models.franchise import Franchise
from app.models.notification import NotificationRoutingRule
from app.models.user import User
from app.services import document_service
from app.services.notification import customer_contact, templates
from app.services.notification.connectors.email import EmailConnector
from app.services.notification.connectors.inapp import InAppConnector
from app.services.notification.connectors.whatsapp import WhatsAppConnector
from app.services.notification.events import (
    CONNECTOR_EMAIL,
    CONNECTOR_IN_APP,
    DISPATCHABLE_CONNECTORS,
    EVENT_REGISTRY,
)

log = get_logger(__name__)

CONNECTORS = {c.key: c for c in (EmailConnector(), InAppConnector(), WhatsAppConnector())}


@dataclass
class Recipient:
    key: str  # idempotency identity (user id, or "cust:<phone|email>")
    user_id: str | None = None
    email: str | None = None
    phone: str | None = None
    name: str | None = None


async def _resolve_recipients(
    db: AsyncSession, rule: NotificationRoutingRule, audience: dict
) -> list[User]:
    stmt = select(User).where(User.is_active.is_(True))
    franchise_id = audience.get("franchise_id")

    if rule.target_type == "user" and rule.target_user_id:
        stmt = stmt.where(User.id == rule.target_user_id)
    elif rule.target_type == "role" and rule.target_role:
        is_ho = Role(rule.target_role) in HO_ROLES if rule.target_role else False
        if not is_ho and not franchise_id:
            return []
        stmt = stmt.where(User.role == rule.target_role)
        if franchise_id and not is_ho:
            stmt = stmt.where(User.franchise_id == uuid.UUID(franchise_id))
    elif rule.target_type == "all":
        if franchise_id:
            stmt = stmt.where(User.franchise_id == uuid.UUID(franchise_id))
    else:
        return []

    return list(await db.scalars(stmt))


async def _direct_recipients(db: AsyncSession, audience: dict) -> list[User]:
    ids = audience.get("user_ids") or []
    if not ids:
        return []
    return list(
        await db.scalars(
            select(User).where(
                User.is_active.is_(True),
                User.id.in_([uuid.UUID(u) for u in ids]),
            )
        )
    )


_DONE_TTL = 86_400


def _done_key(dispatch_id: str, recipient_key: str, channel: str) -> str:
    return f"dispatched:{dispatch_id}:{recipient_key}:{channel}"


async def _already_done(dispatch_id: str, recipient_key: str, channel: str) -> bool:
    return bool(await get_redis().exists(_done_key(dispatch_id, recipient_key, channel)))


async def _mark_done(dispatch_id: str, channel: str, recipient_keys: list[str]) -> None:
    """Record successful deliveries. Called only after delivery (and commit) succeeded."""
    if not recipient_keys:
        return
    try:
        pipe = get_redis().pipeline(transaction=False)
        for key in recipient_keys:
            pipe.set(_done_key(dispatch_id, key, channel), "1", ex=_DONE_TTL)
        await pipe.execute()
    except Exception as exc:  # noqa: BLE001
        log.warning("mark dispatched failed dispatch=%s channel=%s: %s", dispatch_id, channel, exc)


async def _document_attachment(db: AsyncSession, doc_type: str, data: dict):
    """Render the event's document to (pdf_bytes, filename) for an email attachment."""
    try:
        tok = await document_service.mint(db, doc_type, uuid.UUID(str(data["ref_id"])))
        pdf, filename = await document_service.render(db, tok.token)
        return [(pdf, filename)]
    except Exception as exc:  # noqa: BLE001
        log.warning("document attach failed type=%s ref=%s: %s", doc_type, data.get("ref_id"), exc)
        return None


async def dispatch(
    db: AsyncSession,
    *,
    dispatch_id: str,
    event_key: str,
    context: dict,
    audience: dict,
) -> None:
    spec = EVENT_REGISTRY.get(event_key)
    if not spec:
        log.warning("dispatch unknown event %s", event_key)
        return

    rules = list(
        await db.scalars(
            select(NotificationRoutingRule).where(
                NotificationRoutingRule.event_key == event_key,
                NotificationRoutingRule.is_enabled.is_(True),
            )
        )
    )

    data = dict(context.get("data", {}))

    # Resolve the customer once (for customer-targeted rules) + compute params.
    customer = None
    if any(r.target_type == "customer" for r in rules):
        customer = await customer_contact.resolve(db, data)
        if customer and customer.name and not data.get("customer_name"):
            data["customer_name"] = customer.name
    fid = audience.get("franchise_id")
    if fid and not data.get("franchise_name"):
        fr = await db.get(Franchise, uuid.UUID(fid))
        if fr:
            data["franchise_name"] = fr.name
    # Document link (shared to customers + used in templates as {{link}}).
    if spec.document and data.get("ref_id") and not data.get("link"):
        try:
            tok = await document_service.mint(db, spec.document, uuid.UUID(str(data["ref_id"])))
            data["link"] = document_service.public_url(tok.token)
        except Exception as exc:  # noqa: BLE001
            log.warning("doc link mint failed event=%s: %s", event_key, exc)
    context = {**context, "data": data}

    # Build per-channel target sets of Recipients.
    targets: dict[str, dict[str, Recipient]] = {c: {} for c in DISPATCHABLE_CONNECTORS}
    for rule in rules:
        channels = rule.channels or []
        if rule.target_type == "customer":
            if not customer:
                continue
            rcpt = Recipient(
                key=f"cust:{customer.phone or customer.email}",
                email=customer.email, phone=customer.phone, name=customer.name,
            )
            for ch in channels:
                targets.setdefault(ch, {})[rcpt.key] = rcpt
        else:
            for u in await _resolve_recipients(db, rule, audience):
                rcpt = Recipient(key=str(u.id), user_id=str(u.id), email=u.email, name=u.full_name)
                for ch in channels:
                    targets.setdefault(ch, {})[rcpt.key] = rcpt

    # Direct recipients (event subject: assignee/requester) — always in-app.
    for u in await _direct_recipients(db, audience):
        targets[CONNECTOR_IN_APP][str(u.id)] = Recipient(
            key=str(u.id), user_id=str(u.id), email=u.email, name=u.full_name
        )

    category = context.get("category", spec.source_module)
    delivered = 0

    # 1) In-app first: write rows, commit, *then* mark done. A failure raises so
    #    arq retries; nothing was marked, so the retry re-delivers (no loss), and
    #    already-committed recipients are skipped (no duplicates).
    inapp_rcpts = targets.get(CONNECTOR_IN_APP) or {}
    if inapp_rcpts:
        impl = CONNECTORS[CONNECTOR_IN_APP]
        tmpl = await templates.get_template(db, event_key, CONNECTOR_IN_APP)
        subject, body = await templates.render(
            db, event_key=event_key, connector=CONNECTOR_IN_APP, context=context
        )
        template_meta = tmpl.meta if tmpl else None
        written: list[str] = []
        for key, rcpt in inapp_rcpts.items():
            if await _already_done(dispatch_id, key, CONNECTOR_IN_APP):
                continue
            try:
                await impl.deliver(
                    db,
                    event_key=event_key, category=category, subject=subject, body=body, data=data,
                    user_id=rcpt.user_id, email=rcpt.email, phone=rcpt.phone, name=rcpt.name,
                    template_meta=template_meta, attachments=None,
                )
                written.append(key)
            except Exception as exc:  # noqa: BLE001
                log.error("deliver failed connector=%s recipient=%s: %s", CONNECTOR_IN_APP, key, exc)
                raise
    # Commit unconditionally: also persists any document token minted above.
    await db.commit()
    if inapp_rcpts:
        await _mark_done(dispatch_id, CONNECTOR_IN_APP, written)
        delivered += len(written)

    # 2) External channels (email / WhatsApp): slow, best-effort. Each recipient
    #    is marked done right after its own successful send, so a job timeout
    #    mid-way neither loses nor duplicates messages on retry.
    for connector, rcpts in targets.items():
        if connector == CONNECTOR_IN_APP:
            continue
        impl = CONNECTORS.get(connector)
        if not impl or not rcpts:
            continue
        pending = [
            (key, rcpt) for key, rcpt in rcpts.items()
            if not await _already_done(dispatch_id, key, connector)
        ]
        if not pending:
            continue
        tmpl = await templates.get_template(db, event_key, connector)
        subject, body = await templates.render(db, event_key=event_key, connector=connector, context=context)
        template_meta = tmpl.meta if tmpl else None
        atts = None
        if connector == CONNECTOR_EMAIL and spec.document and data.get("ref_id"):
            atts = await _document_attachment(db, spec.document, data)
        for key, rcpt in pending:
            try:
                await impl.deliver(
                    db,
                    event_key=event_key, category=category, subject=subject, body=body, data=data,
                    user_id=rcpt.user_id, email=rcpt.email, phone=rcpt.phone, name=rcpt.name,
                    template_meta=template_meta, attachments=atts,
                )
            except Exception as exc:  # noqa: BLE001
                log.error("deliver failed connector=%s recipient=%s: %s", connector, key, exc)
                continue
            await _mark_done(dispatch_id, connector, [key])
            delivered += 1
        await db.commit()
    log.info("dispatch %s event=%s delivered=%d", dispatch_id, event_key, delivered)
