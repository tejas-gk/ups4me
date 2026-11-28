from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Message
from app.schemas.product_type import ProductTypeIn, ProductTypeOut
from app.services import product_type_service

router = APIRouter(prefix="/product-types", tags=["product-types"])


@router.get("", response_model=list[ProductTypeOut])
async def list_product_types(
    active_only: bool = False,
    _: User = Depends(require_perm(Perm.PRODUCT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await product_type_service.list_types(db, active_only=active_only)


@router.post("", response_model=ProductTypeOut, status_code=201)
async def create_product_type(
    body: ProductTypeIn,
    _: User = Depends(require_perm(Perm.PRODUCT_TYPE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await product_type_service.create_type(db, body)


@router.get("/{type_id}", response_model=ProductTypeOut)
async def get_product_type(
    type_id: uuid.UUID,
    _: User = Depends(require_perm(Perm.PRODUCT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await product_type_service.get_type(db, type_id)


@router.put("/{type_id}", response_model=ProductTypeOut)
async def update_product_type(
    type_id: uuid.UUID,
    body: ProductTypeIn,
    _: User = Depends(require_perm(Perm.PRODUCT_TYPE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await product_type_service.update_type(db, type_id, body)


@router.delete("/{type_id}", response_model=Message)
async def delete_product_type(
    type_id: uuid.UUID,
    _: User = Depends(require_perm(Perm.PRODUCT_TYPE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    await product_type_service.delete_type(db, type_id)
    return Message(message="Product type deleted")
