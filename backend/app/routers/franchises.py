from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import get_current_user, require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.franchise import (
    FranchiseCreate,
    FranchiseDeleteOut,
    FranchiseOut,
    FranchiseUpdate,
)
from app.services import franchise_service

router = APIRouter(prefix="/franchises", tags=["franchises"])


@router.get("", response_model=Page[FranchiseOut])
async def list_franchises(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=200),
    search: str | None = None,
    is_active: bool | None = None,
    actor: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    items, total = await franchise_service.list_franchises(
        db, actor, page=page, page_size=page_size, search=search, is_active=is_active
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=FranchiseOut, status_code=201)
async def create_franchise(
    body: FranchiseCreate,
    _: User = Depends(require_perm(Perm.FRANCHISE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await franchise_service.create_franchise(db, body)


@router.get("/{franchise_id}", response_model=FranchiseOut)
async def get_franchise(
    franchise_id: uuid.UUID,
    actor: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    return await franchise_service.get_franchise(db, actor, franchise_id)


@router.patch("/{franchise_id}", response_model=FranchiseOut)
async def update_franchise(
    franchise_id: uuid.UUID,
    body: FranchiseUpdate,
    _: User = Depends(require_perm(Perm.FRANCHISE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await franchise_service.update_franchise(db, franchise_id, body)


@router.delete("/{franchise_id}", response_model=FranchiseDeleteOut)
async def delete_franchise(
    franchise_id: uuid.UUID,
    _: User = Depends(require_perm(Perm.FRANCHISE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    """Permanently wipe a franchise and ALL its data (users, customers, orders,
    invoices, stock, …). Irreversible — the web UI gates this behind a typed
    confirmation of the franchise code."""
    franchise, wiped = await franchise_service.delete_franchise(db, franchise_id)
    total = sum(wiped.values())
    return FranchiseDeleteOut(
        message=f"Franchise '{franchise.name}' and {total} related records were permanently deleted.",
        wiped=wiped,
    )
