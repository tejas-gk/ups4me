"""Admin config for the notification service: SMTP, routing rules, templates,
event catalog — plus self-service in-app notification reads."""

from __future__ import annotations

import uuid
from datetime import UTC, datetime

from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.crypto import encrypt_secret
from app.core.exceptions import NotFoundError
from app.models.notification import (
    ConnectorConfig,
    InAppNotification,
    NotificationRoutingRule,
    NotificationTemplate,
)
from app.schemas.notification import (
    EventOut,
    RoutingRuleIn,
    SmtpConfigIn,
    SmtpConfigOut,
    TemplateIn,
    WhatsAppConfigIn,
    WhatsAppConfigOut,
)
from app.services.notification.connectors.email import send_email
from app.services.notification.events import (
    CONNECTOR_EMAIL,
    CONNECTOR_WHATSAPP,
    EVENT_REGISTRY,
)


# ----------------------------------------------------------------- SMTP ---
async def get_smtp(db: AsyncSession) -> SmtpConfigOut:
    row = await db.scalar(
        select(ConnectorConfig).where(ConnectorConfig.connector == CONNECTOR_EMAIL)
    )
    if not row:
        return SmtpConfigOut()
    c = row.config
    return SmtpConfigOut(
        host=c.get("host"),
        port=c.get("port"),
        username=c.get("username"),
        from_email=c.get("from_email"),
        from_name=c.get("from_name"),
        use_tls=bool(c.get("use_tls", False)),
        start_tls=bool(c.get("start_tls", True)),
        is_active=row.is_active,
        password_set=bool(c.get("password")),
    )


async def upsert_smtp(db: AsyncSession, data: SmtpConfigIn) -> SmtpConfigOut:
    row = await db.scalar(
        select(ConnectorConfig).where(ConnectorConfig.connector == CONNECTOR_EMAIL)
    )
    existing = dict(row.config) if row else {}
    config = {
        "host": data.host,
        "port": data.port,
        "username": data.username,
        "from_email": data.from_email,
        "from_name": data.from_name,
        "use_tls": data.use_tls,
        "start_tls": data.start_tls,
    }
    # Keep the existing (encrypted) password if a new one isn't supplied.
    if data.password:
        config["password"] = encrypt_secret(data.password)
    elif existing.get("password"):
        config["password"] = existing["password"]

    if row:
        row.config = config
        row.is_active = data.is_active
    else:
        row = ConnectorConfig(
            connector=CONNECTOR_EMAIL, config=config, is_active=data.is_active
        )
        db.add(row)
    await db.commit()
    return await get_smtp(db)


async def get_whatsapp(db: AsyncSession) -> WhatsAppConfigOut:
    row = await db.scalar(
        select(ConnectorConfig).where(ConnectorConfig.connector == CONNECTOR_WHATSAPP)
    )
    if not row:
        return WhatsAppConfigOut()
    c = row.config
    return WhatsAppConfigOut(
        app_id=c.get("app_id"),
        business_account_id=c.get("business_account_id"),
        phone_number_id=c.get("phone_number_id"),
        verify_token=c.get("verify_token"),
        is_active=row.is_active,
        access_token_set=bool(c.get("access_token")),
        app_secret_set=bool(c.get("app_secret")),
    )


async def upsert_whatsapp(db: AsyncSession, data: WhatsAppConfigIn) -> WhatsAppConfigOut:
    """Persist WhatsApp Business credentials (front-shell — not dispatched yet)."""
    row = await db.scalar(
        select(ConnectorConfig).where(ConnectorConfig.connector == CONNECTOR_WHATSAPP)
    )
    existing = dict(row.config) if row else {}
    config = {
        "app_id": data.app_id,
        "business_account_id": data.business_account_id,
        "phone_number_id": data.phone_number_id,
        "verify_token": data.verify_token,
    }
    for secret in ("access_token", "app_secret"):
        val = getattr(data, secret)
        if val:
            config[secret] = encrypt_secret(val)
        elif existing.get(secret):
            config[secret] = existing[secret]
    if row:
        row.config = config
        row.is_active = data.is_active
    else:
        row = ConnectorConfig(connector=CONNECTOR_WHATSAPP, config=config, is_active=data.is_active)
        db.add(row)
    await db.commit()
    return await get_whatsapp(db)


async def test_smtp(db: AsyncSession, to: str) -> None:
    await send_email(
        db,
        to=to,
        subject="UPS4ME SMTP test",
        html_body="<p>Your UPS4ME SMTP configuration works. 🎉</p>",
    )


# --------------------------------------------------------------- events ---
def list_events() -> list[EventOut]:
    return [
        EventOut(
            key=e.key,
            source_module=e.source_module,
            title=e.title,
            description=e.description,
            default_connectors=list(e.default_connectors),
            scope=e.scope,
            params=[{"name": n, "description": d} for n, d in e.params],
            document=e.document,
        )
        for e in EVENT_REGISTRY.values()
    ]


# ------------------------------------------------------- routing rules ---
async def list_routes(db: AsyncSession) -> list[NotificationRoutingRule]:
    return list(
        await db.scalars(
            select(NotificationRoutingRule).order_by(NotificationRoutingRule.event_key)
        )
    )


async def create_route(db: AsyncSession, data: RoutingRuleIn) -> NotificationRoutingRule:
    rule = NotificationRoutingRule(**data.model_dump())
    db.add(rule)
    await db.commit()
    await db.refresh(rule)
    return rule


async def update_route(
    db: AsyncSession, rule_id: uuid.UUID, data: RoutingRuleIn
) -> NotificationRoutingRule:
    rule = await db.get(NotificationRoutingRule, rule_id)
    if not rule:
        raise NotFoundError("Routing rule not found")
    for field, value in data.model_dump().items():
        setattr(rule, field, value)
    await db.commit()
    await db.refresh(rule)
    return rule


async def delete_route(db: AsyncSession, rule_id: uuid.UUID) -> None:
    await db.execute(
        delete(NotificationRoutingRule).where(NotificationRoutingRule.id == rule_id)
    )
    await db.commit()


async def restore_default_routes(db: AsyncSession) -> list[NotificationRoutingRule]:
    """Reset the INTERNAL routing matrix to defaults (leaves consumer rules alone)."""
    from app.services.notification.defaults import default_rules
    from app.services.notification.events import CONSUMER_EVENT_KEYS

    await db.execute(
        delete(NotificationRoutingRule).where(
            NotificationRoutingRule.event_key.notin_(CONSUMER_EVENT_KEYS)
        )
    )
    for r in default_rules():
        db.add(NotificationRoutingRule(**r))
    await db.commit()
    return await list_routes(db)


async def restore_default_consumer_routes(db: AsyncSession) -> list[NotificationRoutingRule]:
    """Reset the CONSUMER routing matrix to defaults (leaves internal rules alone)."""
    from app.services.notification.defaults import consumer_default_rules
    from app.services.notification.events import CONSUMER_EVENT_KEYS

    await db.execute(
        delete(NotificationRoutingRule).where(
            NotificationRoutingRule.event_key.in_(CONSUMER_EVENT_KEYS)
        )
    )
    for r in consumer_default_rules():
        db.add(NotificationRoutingRule(**r))
    await db.commit()
    return await list_routes(db)


# ------------------------------------------------------------ templates ---
async def list_templates(db: AsyncSession) -> list[NotificationTemplate]:
    return list(await db.scalars(select(NotificationTemplate)))


async def create_template(db: AsyncSession, data: TemplateIn) -> NotificationTemplate:
    # An admin-authored template is, by definition, not the seeded default.
    tmpl = NotificationTemplate(**data.model_dump(), is_default=False)
    db.add(tmpl)
    await db.commit()
    await db.refresh(tmpl)
    return tmpl


async def update_template(
    db: AsyncSession, template_id: uuid.UUID, data: TemplateIn
) -> NotificationTemplate:
    tmpl = await db.get(NotificationTemplate, template_id)
    if not tmpl:
        raise NotFoundError("Template not found")
    for field, value in data.model_dump().items():
        setattr(tmpl, field, value)
    tmpl.is_default = False
    await db.commit()
    await db.refresh(tmpl)
    return tmpl


async def delete_template(db: AsyncSession, template_id: uuid.UUID) -> None:
    await db.execute(delete(NotificationTemplate).where(NotificationTemplate.id == template_id))
    await db.commit()


def _seed_template(row: dict) -> NotificationTemplate:
    return NotificationTemplate(
        event_key=row["event_key"], connector=row["connector"], locale=row.get("locale", "en"),
        subject=row.get("subject"), body_template=row["body_template"], meta=row.get("meta"),
        is_default=True, is_active=True,
    )


async def restore_default_templates(db: AsyncSession) -> list[NotificationTemplate]:
    """Reset every customer-facing template to its seeded default (re-seeds from code)."""
    from app.services.notification.defaults_templates import default_templates

    rows = default_templates()
    keys = {(r["event_key"], r["connector"]) for r in rows}
    for ek, conn in keys:
        await db.execute(
            delete(NotificationTemplate).where(
                NotificationTemplate.event_key == ek,
                NotificationTemplate.connector == conn,
            )
        )
    for r in rows:
        db.add(_seed_template(r))
    await db.commit()
    return await list_templates(db)


async def restore_default_template(
    db: AsyncSession, event_key: str, connector: str
) -> None:
    """Restore ONE (event, channel) to default. Customer events reseed from the code
    registry; internal events (no seed) revert by deleting the override."""
    from app.services.notification.defaults_templates import default_template

    await db.execute(
        delete(NotificationTemplate).where(
            NotificationTemplate.event_key == event_key,
            NotificationTemplate.connector == connector,
        )
    )
    row = default_template(event_key, connector)
    if row is not None:
        db.add(_seed_template(row))
    await db.commit()


# ------------------------------------------- in-app notifications (self) ---
async def list_inapp(
    db: AsyncSession, user_id: uuid.UUID, *, page: int = 1, page_size: int = 20
) -> tuple[list[InAppNotification], int]:
    base = select(InAppNotification).where(InAppNotification.user_id == user_id)
    total = await db.scalar(select(func.count()).select_from(base.subquery()))
    stmt = (
        base.order_by(InAppNotification.created_at.desc())
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    return list(await db.scalars(stmt)), int(total or 0)


async def unread_count(db: AsyncSession, user_id: uuid.UUID) -> int:
    return int(
        await db.scalar(
            select(func.count())
            .select_from(InAppNotification)
            .where(
                InAppNotification.user_id == user_id,
                InAppNotification.is_read.is_(False),
            )
        )
        or 0
    )


async def mark_read(db: AsyncSession, user_id: uuid.UUID, notif_id: uuid.UUID) -> None:
    await db.execute(
        update(InAppNotification)
        .where(
            InAppNotification.id == notif_id,
            InAppNotification.user_id == user_id,
        )
        .values(is_read=True, read_at=datetime.now(UTC))
    )
    await db.commit()


async def mark_all_read(db: AsyncSession, user_id: uuid.UUID) -> None:
    await db.execute(
        update(InAppNotification)
        .where(
            InAppNotification.user_id == user_id,
            InAppNotification.is_read.is_(False),
        )
        .values(is_read=True, read_at=datetime.now(UTC))
    )
    await db.commit()
