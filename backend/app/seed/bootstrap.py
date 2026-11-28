"""Idempotent startup seeding: superadmin, event catalog, default routing."""

from __future__ import annotations

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.logging import get_logger
from app.core.permissions import Role
from app.core.security import hash_password
from app.db.session import SessionLocal
from app.models.app_setting import AppSetting
from app.models.notification import NotificationEvent, NotificationRoutingRule
from app.models.product_type import ProductType, ProductTypeField
from app.models.user import User
from app.services.notification.events import EVENT_REGISTRY

log = get_logger(__name__)


async def ensure_superadmin(db: AsyncSession) -> None:
    if not settings.SUPERADMIN_EMAIL or not settings.SUPERADMIN_PASSWORD:
        log.warning("SUPERADMIN_EMAIL/PASSWORD not set; skipping superadmin seed")
        return
    existing_admin = await db.scalar(
        select(func.count()).select_from(User).where(User.role == Role.ADMIN.value)
    )
    if existing_admin:
        return
    admin = User(
        email=settings.SUPERADMIN_EMAIL.lower(),
        full_name=settings.SUPERADMIN_NAME,
        role=Role.ADMIN.value,
        franchise_id=None,
        password_hash=hash_password(settings.SUPERADMIN_PASSWORD),
        is_active=True,
        is_verified=True,
    )
    db.add(admin)
    await db.commit()
    log.info("seeded superadmin %s", admin.email)


async def sync_events(db: AsyncSession) -> None:
    existing = {e.key for e in await db.scalars(select(NotificationEvent))}
    for spec in EVENT_REGISTRY.values():
        if spec.key not in existing:
            db.add(
                NotificationEvent(
                    key=spec.key,
                    source_module=spec.source_module,
                    title=spec.title,
                    description=spec.description,
                    default_enabled=True,
                    scope=spec.scope,
                )
            )
    await db.commit()


async def ensure_default_routes(db: AsyncSession) -> None:
    """Seed the routing matrix from the canonical defaults on a fresh install.
    (An existing internal matrix is left untouched; use "Restore defaults" to reset
    it.) The CONSUMER rules are backfilled once even on an existing install, since
    they are a newly-added set."""
    from app.services.notification.defaults import consumer_default_rules, default_rules
    from app.services.notification.events import CONSUMER_EVENT_KEYS

    count = await db.scalar(select(func.count()).select_from(NotificationRoutingRule))
    if not count:
        for r in default_rules() + consumer_default_rules():
            db.add(NotificationRoutingRule(**r))
        await db.commit()
        log.info("seeded default notification routing matrix (internal + consumer)")
        return
    # Existing install: add a default rule for any consumer/share event that has none
    # (covers newly-added consumer/share events without touching existing rules).
    existing_keys = set(
        await db.scalars(
            select(NotificationRoutingRule.event_key).where(
                NotificationRoutingRule.event_key.in_(CONSUMER_EVENT_KEYS)
            )
        )
    )
    added = False
    for r in consumer_default_rules():
        if r["event_key"] not in existing_keys:
            db.add(NotificationRoutingRule(**r))
            added = True
    if added:
        await db.commit()
        log.info("backfilled missing consumer/share notification routing rules")


async def ensure_default_templates(db: AsyncSession) -> None:
    """Backfill any missing customer-facing message template from the code defaults."""
    from app.models.notification import NotificationTemplate
    from app.services.notification.defaults_templates import default_templates

    existing = {
        (ek, conn)
        for ek, conn in await db.execute(
            select(NotificationTemplate.event_key, NotificationTemplate.connector)
        )
    }
    added = 0
    for r in default_templates():
        if (r["event_key"], r["connector"]) in existing:
            continue
        db.add(NotificationTemplate(
            event_key=r["event_key"], connector=r["connector"], locale=r.get("locale", "en"),
            subject=r.get("subject"), body_template=r["body_template"], meta=r.get("meta"),
            is_default=True, is_active=True,
        ))
        added += 1
    if added:
        await db.commit()
        log.info("seeded %d default notification templates", added)


async def ensure_default_settings(db: AsyncSession) -> None:
    existing = await db.scalar(select(AppSetting).where(AppSetting.key == "gst_rate"))
    if existing is None:
        db.add(AppSetting(key="gst_rate", value={"value": 18}))
        await db.commit()
    charge = await db.scalar(
        select(AppSetting).where(AppSetting.key == "normal_service_charge")
    )
    if charge is None:
        db.add(AppSetting(key="normal_service_charge", value={"value": 500}))
        await db.commit()


async def ensure_default_product_types(db: AsyncSession) -> None:
    """Seed UPS + Battery, each qty-enabled with a single 'Specification' text field."""
    count = await db.scalar(select(func.count()).select_from(ProductType))
    if count:
        return
    for i, (name, prefix) in enumerate([("UPS", "UPS"), ("Battery", "BAT")]):
        pt = ProductType(name=name, prefix=prefix, qty_enabled=True, is_active=True, sort=i)
        pt.fields = [
            ProductTypeField(name="Specification", datatype="text", sort=0)
        ]
        db.add(pt)
    await db.commit()
    log.info("seeded default product types (UPS, Battery)")


async def ensure_ups_reading_fields(db: AsyncSession) -> None:
    """Seed the UPS product type's commissioning 'readings' — input/output volts +
    load% (numbers). Idempotent: skips if the UPS type already has reading fields."""
    ups = await db.scalar(select(ProductType).where(ProductType.name == "UPS"))
    if ups is None:
        return
    if any(f.group == "reading" for f in ups.fields):
        return
    base = len(ups.fields)
    for i, name in enumerate(["Input (V)", "Output (V)", "Load (%)"]):
        db.add(
            ProductTypeField(
                product_type_id=ups.id, group="reading", name=name,
                datatype="number", required=True, sort=base + i,
            )
        )
    await db.commit()
    log.info("seeded UPS commissioning reading fields")


async def ensure_spare_part_type(db: AsyncSession) -> None:
    """Seed the 'Spare Part' product type (idempotent by name). Products tagged with
    this type are the only ones offered in the technician spare-part request page."""
    existing = await db.scalar(select(ProductType).where(ProductType.name == "Spare Part"))
    if existing is not None:
        return
    sort = await db.scalar(select(func.count()).select_from(ProductType))
    pt = ProductType(name="Spare Part", prefix="SP", qty_enabled=True, is_active=True, sort=int(sort or 0))
    pt.fields = [ProductTypeField(name="Specification", datatype="text", sort=0)]
    db.add(pt)
    await db.commit()
    log.info("seeded Spare Part product type")


async def ensure_product_type_links(db: AsyncSession) -> None:
    """Best-effort: link catalog products with no product type to a type by name
    (dev convenience so readings resolve). Only touches unlinked products."""
    from app.models.product import Product

    types = {t.name.lower(): t.id for t in await db.scalars(select(ProductType))}
    products = await db.scalars(select(Product).where(Product.product_type_id.is_(None)))
    changed = 0
    for p in products:
        name = (p.name or "").lower()
        match = next((tid for tname, tid in types.items() if tname in name), None)
        if match is not None:
            p.product_type_id = match
            changed += 1
    if changed:
        await db.commit()
        log.info("linked %d products to a product type", changed)


async def ensure_default_amc_plans(db: AsyncSession) -> None:
    """Seed the three built-in AMC plans as editable master data (SOW §9)."""
    from app.models.amc_plan import AMCPlan

    count = await db.scalar(select(func.count()).select_from(AMCPlan))
    if count:
        return
    plans = [
        ("Standard (1 year)", 12, 2, 2000),
        ("Comprehensive (1 year)", 12, 4, 5000),
        ("3-Year", 36, 12, 12000),
    ]
    for i, (name, months, visits, cost) in enumerate(plans):
        db.add(AMCPlan(name=name, months=months, visits_included=visits, cost=cost, sort=i))
    await db.commit()
    log.info("seeded default AMC plans")


async def run_bootstrap() -> None:
    async with SessionLocal() as db:
        await ensure_superadmin(db)
        await sync_events(db)
        await ensure_default_routes(db)
        await ensure_default_templates(db)
        await ensure_default_settings(db)
        await ensure_default_product_types(db)
        await ensure_ups_reading_fields(db)
        await ensure_spare_part_type(db)
        await ensure_product_type_links(db)
        await ensure_default_amc_plans(db)
