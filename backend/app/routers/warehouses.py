from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.warehouse import WarehouseCreate, WarehouseOut, WarehouseUpdate
from app.services import warehouse_service

router = APIRouter(prefix="/warehouses", tags=["warehouses"])


@router.get("", response_model=Page[WarehouseOut])
async def list_warehouses(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    search: str | None = None,
    active_only: bool = False,
    actor: User = Depends(require_perm(Perm.WAREHOUSE_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await warehouse_service.list_warehouses(
        db, page=page, page_size=page_size, search=search, active_only=active_only
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=WarehouseOut, status_code=201)
async def create_warehouse(
    body: WarehouseCreate,
    actor: User = Depends(require_perm(Perm.WAREHOUSE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await warehouse_service.create_warehouse(db, body)


@router.get("/{warehouse_id}", response_model=WarehouseOut)
async def get_warehouse(
    warehouse_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.WAREHOUSE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await warehouse_service.get_warehouse(db, warehouse_id)


@router.patch("/{warehouse_id}", response_model=WarehouseOut)
async def update_warehouse(
    warehouse_id: uuid.UUID,
    body: WarehouseUpdate,
    actor: User = Depends(require_perm(Perm.WAREHOUSE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await warehouse_service.update_warehouse(db, warehouse_id, body)


@router.delete("/{warehouse_id}", response_model=WarehouseOut)
async def delete_warehouse(
    warehouse_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.WAREHOUSE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await warehouse_service.delete_warehouse(db, warehouse_id)
