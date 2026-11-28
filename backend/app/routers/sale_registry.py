from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.sale_registry import SaleRegistryCustomerRow, SaleRegistryRow
from app.services import sale_registry_service

router = APIRouter(prefix="/sale-registry", tags=["sale-registry"])


@router.get("", response_model=list[SaleRegistryRow])
async def list_products(
    franchise_id: uuid.UUID | None = None,
    search: str | None = None,
    actor: User = Depends(require_perm(Perm.SALE_REGISTRY_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await sale_registry_service.list_products(
        db, actor, franchise_id=franchise_id, search=search
    )


@router.get("/products/{product_id}/customers", response_model=list[SaleRegistryCustomerRow])
async def list_product_customers(
    product_id: uuid.UUID,
    franchise_id: uuid.UUID | None = None,
    warranty: str | None = None,  # "in" | "out"
    amc: str | None = None,       # "active"
    search: str | None = None,
    actor: User = Depends(require_perm(Perm.SALE_REGISTRY_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await sale_registry_service.list_product_customers(
        db, actor, product_id, franchise_id=franchise_id,
        warranty=warranty, amc=amc, search=search,
    )
