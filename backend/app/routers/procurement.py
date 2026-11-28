from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_any_perm, require_perm
from app.models.document_token import DocumentType
from app.models.purchase_order import PurchaseOrderStatus
from app.models.user import User
from app.schemas.common import Page
from app.schemas.document import LinkOut
from app.schemas.order import WorkloadBrief
from app.schemas.purchase_order import (
    POAssignExecutive,
    POMediaIn,
    POMediaOut,
    POObtainIn,
    PurchaseOrderCreate,
    PurchaseOrderOrder,
    PurchaseOrderUpdate,
    PurchaseOrderOut,
)
from app.services import document_service, procurement_service as svc

router = APIRouter(prefix="/procurement", tags=["procurement"])


@router.get("", response_model=Page[PurchaseOrderOut])
async def list_purchase_orders(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await svc.list_orders(db, actor, page=page, page_size=page_size, status=status)
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=PurchaseOrderOut, status_code=201)
async def create_purchase_order(
    body: PurchaseOrderCreate,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_RAISE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.create_order(db, actor, body)


# Declared before /{po_id} so "warehouse-executives" isn't parsed as a PO id.
@router.get("/warehouse-executives", response_model=list[WorkloadBrief])
async def list_warehouse_executives(
    actor: User = Depends(require_perm(Perm.PROCUREMENT_FULFILL)),
    db: AsyncSession = Depends(get_db),
):
    rows = await svc.list_warehouse_executives(db)
    return [
        WorkloadBrief(id=u.id, full_name=u.full_name, role=u.role, workload=n)
        for u, n in rows
    ]


@router.get("/{po_id}", response_model=PurchaseOrderOut)
async def get_purchase_order(
    po_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_order(db, actor, po_id)


@router.post("/{po_id}/approve", response_model=PurchaseOrderOut)
async def approve_po(
    po_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.transition(db, actor, po_id, PurchaseOrderStatus.APPROVED)


@router.post("/{po_id}/reject", response_model=PurchaseOrderOut)
async def reject_po(
    po_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.transition(db, actor, po_id, PurchaseOrderStatus.REJECTED)


@router.post("/{po_id}/order", response_model=PurchaseOrderOut)
async def order_po(
    po_id: uuid.UUID,
    body: PurchaseOrderOrder,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_FULFILL)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.order_po(db, actor, po_id, body.vendor_id, body.expected_delivery_on)


# ---- Assign a warehouse executive to obtain (manager) ----
@router.post("/{po_id}/assign-executive", response_model=PurchaseOrderOut)
async def assign_obtain_executive(
    po_id: uuid.UUID,
    body: POAssignExecutive,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_FULFILL)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.assign_obtain_executive(db, actor, po_id, body.executive_id)


@router.post("/{po_id}/obtain", response_model=PurchaseOrderOut)
async def obtain_po(
    po_id: uuid.UUID,
    body: POObtainIn,
    # The assigned warehouse executive obtains the stock (auto "Accepted by").
    actor: User = Depends(require_perm(Perm.PROCUREMENT_OBTAIN)),
    db: AsyncSession = Depends(get_db),
):
    """Receive an ordered PO into inventory, whole or per line in several goes:
    ``lines=[{line_id, quantity, units:[{ups4me_serial, vendor_serial}]}]`` (omit
    ``lines`` to receive everything remaining). Label/product photos + receiver
    signature (uploaded via /media first) must exist → inventory items."""
    return await svc.obtain_order(db, actor, po_id, body)


@router.patch("/{po_id}", response_model=PurchaseOrderOut)
async def update_po(
    po_id: uuid.UUID,
    body: PurchaseOrderUpdate,
    # The raiser amends their own PO; only possible while awaiting approval.
    actor: User = Depends(
        require_any_perm(Perm.PROCUREMENT_RAISE, Perm.PROCUREMENT_APPROVE)
    ),
    db: AsyncSession = Depends(get_db),
):
    return await svc.update_order(db, actor, po_id, body)


@router.post("/{po_id}/cancel", response_model=PurchaseOrderOut)
async def cancel_po(
    po_id: uuid.UUID,
    actor: User = Depends(
        require_any_perm(Perm.PROCUREMENT_RAISE, Perm.PROCUREMENT_APPROVE)
    ),
    db: AsyncSession = Depends(get_db),
):
    return await svc.transition(db, actor, po_id, PurchaseOrderStatus.CANCELLED)


# ---- Obtain-evidence media (label/product photos + receiver signature) ----
@router.get("/{po_id}/media", response_model=list[POMediaOut])
async def list_po_media(
    po_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_media(db, actor, po_id)


@router.post("/{po_id}/media", response_model=POMediaOut, status_code=201)
async def add_po_media(
    po_id: uuid.UUID,
    body: POMediaIn,
    # Obtain evidence is uploaded by the assigned warehouse executive.
    actor: User = Depends(require_perm(Perm.PROCUREMENT_OBTAIN)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.add_media(db, actor, po_id, body)


@router.get("/{po_id}/media/{media_id}")
async def get_po_media(
    po_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_READ)),
    db: AsyncSession = Depends(get_db),
):
    raw, content_type = await svc.get_media(db, actor, po_id, media_id)
    return Response(content=raw, media_type=content_type,
                    headers={"X-Content-Type-Options": "nosniff"})


# ---- PO PDF + public link ----
@router.get("/{po_id}/pdf")
async def purchase_order_pdf(
    po_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_READ)),
    db: AsyncSession = Depends(get_db),
):
    po = await svc.get_order(db, actor, po_id)
    from app.models.franchise import Franchise
    from app.services.purchase_order_pdf import render_purchase_order_pdf

    buyer = await db.get(Franchise, po.franchise_id) if po.franchise_id else None
    pdf = render_purchase_order_pdf(po, buyer)
    return Response(
        content=pdf, media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{po.po_number}.pdf"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.post("/{po_id}/link", response_model=LinkOut)
async def purchase_order_link(
    po_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.PROCUREMENT_READ)),
    db: AsyncSession = Depends(get_db),
):
    po = await svc.get_order(db, actor, po_id)
    tok = await document_service.mint(db, DocumentType.PURCHASE_ORDER.value, po.id)
    return LinkOut(url=document_service.public_url(tok.token))
