from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.vendor import VendorCreate, VendorOut, VendorUpdate
from app.services import vendor_service

router = APIRouter(prefix="/vendors", tags=["vendors"])


@router.get("", response_model=Page[VendorOut])
async def list_vendors(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    search: str | None = None,
    active_only: bool = False,
    archived_only: bool = False,
    actor: User = Depends(require_perm(Perm.VENDOR_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await vendor_service.list_vendors(
        db, page=page, page_size=page_size, search=search,
        active_only=active_only, archived_only=archived_only,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=VendorOut, status_code=201)
async def create_vendor(
    body: VendorCreate,
    actor: User = Depends(require_perm(Perm.VENDOR_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await vendor_service.create_vendor(db, body)


@router.get("/{vendor_id}", response_model=VendorOut)
async def get_vendor(
    vendor_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.VENDOR_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await vendor_service.get_vendor(db, vendor_id)


@router.patch("/{vendor_id}", response_model=VendorOut)
async def update_vendor(
    vendor_id: uuid.UUID,
    body: VendorUpdate,
    actor: User = Depends(require_perm(Perm.VENDOR_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await vendor_service.update_vendor(db, vendor_id, body)


@router.post("/{vendor_id}/archive", response_model=VendorOut)
async def archive_vendor(
    vendor_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.VENDOR_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await vendor_service.archive_vendor(db, vendor_id)
