"""Warehouse master — a plain reference list (mirrors vendor_service).

Nothing in the system is scoped to a warehouse: stock remains one central pool.
A warehouse row only supplies an address to stamp onto a purchase order or a
dispatch, so deletion is a straight row delete — the documents that referenced
it keep their address snapshot and their FK goes NULL.
"""

from __future__ import annotations

import uuid

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError
from app.models.warehouse import Warehouse
from app.schemas.warehouse import WarehouseCreate, WarehouseUpdate
from app.services import code_service


async def list_warehouses(
    db: AsyncSession,
    *,
    page: int = 1,
    page_size: int = 50,
    search: str | None = None,
    active_only: bool = False,
) -> tuple[list[Warehouse], int]:
    stmt = select(Warehouse)
    if active_only:
        stmt = stmt.where(Warehouse.is_active.is_(True))
    if search:
        like = f"%{search}%"
        stmt = stmt.where(or_(Warehouse.name.ilike(like), Warehouse.code.ilike(like)))
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Warehouse.name).limit(page_size).offset((page - 1) * page_size)
    return list(await db.scalars(stmt)), int(total or 0)


async def get_warehouse(db: AsyncSession, warehouse_id: uuid.UUID) -> Warehouse:
    warehouse = await db.get(Warehouse, warehouse_id)
    if not warehouse:
        raise NotFoundError("Warehouse not found")
    return warehouse


async def create_warehouse(db: AsyncSession, data: WarehouseCreate) -> Warehouse:
    code = await code_service.next_code(db, "warehouse")  # HO master data → WH-00001
    warehouse = Warehouse(code=code, **data.model_dump())
    db.add(warehouse)
    await db.commit()
    await db.refresh(warehouse)
    return warehouse


async def update_warehouse(
    db: AsyncSession, warehouse_id: uuid.UUID, data: WarehouseUpdate
) -> Warehouse:
    warehouse = await get_warehouse(db, warehouse_id)
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(warehouse, field, value)
    await db.commit()
    await db.refresh(warehouse)
    return warehouse


async def delete_warehouse(db: AsyncSession, warehouse_id: uuid.UUID) -> Warehouse:
    """Remove a warehouse. Existing purchase orders / dispatches keep the address
    that was stamped on them; only their `warehouse_id` is cleared (FK SET NULL)."""
    warehouse = await get_warehouse(db, warehouse_id)
    if await db.scalar(select(func.count()).select_from(Warehouse.__table__)) <= 1:
        raise ConflictError("At least one warehouse must remain.")
    await db.delete(warehouse)
    await db.commit()
    return warehouse
