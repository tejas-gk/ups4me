from __future__ import annotations

from fastapi import APIRouter, Depends, Query, Response
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
import uuid

from app.schemas.common import Page
from app.schemas.inventory import (
    InventoryItemMediaIn,
    InventoryItemMediaOut,
    DemandOut,
    InventoryItemOut,
    InventoryTagIn,
    StockDispatchIn,
    StockLevelOut,
    StockOverviewRow,
    UntaggedGroupOut,
)
from app.services import inventory_service

router = APIRouter(prefix="/inventory", tags=["inventory"])


class InventoryFaultyIn(BaseModel):
    reason: str = Field(min_length=1, max_length=500)


@router.get("/items", response_model=Page[InventoryItemOut])
async def list_items(
    page: int = Query(1, ge=1),
    page_size: int = Query(100, ge=1, le=200),
    product_id: uuid.UUID | None = None,
    status: str | None = None,
    search: str | None = None,
    tagged: bool | None = None,
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Serial-tracked units the actor owns (HO warehouse units, or a franchisee's own)."""
    items, total = await inventory_service.list_items(
        db, actor, product_id=product_id, status=status, search=search, tagged=tagged,
        page=page, page_size=page_size,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.get("/untagged", response_model=list[UntaggedGroupOut])
async def untagged_summary(
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Untagged in-stock units the actor owns, grouped by product (for serialising later)."""
    return await inventory_service.untagged_summary(db, actor)


@router.post("/items/{item_id}/tag", response_model=InventoryItemOut)
async def tag_item(
    item_id: uuid.UUID,
    body: InventoryTagIn,
    # READ + an ownership check in the service: a user may serialise only the
    # units in their own inventory (warehouse = HO stock, franchisee = own stock).
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Serialise one untagged unit (UPS4ME mandatory, vendor optional)."""
    return await inventory_service.tag_item(
        db, actor, item_id, body.ups4me_serial, body.vendor_serial
    )


@router.post("/items/{item_id}/faulty", response_model=InventoryItemOut)
async def mark_faulty(
    item_id: uuid.UUID,
    body: InventoryFaultyIn,
    # READ + role/ownership checks in the service: warehouse roles flag HO-owned
    # units, franchise manager/executive flag their own franchise's units.
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Register an in-stock (or returned) unit as Faulty/Damaged, with a reason."""
    return await inventory_service.mark_faulty(db, actor, item_id, body.reason)


@router.get("/overview", response_model=list[StockOverviewRow])
async def stock_overview(
    search: str | None = None,
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Complete on-hand per product (in-stock tagged + untagged + faulty)."""
    return await inventory_service.stock_overview(db, actor, search=search)


@router.get("", response_model=Page[StockLevelOut])
async def list_stock(
    page: int = Query(1, ge=1),
    page_size: int = Query(100, ge=1, le=100),
    search: str | None = None,
    low_stock: int | None = None,
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await inventory_service.list_stock(
        db, actor, page=page, page_size=page_size, search=search, low_stock=low_stock
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


# Declared before nothing dynamic, but grouped: warehouse fulfilment surfaces.
@router.get("/demand", response_model=DemandOut)
async def stock_demand(
    threshold: int = Query(5, ge=0, le=1000),
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await inventory_service.demand(db, actor, threshold=threshold)


@router.post("/dispatch", response_model=list[StockLevelOut])
async def dispatch_stock(
    body: StockDispatchIn,
    actor: User = Depends(require_perm(Perm.INVENTORY_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await inventory_service.dispatch_to_franchise(db, actor, body)


# --- Per-unit evidence: 1 label photo + 1 product photo, both OPTIONAL -------
@router.post("/items/{item_id}/media", response_model=InventoryItemMediaOut, status_code=201)
async def add_item_media(
    item_id: uuid.UUID,
    body: InventoryItemMediaIn,
    actor: User = Depends(require_perm(Perm.INVENTORY_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    """Attach (or replace) this unit's label/product photo while serialising it."""
    return await inventory_service.add_item_media(db, actor, item_id, body)


@router.get("/items/{item_id}/media", response_model=list[InventoryItemMediaOut])
async def list_item_media(
    item_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await inventory_service.list_item_media(db, actor, item_id)


@router.get("/items/{item_id}/media/{media_id}")
async def get_item_media(
    item_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    media = await inventory_service.get_item_media(db, actor, item_id, media_id)
    return Response(
        content=media.data,
        media_type=media.content_type,
        headers={"X-Content-Type-Options": "nosniff"},
    )
