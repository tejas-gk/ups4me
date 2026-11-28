from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
import uuid

from app.schemas.common import Page
from app.schemas.customer import (
    CustomerCreate,
    CustomerOut,
    CustomerProductOut,
    CustomerSerialOut,
    CustomerUpdate,
)
from app.services import customer_service

router = APIRouter(prefix="/customers", tags=["customers"])


@router.get("", response_model=Page[CustomerOut])
async def list_customers(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    search: str | None = None,
    actor: User = Depends(require_perm(Perm.CUSTOMER_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await customer_service.list_customers(
        db, actor, page=page, page_size=page_size, search=search
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=CustomerOut, status_code=201)
async def create_customer(
    body: CustomerCreate,
    actor: User = Depends(require_perm(Perm.CUSTOMER_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await customer_service.create_customer(db, actor, body)


@router.get("/{customer_id}", response_model=CustomerOut)
async def get_customer(
    customer_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.CUSTOMER_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await customer_service.get_customer(db, actor, customer_id)


@router.patch("/{customer_id}", response_model=CustomerOut)
async def update_customer(
    customer_id: uuid.UUID,
    body: CustomerUpdate,
    actor: User = Depends(require_perm(Perm.CUSTOMER_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await customer_service.update_customer(db, actor, customer_id, body)


@router.get("/{customer_id}/serials", response_model=list[CustomerSerialOut])
async def customer_serials(
    customer_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.CUSTOMER_READ)),
    db: AsyncSession = Depends(get_db),
):
    """The customer's UPS4ME + vendor serials, for our records."""
    return await customer_service.list_serials(db, actor, customer_id)


@router.get("/{customer_id}/products", response_model=list[CustomerProductOut])
async def customer_products(
    customer_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.CUSTOMER_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Products the customer owns (from their sale invoices; serials when captured)."""
    return await customer_service.list_owned_products(db, actor, customer_id)
