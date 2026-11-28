from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_any_perm, require_perm
from app.models.document_token import DocumentType
from app.models.user import User
from app.schemas.common import Page
from app.schemas.dispatch import (
    DispatchAssignExecutive,
    DispatchDirectIn,
    DispatchFulfillIn,
    DispatchItemOut,
    DispatchMediaIn,
    DispatchMediaOut,
    DispatchOrderOut,
    DispatchReceiveIn,
    DispatchRequestIn,
    DispatchUpdateIn,
    DispatchSerialSheetOut,
    DispatchSerialsIn,
    DispatchShipIn,
)
from app.schemas.document import LinkOut
from app.schemas.order import WorkloadBrief
from app.services import dispatch_service as svc, document_service

router = APIRouter(prefix="/dispatch", tags=["dispatch"])


@router.get("", response_model=Page[DispatchOrderOut])
async def list_dispatch(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await svc.list_orders(db, actor, status=status, page=page, page_size=page_size)
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("/requests", response_model=DispatchOrderOut, status_code=201)
async def create_request(
    body: DispatchRequestIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_REQUEST)),
    db: AsyncSession = Depends(get_db),
):
    """A franchisee requests stock from the HO warehouse."""
    return await svc.create_request(db, actor, body)


@router.post("", response_model=DispatchOrderOut, status_code=201)
async def create_direct(
    body: DispatchDirectIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    """Warehouse ships stock to a franchisee with no prior request."""
    return await svc.create_direct(db, actor, body)


def _briefs(rows):
    return [
        WorkloadBrief(id=u.id, full_name=u.full_name, role=u.role, workload=n)
        for u, n in rows
    ]


# Declared before /{dispatch_id} so "warehouse-executives" isn't parsed as an id.
@router.get("/warehouse-executives", response_model=list[WorkloadBrief])
async def list_warehouse_executives(
    actor: User = Depends(require_perm(Perm.DISPATCH_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return _briefs(await svc.list_warehouse_executives(db))


@router.get("/{dispatch_id}", response_model=DispatchOrderOut)
async def get_dispatch(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_order(db, actor, dispatch_id)


# ---- Executive assignment (warehouse ships, franchise receives) ----
@router.post("/{dispatch_id}/assign-executive", response_model=DispatchOrderOut)
async def assign_dispatch_executive(
    dispatch_id: uuid.UUID,
    body: DispatchAssignExecutive,
    actor: User = Depends(require_perm(Perm.DISPATCH_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.assign_dispatch_executive(db, actor, dispatch_id, body.executive_id)


@router.get("/{dispatch_id}/franchise-executives", response_model=list[WorkloadBrief])
async def list_franchise_executives(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_RECEIVE)),
    db: AsyncSession = Depends(get_db),
):
    return _briefs(await svc.list_franchise_executives(db, actor, dispatch_id))


@router.post("/{dispatch_id}/assign-receive-executive", response_model=DispatchOrderOut)
async def assign_receive_executive(
    dispatch_id: uuid.UUID,
    body: DispatchAssignExecutive,
    actor: User = Depends(require_perm(Perm.DISPATCH_RECEIVE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.assign_receive_executive(db, actor, dispatch_id, body.executive_id)


@router.get("/{dispatch_id}/items", response_model=list[DispatchItemOut])
async def dispatch_items(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    await svc.get_order(db, actor, dispatch_id)  # access check
    return await svc.list_items(db, dispatch_id)


@router.post("/{dispatch_id}/fulfill", response_model=DispatchOrderOut)
async def fulfill_dispatch(
    dispatch_id: uuid.UUID,
    body: DispatchFulfillIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.fulfill(db, actor, dispatch_id, body)


# ---- Per-unit serial sheet + lock (product/serial selection, mirrors orders) ----
@router.get("/{dispatch_id}/serials", response_model=DispatchSerialSheetOut)
async def get_dispatch_serials(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_serial_sheet(db, actor, dispatch_id)


@router.put("/{dispatch_id}/serials", response_model=DispatchSerialSheetOut)
async def set_dispatch_serials(
    dispatch_id: uuid.UUID,
    body: DispatchSerialsIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.set_serials(db, actor, dispatch_id, body)


@router.patch("/{dispatch_id}", response_model=DispatchOrderOut)
async def update_dispatch(
    dispatch_id: uuid.UUID,
    body: DispatchUpdateIn,
    # The requesting franchise amends its own request; the warehouse may also
    # correct one. Either way, only while it is still awaiting approval.
    actor: User = Depends(
        require_any_perm(Perm.DISPATCH_REQUEST, Perm.DISPATCH_MANAGE)
    ),
    db: AsyncSession = Depends(get_db),
):
    return await svc.update_request(db, actor, dispatch_id, body)


@router.post("/{dispatch_id}/cancel", response_model=DispatchOrderOut)
async def cancel_dispatch(
    dispatch_id: uuid.UUID,
    actor: User = Depends(
        require_any_perm(Perm.DISPATCH_REQUEST, Perm.DISPATCH_MANAGE)
    ),
    db: AsyncSession = Depends(get_db),
):
    return await svc.cancel(db, actor, dispatch_id)


@router.post("/{dispatch_id}/dispatch", response_model=DispatchOrderOut)
async def dispatch_it(
    dispatch_id: uuid.UUID,
    body: DispatchShipIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.mark_dispatched(db, actor, dispatch_id, body)


@router.post("/{dispatch_id}/receive", response_model=DispatchOrderOut)
async def receive_dispatch(
    dispatch_id: uuid.UUID,
    body: DispatchReceiveIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_RECEIVE)),
    db: AsyncSession = Depends(get_db),
):
    """Franchisee-only: confirm receipt → units land in the franchisee's inventory."""
    return await svc.mark_received(db, actor, dispatch_id, body)


# ---- Media (cargo/POD photos + receiver signature) ----
@router.get("/{dispatch_id}/media", response_model=list[DispatchMediaOut])
async def list_media(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_media(db, actor, dispatch_id)


@router.post("/{dispatch_id}/media", response_model=DispatchMediaOut, status_code=201)
async def add_media(
    dispatch_id: uuid.UUID,
    body: DispatchMediaIn,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    # Both the warehouse (cargo) and the franchisee (POD/signature) upload evidence.
    return await svc.add_media(db, actor, dispatch_id, body)


@router.get("/{dispatch_id}/media/{media_id}")
async def get_media(
    dispatch_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    raw, content_type = await svc.get_media(db, actor, dispatch_id, media_id)
    return Response(content=raw, media_type=content_type,
                    headers={"X-Content-Type-Options": "nosniff"})


# ---- PDF + public link ----
@router.get("/{dispatch_id}/pdf")
async def dispatch_pdf(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    do = await svc.get_order(db, actor, dispatch_id)
    from app.models.franchise import Franchise
    from app.services.dispatch_pdf import render_dispatch_note_pdf

    franchise = await db.get(Franchise, do.franchise_id)
    pdf = render_dispatch_note_pdf(do, franchise)
    return Response(
        content=pdf, media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{do.dispatch_number}.pdf"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.post("/{dispatch_id}/link", response_model=LinkOut)
async def dispatch_link(
    dispatch_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.DISPATCH_READ)),
    db: AsyncSession = Depends(get_db),
):
    do = await svc.get_order(db, actor, dispatch_id)
    tok = await document_service.mint(db, DocumentType.DISPATCH_NOTE.value, do.id)
    return LinkOut(url=document_service.public_url(tok.token))
