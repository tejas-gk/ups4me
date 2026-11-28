from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.inventory import InventoryItemOut
from app.schemas.spare_part import (
    SparePartDecision,
    SparePartRequestCreate,
    SparePartRequestOut,
    SparePartReturnCreate,
    SparePartReturnMediaIn,
    SparePartReturnMediaOut,
    SparePartReturnOut,
)
from app.services import spare_part_service as svc

router = APIRouter(prefix="/spare-parts", tags=["spare-parts"])


# ---- Requests ----
@router.get("/requests", response_model=list[SparePartRequestOut])
async def list_requests(
    service_request_id: uuid.UUID | None = None,
    status: str | None = None,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_requests(db, actor, service_id=service_request_id, status=status)


@router.post("/requests", response_model=SparePartRequestOut, status_code=201)
async def create_request(
    body: SparePartRequestCreate,
    actor: User = Depends(require_perm(Perm.SPARE_PART_REQUEST)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.create_request(db, actor, body)


@router.get("/requests/{request_id}", response_model=SparePartRequestOut)
async def get_request(
    request_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_request(db, actor, request_id)


@router.post("/requests/{request_id}/decision", response_model=SparePartRequestOut)
async def decide_request(
    request_id: uuid.UUID,
    body: SparePartDecision,
    actor: User = Depends(require_perm(Perm.SPARE_PART_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.decide_request(db, actor, request_id, approve=body.approve, note=body.note)


@router.post("/requests/{request_id}/fulfill", response_model=SparePartRequestOut)
async def fulfill_request(
    request_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SPARE_PART_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.fulfill_request(db, actor, request_id)


@router.post("/requests/{request_id}/cancel", response_model=SparePartRequestOut)
async def cancel_request(
    request_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SPARE_PART_REQUEST)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.cancel_request(db, actor, request_id)


# ---- Returns (faulty parts) ----
@router.get("/returns", response_model=list[SparePartReturnOut])
async def list_returns(
    status: str | None = None,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_returns(db, actor, status=status)


@router.post("/returns", response_model=SparePartReturnOut, status_code=201)
async def create_return(
    body: SparePartReturnCreate,
    actor: User = Depends(require_perm(Perm.SPARE_PART_REQUEST)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.create_return(db, actor, body)


@router.post("/returns/{return_id}/media", response_model=SparePartReturnMediaOut, status_code=201)
async def add_return_media(
    return_id: uuid.UUID,
    body: SparePartReturnMediaIn,
    actor: User = Depends(require_perm(Perm.SPARE_PART_REQUEST)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.add_return_media(db, actor, return_id, body)


@router.get("/returns/{return_id}/media", response_model=list[SparePartReturnMediaOut])
async def list_return_media(
    return_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_return_media(db, actor, return_id)


@router.get("/returns/{return_id}/media/{media_id}")
async def get_return_media(
    return_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    raw, content_type = await svc.get_return_media(db, actor, return_id, media_id)
    return Response(content=raw, media_type=content_type,
                    headers={"X-Content-Type-Options": "nosniff"})


@router.post("/returns/{return_id}/accept", response_model=SparePartReturnOut)
async def accept_return(
    return_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SPARE_PART_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.accept_return(db, actor, return_id)


# ---- Faulty inventory (owner-scoped: HO warehouse or a franchisee) ----
# Listing is open to anyone who can read inventory (scoped to their own units);
# fixing / discarding still needs FAULTY_MANAGE.
@router.get("/faulty", response_model=list[InventoryItemOut])
async def list_faulty(
    actor: User = Depends(require_perm(Perm.INVENTORY_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_faulty(db, actor)


@router.post("/faulty/{item_id}/fixed", response_model=InventoryItemOut)
async def mark_fixed(
    item_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.FAULTY_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.mark_fixed(db, actor, item_id)


@router.post("/faulty/{item_id}/discard", status_code=204)
async def discard_faulty(
    item_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.FAULTY_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    await svc.discard(db, actor, item_id)
