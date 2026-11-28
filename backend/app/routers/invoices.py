from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.models.document_token import DocumentType
from app.schemas.common import Page
from app.schemas.document import LinkOut
from app.schemas.invoice import InvoiceCreate, InvoiceOut, InvoiceStatusUpdate
from app.schemas.notification import ShareRequest, ShareResult
from app.services import document_service, invoice_service as svc
from app.services.notification import share_service

router = APIRouter(prefix="/invoices", tags=["invoices"])


@router.get("", response_model=Page[InvoiceOut])
async def list_invoices(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    order_id: uuid.UUID | None = None,
    status: str | None = None,
    customer_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.INVOICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await svc.list_invoices(
        db, actor, page=page, page_size=page_size, order_id=order_id,
        status=status, customer_id=customer_id,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=InvoiceOut, status_code=201)
async def create_invoice(
    body: InvoiceCreate,
    actor: User = Depends(require_perm(Perm.INVOICE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.generate_from_order(db, actor, body)


@router.get("/{invoice_id}", response_model=InvoiceOut)
async def get_invoice(
    invoice_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INVOICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_invoice(db, actor, invoice_id)


@router.patch("/{invoice_id}", response_model=InvoiceOut)
async def update_invoice(
    invoice_id: uuid.UUID,
    body: InvoiceStatusUpdate,
    actor: User = Depends(require_perm(Perm.INVOICE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.update_status(db, actor, invoice_id, body.status)


# The GST invoice PDF — the codebase's first binary response (no response_model).
@router.get("/{invoice_id}/pdf")
async def invoice_pdf(
    invoice_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INVOICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    pdf_bytes, number = await svc.render_pdf(db, actor, invoice_id)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'inline; filename="{number}.pdf"'},
    )


@router.post("/{invoice_id}/link", response_model=LinkOut)
async def invoice_link(
    invoice_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INVOICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Mint (or reuse) a public shareable link to the invoice PDF."""
    invoice = await svc.get_invoice(db, actor, invoice_id)
    tok = await document_service.mint(db, DocumentType.INVOICE.value, invoice.id)
    return LinkOut(url=document_service.public_url(tok.token))


@router.post("/{invoice_id}/share", response_model=ShareResult)
async def invoice_share(
    invoice_id: uuid.UUID,
    body: ShareRequest,
    actor: User = Depends(require_perm(Perm.INVOICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Send the invoice to the customer via WhatsApp / email."""
    invoice = await svc.get_invoice(db, actor, invoice_id)
    results = await share_service.share_document(
        db, doc_type=DocumentType.INVOICE.value, ref_id=invoice.id, channels=body.channels
    )
    return ShareResult(results=results)
