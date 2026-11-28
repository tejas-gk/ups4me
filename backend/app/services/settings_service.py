"""Generic admin settings (key/value) + typed helpers (GST rate)."""

from __future__ import annotations

from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.app_setting import AppSetting

GST_RATE_KEY = "gst_rate"
DEFAULT_GST_RATE = Decimal("18")
SERVICE_CHARGE_KEY = "normal_service_charge"
DEFAULT_SERVICE_CHARGE = Decimal("500")


async def get_setting(db: AsyncSession, key: str, default=None):
    row = await db.scalar(select(AppSetting).where(AppSetting.key == key))
    if row is None:
        return default
    return row.value.get("value") if isinstance(row.value, dict) else row.value


async def set_setting(db: AsyncSession, key: str, value) -> None:
    row = await db.scalar(select(AppSetting).where(AppSetting.key == key))
    if row is None:
        row = AppSetting(key=key, value={"value": value})
        db.add(row)
    else:
        row.value = {"value": value}
    await db.commit()


async def get_gst_rate(db: AsyncSession) -> Decimal:
    raw = await get_setting(db, GST_RATE_KEY)
    if raw is None:
        return DEFAULT_GST_RATE
    try:
        return Decimal(str(raw))
    except Exception:  # noqa: BLE001 — fall back to the default on a bad stored value
        return DEFAULT_GST_RATE


async def get_service_charge(db: AsyncSession) -> Decimal:
    """The configurable default labour charge for an uncovered service (SOW §22)."""
    raw = await get_setting(db, SERVICE_CHARGE_KEY)
    if raw is None:
        return DEFAULT_SERVICE_CHARGE
    try:
        return Decimal(str(raw))
    except Exception:  # noqa: BLE001
        return DEFAULT_SERVICE_CHARGE
