"""Admin-configurable end-user product types (UPS/Battery/…) with dynamic fields
+ condition→role routing (SOW §1). Global master data (not franchise-scoped)."""

from __future__ import annotations

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFoundError
from app.models.product_type import ProductType, ProductTypeField
from app.schemas.product_type import ProductTypeIn


async def list_types(db: AsyncSession, *, active_only: bool = False) -> list[ProductType]:
    stmt = select(ProductType)
    if active_only:
        stmt = stmt.where(ProductType.is_active.is_(True))
    stmt = stmt.order_by(ProductType.sort, ProductType.name)
    return list(await db.scalars(stmt))


async def get_type(db: AsyncSession, type_id: uuid.UUID) -> ProductType:
    pt = await db.get(ProductType, type_id)
    if pt is None:
        raise NotFoundError("Product type not found")
    return pt


def _apply_fields(pt: ProductType, data: ProductTypeIn) -> None:
    pt.fields = [
        ProductTypeField(
            group=f.group.value,
            name=f.name,
            datatype=f.datatype.value,
            # Readings never carry routing (only lead requirements route the lead).
            options=f.options,
            routing=f.routing if f.group.value == "requirement" else {},
            required=f.required,
            sort=f.sort if f.sort else i,
        )
        for i, f in enumerate(data.fields)
    ]


async def create_type(db: AsyncSession, data: ProductTypeIn) -> ProductType:
    pt = ProductType(
        name=data.name,
        prefix=(data.prefix or None) and data.prefix.strip().upper() or None,
        qty_enabled=data.qty_enabled,
        is_active=data.is_active,
        sort=data.sort,
    )
    _apply_fields(pt, data)
    db.add(pt)
    await db.commit()
    await db.refresh(pt)
    return pt


async def update_type(db: AsyncSession, type_id: uuid.UUID, data: ProductTypeIn) -> ProductType:
    pt = await get_type(db, type_id)
    pt.name = data.name
    pt.prefix = (data.prefix or None) and data.prefix.strip().upper() or None
    pt.qty_enabled = data.qty_enabled
    pt.is_active = data.is_active
    pt.sort = data.sort
    _apply_fields(pt, data)  # replace-all fields (cascade delete-orphan)
    await db.commit()
    await db.refresh(pt)
    return pt


async def delete_type(db: AsyncSession, type_id: uuid.UUID) -> None:
    pt = await get_type(db, type_id)
    await db.delete(pt)
    await db.commit()
