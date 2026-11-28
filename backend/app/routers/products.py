from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.product import ProductCreate, ProductOut, ProductUpdate
from app.services import product_service

router = APIRouter(prefix="/products", tags=["products"])


@router.get("", response_model=Page[ProductOut])
async def list_products(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    search: str | None = None,
    active_only: bool = False,
    product_type_id: uuid.UUID | None = None,
    archived_only: bool = False,
    actor: User = Depends(require_perm(Perm.PRODUCT_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await product_service.list_products(
        db, page=page, page_size=page_size, search=search,
        active_only=active_only, product_type_id=product_type_id,
        archived_only=archived_only,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=ProductOut, status_code=201)
async def create_product(
    body: ProductCreate,
    actor: User = Depends(require_perm(Perm.PRODUCT_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await product_service.create_product(db, body)


@router.get("/{product_id}", response_model=ProductOut)
async def get_product(
    product_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PRODUCT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await product_service.get_product(db, product_id)


@router.patch("/{product_id}", response_model=ProductOut)
async def update_product(
    product_id: uuid.UUID,
    body: ProductUpdate,
    actor: User = Depends(require_perm(Perm.PRODUCT_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await product_service.update_product(db, product_id, body)


@router.post("/{product_id}/archive", response_model=ProductOut)
async def archive_product(
    product_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PRODUCT_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await product_service.archive_product(db, product_id)
