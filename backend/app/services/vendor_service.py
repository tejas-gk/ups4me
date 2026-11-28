"""Vendor master (SOW §21) — global, HO-managed (mirrors product_service)."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError
from app.models.vendor import Vendor
from app.schemas.vendor import VendorCreate, VendorUpdate
from app.services import code_service


async def list_vendors(
    db: AsyncSession,
    *,
    page: int = 1,
    page_size: int = 50,
    search: str | None = None,
    active_only: bool = False,
    archived_only: bool = False,
) -> tuple[list[Vendor], int]:
    stmt = select(Vendor)
    # Archived vendors are hidden from normal lists and shown only on demand.
    stmt = stmt.where(
        Vendor.archived_at.is_not(None) if archived_only else Vendor.archived_at.is_(None)
    )
    if active_only:
        stmt = stmt.where(Vendor.is_active.is_(True))
    if search:
        like = f"%{search}%"
        stmt = stmt.where(or_(Vendor.name.ilike(like), Vendor.code.ilike(like)))
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Vendor.name).limit(page_size).offset((page - 1) * page_size)
    return list(await db.scalars(stmt)), int(total or 0)


async def get_vendor(db: AsyncSession, vendor_id: uuid.UUID) -> Vendor:
    vendor = await db.get(Vendor, vendor_id)
    if not vendor:
        raise NotFoundError("Vendor not found")
    return vendor


async def create_vendor(db: AsyncSession, data: VendorCreate) -> Vendor:
    code = await code_service.next_code(db, "vendor")  # HO master data → VN-00001
    vendor = Vendor(code=code, **data.model_dump())
    db.add(vendor)
    await db.commit()
    await db.refresh(vendor)
    return vendor


async def update_vendor(db: AsyncSession, vendor_id: uuid.UUID, data: VendorUpdate) -> Vendor:
    vendor = await get_vendor(db, vendor_id)
    if vendor.archived_at is not None:
        raise ConflictError("This vendor is archived and can't be edited.")
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(vendor, field, value)
    await db.commit()
    await db.refresh(vendor)
    return vendor


async def archive_vendor(db: AsyncSession, vendor_id: uuid.UUID) -> Vendor:
    """Archive a vendor: hidden from lists and no longer editable, but kept so
    historical purchase orders stay referable."""
    vendor = await get_vendor(db, vendor_id)
    if vendor.archived_at is not None:
        raise ConflictError("This vendor is already archived.")
    vendor.archived_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(vendor)
    return vendor
