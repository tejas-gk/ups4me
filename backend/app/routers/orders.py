from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from fastapi.responses import Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_any_perm, require_perm
from app.models.document_token import DocumentType
from app.models.user import User
from app.schemas.common import Page
from app.schemas.document import LinkOut
from app.schemas.order import (
    OrderAssignLogisticsIn,
    OrderAssignServiceManager,
    OrderCreateFromQuote,
    OrderDeliverConfirmIn,
    OrderDeliveryIn,
    OrderEscalateIn,
    OrderMediaIn,
    OrderMediaOut,
    OrderOut,
    OrderPaymentIn,
    OrderPaymentOut,
    OrderPaymentStatusIn,
    OrderScheduleInstall,
    OrderSerialSheetOut,
    OrderSerialsIn,
    OrderStatusUpdate,
    WorkloadBrief,
)
from app.schemas.notification import ShareRequest, ShareResult
from app.services import document_service, order_service
from app.services.notification import share_service

router = APIRouter(prefix="/orders", tags=["orders"])


@router.get("", response_model=Page[OrderOut])
async def list_orders(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    payment_status: str | None = None,
    search: str | None = None,
    customer_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await order_service.list_orders(
        db, actor, page=page, page_size=page_size,
        payment_status=payment_status, search=search, customer_id=customer_id,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=OrderOut, status_code=201)
async def create_order(
    body: OrderCreateFromQuote,
    actor: User = Depends(require_perm(Perm.ORDER_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.create_from_quote(db, actor, body.quotation_id, body.order_type)


@router.get("/{order_id}", response_model=OrderOut)
async def get_order(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.get_order_detail(db, actor, order_id)


@router.patch("/{order_id}", response_model=OrderOut)
async def update_order(
    order_id: uuid.UUID,
    body: OrderStatusUpdate,
    actor: User = Depends(require_perm(Perm.ORDER_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.update_status(db, actor, order_id, body)


@router.post("/{order_id}/schedule-installation", response_model=OrderOut)
async def schedule_installation(
    order_id: uuid.UUID,
    body: OrderScheduleInstall,
    actor: User = Depends(require_perm(Perm.INSTALL_SCHEDULE)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.schedule_installation(db, actor, order_id, body)


def _to_workload_briefs(rows) -> list[WorkloadBrief]:
    return [
        WorkloadBrief(id=u.id, full_name=u.full_name, role=u.role, workload=n)
        for u, n in rows
    ]


# ---- Service-manager assignment (post-conversion hand-off) ----
@router.get("/{order_id}/service-managers", response_model=list[WorkloadBrief])
async def list_service_managers(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return _to_workload_briefs(
        await order_service.list_service_managers(db, actor, order_id)
    )


@router.post("/{order_id}/assign-service-manager", response_model=OrderOut)
async def assign_service_manager(
    order_id: uuid.UUID,
    body: OrderAssignServiceManager,
    actor: User = Depends(require_perm(Perm.ORDER_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.assign_service_manager(
        db, actor, order_id, body.service_manager_id
    )


# ---- Logistics-executive assignment (delivery hand-off) ----
@router.get("/{order_id}/logistics-executives", response_model=list[WorkloadBrief])
async def list_logistics_executives(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return _to_workload_briefs(
        await order_service.list_logistics_executives(db, actor, order_id)
    )


@router.post("/{order_id}/assign-logistics-executive", response_model=OrderOut)
async def assign_logistics_executive(
    order_id: uuid.UUID,
    body: OrderAssignLogisticsIn,
    actor: User = Depends(require_perm(Perm.ORDER_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.assign_logistics_executive(
        db, actor, order_id, body.logistics_executive_id
    )


# ---- Escalation (customer support flags an in-process order) ----
@router.post("/{order_id}/escalate", response_model=OrderOut)
async def escalate_order(
    order_id: uuid.UUID,
    body: OrderEscalateIn,
    actor: User = Depends(require_perm(Perm.ORDER_ESCALATE)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.escalate_order(db, actor, order_id, body.note)


@router.post("/{order_id}/resolve-escalation", response_model=OrderOut)
async def resolve_escalation(
    order_id: uuid.UUID,
    # The handler picks it up — order managers clear it.
    actor: User = Depends(require_perm(Perm.ORDER_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.resolve_escalation(db, actor, order_id)


# ---- Technician picker (search + workload + auto-assign) ----
@router.get("/{order_id}/technicians", response_model=list[WorkloadBrief])
async def list_technicians(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_SCHEDULE)),
    db: AsyncSession = Depends(get_db),
):
    return _to_workload_briefs(
        await order_service.list_technicians(db, actor, order_id)
    )


# ---- Serial numbers → invoice (SOW §6) ----
@router.get("/{order_id}/serials", response_model=OrderSerialSheetOut)
async def get_serials(
    order_id: uuid.UUID,
    # Read-only: any order viewer (incl. customer support) may see the serial sheet
    # and lock/invoiced state. Editing (PUT below) still requires ORDER_SERIALIZE.
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.get_serial_sheet(db, actor, order_id)


@router.put("/{order_id}/serials", response_model=OrderSerialSheetOut)
async def set_serials(
    order_id: uuid.UUID,
    body: OrderSerialsIn,
    actor: User = Depends(require_perm(Perm.ORDER_SERIALIZE)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.set_serials(db, actor, order_id, body)


# ---- Payments (SOW §6) ----
@router.get("/{order_id}/payments", response_model=list[OrderPaymentOut])
async def list_payments(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.list_payments(db, actor, order_id)


@router.post("/{order_id}/payments", response_model=OrderOut, status_code=201)
async def record_payment(
    order_id: uuid.UUID,
    body: OrderPaymentIn,
    # Finance owns the payments block; HO exec + the assigned service manager also
    # hold ORDER_PAYMENT. Delivery/dispatch below stay ORDER_MANAGE.
    actor: User = Depends(require_perm(Perm.ORDER_PAYMENT)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.record_payment(db, actor, order_id, body)


@router.post("/{order_id}/payment-status", response_model=OrderOut)
async def set_payment_status(
    order_id: uuid.UUID,
    body: OrderPaymentStatusIn,
    actor: User = Depends(require_perm(Perm.ORDER_PAYMENT)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.set_payment_status(db, actor, order_id, body.payment_status)


# ---- Delivery (SOW §6) ----
@router.post("/{order_id}/delivery", response_model=OrderOut)
async def set_delivery(
    order_id: uuid.UUID,
    body: OrderDeliveryIn,
    actor: User = Depends(require_any_perm(Perm.ORDER_MANAGE, Perm.ORDER_DELIVER)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.set_delivery(db, actor, order_id, body)


@router.post("/{order_id}/dispatch", response_model=OrderOut)
async def mark_dispatched(
    order_id: uuid.UUID,
    actor: User = Depends(require_any_perm(Perm.ORDER_MANAGE, Perm.ORDER_DELIVER)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.mark_dispatched(db, actor, order_id)


@router.post("/{order_id}/deliver", response_model=OrderOut)
async def mark_delivered(
    order_id: uuid.UUID,
    body: OrderDeliverConfirmIn,
    actor: User = Depends(require_any_perm(Perm.ORDER_MANAGE, Perm.ORDER_DELIVER)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.mark_delivered(db, actor, order_id, body)


# ---- Delivery media (photos + signature) ----
@router.get("/{order_id}/media", response_model=list[OrderMediaOut])
async def list_media(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.list_media(db, actor, order_id)


@router.post("/{order_id}/media", response_model=OrderMediaOut, status_code=201)
async def add_media(
    order_id: uuid.UUID,
    body: OrderMediaIn,
    # Delivery evidence — order managers or the assigned logistics executive.
    actor: User = Depends(require_any_perm(Perm.ORDER_MANAGE, Perm.ORDER_DELIVER)),
    db: AsyncSession = Depends(get_db),
):
    return await order_service.add_media(db, actor, order_id, body)


@router.get("/{order_id}/media/{media_id}")
async def get_media(
    order_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    raw, content_type = await order_service.get_media(db, actor, order_id, media_id)
    return Response(
        content=raw,
        media_type=content_type,
        headers={"X-Content-Type-Options": "nosniff"},
    )


# ---- Delivery receipt PDF + public link ----
@router.get("/{order_id}/delivery-receipt/pdf")
async def delivery_receipt_pdf(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    order, pdf = await order_service.render_delivery_receipt(db, actor, order_id)
    return Response(
        content=pdf,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{order.order_number}-delivery.pdf"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.post("/{order_id}/delivery-receipt/link", response_model=LinkOut)
async def delivery_receipt_link(
    order_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    order = await order_service.get_order(db, actor, order_id)
    if not order.delivery_type:
        from app.core.exceptions import ConflictError

        raise ConflictError("Set the delivery details before generating a receipt link")
    tok = await document_service.mint(db, DocumentType.DELIVERY_RECEIPT.value, order.id)
    return LinkOut(url=document_service.public_url(tok.token))


@router.post("/{order_id}/delivery-receipt/share", response_model=ShareResult)
async def delivery_receipt_share(
    order_id: uuid.UUID,
    body: ShareRequest,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Send the delivery receipt to the customer via WhatsApp / email."""
    order = await order_service.get_order(db, actor, order_id)
    if not order.delivery_type:
        from app.core.exceptions import ConflictError

        raise ConflictError("Set the delivery details before sharing a receipt")
    results = await share_service.share_document(
        db, doc_type=DocumentType.DELIVERY_RECEIPT.value, ref_id=order.id, channels=body.channels
    )
    return ShareResult(results=results)
