from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Message
from app.schemas.notification import (
    EventOut,
    RoutingRuleIn,
    RoutingRuleOut,
    SmtpConfigIn,
    SmtpConfigOut,
    SmtpTestRequest,
    TemplateIn,
    TemplateOut,
    WhatsAppConfigIn,
    WhatsAppConfigOut,
)
from app.schemas.settings import (
    GstSettingIn,
    GstSettingOut,
    ServiceChargeIn,
    ServiceChargeOut,
)
from app.services import settings_service
from app.services.notification import config_service

router = APIRouter(prefix="/admin", tags=["admin"])

_guard = require_perm(Perm.NOTIFICATION_CONFIG)
_settings_guard = require_perm(Perm.SETTINGS_MANAGE)


# ---- Global settings (GST) ----
@router.get("/settings/gst", response_model=GstSettingOut)
async def get_gst(_: User = Depends(_settings_guard), db: AsyncSession = Depends(get_db)):
    return GstSettingOut(gst_rate=float(await settings_service.get_gst_rate(db)))


@router.put("/settings/gst", response_model=GstSettingOut)
async def put_gst(
    body: GstSettingIn, _: User = Depends(_settings_guard), db: AsyncSession = Depends(get_db)
):
    await settings_service.set_setting(db, settings_service.GST_RATE_KEY, body.gst_rate)
    return GstSettingOut(gst_rate=body.gst_rate)


# ---- Global settings (normal service charge) ----
@router.get("/settings/service-charge", response_model=ServiceChargeOut)
async def get_service_charge(
    _: User = Depends(_settings_guard), db: AsyncSession = Depends(get_db)
):
    return ServiceChargeOut(service_charge=float(await settings_service.get_service_charge(db)))


@router.put("/settings/service-charge", response_model=ServiceChargeOut)
async def put_service_charge(
    body: ServiceChargeIn, _: User = Depends(_settings_guard), db: AsyncSession = Depends(get_db)
):
    await settings_service.set_setting(db, settings_service.SERVICE_CHARGE_KEY, body.service_charge)
    return ServiceChargeOut(service_charge=body.service_charge)


# ---- SMTP ----
@router.get("/settings/smtp", response_model=SmtpConfigOut)
async def get_smtp(_: User = Depends(_guard), db: AsyncSession = Depends(get_db)):
    return await config_service.get_smtp(db)


@router.put("/settings/smtp", response_model=SmtpConfigOut)
async def put_smtp(
    body: SmtpConfigIn, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    return await config_service.upsert_smtp(db, body)


@router.post("/settings/smtp/test", response_model=Message)
async def test_smtp(
    body: SmtpTestRequest, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    await config_service.test_smtp(db, body.to)
    return Message(message=f"Test email sent to {body.to}")


# ---- WhatsApp (front-shell config; not dispatched yet) ----
@router.get("/settings/whatsapp", response_model=WhatsAppConfigOut)
async def get_whatsapp(_: User = Depends(_guard), db: AsyncSession = Depends(get_db)):
    return await config_service.get_whatsapp(db)


@router.put("/settings/whatsapp", response_model=WhatsAppConfigOut)
async def put_whatsapp(
    body: WhatsAppConfigIn, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    return await config_service.upsert_whatsapp(db, body)


# ---- Events catalog ----
@router.get("/notification-events", response_model=list[EventOut])
async def list_events(_: User = Depends(_guard)):
    return config_service.list_events()


# ---- Routing rules ----
@router.get("/notification-routing", response_model=list[RoutingRuleOut])
async def list_routes(_: User = Depends(_guard), db: AsyncSession = Depends(get_db)):
    return await config_service.list_routes(db)


@router.post("/notification-routing/restore-defaults", response_model=list[RoutingRuleOut])
async def restore_default_routes(_: User = Depends(_guard), db: AsyncSession = Depends(get_db)):
    """Reset the INTERNAL routing matrix to the canonical seeded defaults."""
    return await config_service.restore_default_routes(db)


@router.post("/notification-routing/restore-defaults/consumer", response_model=list[RoutingRuleOut])
async def restore_default_consumer_routes(_: User = Depends(_guard), db: AsyncSession = Depends(get_db)):
    """Reset the CONSUMER routing matrix to the canonical seeded defaults."""
    return await config_service.restore_default_consumer_routes(db)


@router.post("/notification-routing", response_model=RoutingRuleOut, status_code=201)
async def create_route(
    body: RoutingRuleIn, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    return await config_service.create_route(db, body)


@router.patch("/notification-routing/{rule_id}", response_model=RoutingRuleOut)
async def update_route(
    rule_id: uuid.UUID,
    body: RoutingRuleIn,
    _: User = Depends(_guard),
    db: AsyncSession = Depends(get_db),
):
    return await config_service.update_route(db, rule_id, body)


@router.delete("/notification-routing/{rule_id}", response_model=Message)
async def delete_route(
    rule_id: uuid.UUID, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    await config_service.delete_route(db, rule_id)
    return Message(message="Rule deleted")


# ---- Templates ----
@router.get("/notification-templates", response_model=list[TemplateOut])
async def list_templates(_: User = Depends(_guard), db: AsyncSession = Depends(get_db)):
    return await config_service.list_templates(db)


@router.post("/notification-templates", response_model=TemplateOut, status_code=201)
async def create_template(
    body: TemplateIn, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    return await config_service.create_template(db, body)


@router.patch("/notification-templates/{template_id}", response_model=TemplateOut)
async def update_template(
    template_id: uuid.UUID,
    body: TemplateIn,
    _: User = Depends(_guard),
    db: AsyncSession = Depends(get_db),
):
    return await config_service.update_template(db, template_id, body)


@router.delete("/notification-templates/{template_id}", response_model=Message)
async def delete_template(
    template_id: uuid.UUID, _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    await config_service.delete_template(db, template_id)
    return Message(message="Template deleted")


@router.post("/notification-templates/restore-defaults", response_model=list[TemplateOut])
async def restore_default_templates(
    _: User = Depends(_guard), db: AsyncSession = Depends(get_db)
):
    """Reset all customer-facing message templates to their seeded defaults."""
    return await config_service.restore_default_templates(db)


@router.post("/notification-templates/{event_key}/{connector}/restore-default", response_model=Message)
async def restore_default_template(
    event_key: str,
    connector: str,
    _: User = Depends(_guard),
    db: AsyncSession = Depends(get_db),
):
    """Reset ONE (event, channel) message to its default (or clear an internal override)."""
    await config_service.restore_default_template(db, event_key, connector)
    return Message(message="Template restored to default")
