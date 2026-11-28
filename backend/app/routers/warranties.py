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
from app.schemas.warranty import (
    WarrantyCustomerExtensionIn,
    WarrantyExtend,
    WarrantyExtensionDecisionIn,
    WarrantyExtensionRequestOut,
    WarrantyOut,
    WarrantyUpdate,
)
from app.schemas.notification import ShareRequest, ShareResult
from app.services import document_service, warranty_service
from app.services.notification import share_service

router = APIRouter(prefix="/warranties", tags=["warranties"])


# --- Extended-warranty approval queue (finance primary + HO) ---
# Declared before /{warranty_id} so "extensions" isn't parsed as a warranty id.
@router.get("/extensions", response_model=list[WarrantyExtensionRequestOut])
async def list_extension_requests(
    status: str | None = None,
    actor: User = Depends(require_perm(Perm.WARRANTY_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.list_extension_requests(db, actor, status=status)


@router.post("/extensions/customer", response_model=WarrantyExtensionRequestOut, status_code=201)
async def create_customer_extension_request(
    body: WarrantyCustomerExtensionIn,
    # Customer support or sales sell extended warranty against a customer's products.
    actor: User = Depends(require_perm(Perm.WARRANTY_EXT_SELL)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.create_customer_extension_request(
        db, actor, customer_id=body.customer_id, lines=body.lines, note=body.note
    )


@router.post("/extensions/{request_id}/decision", response_model=WarrantyExtensionRequestOut)
async def decide_extension_request(
    request_id: uuid.UUID,
    body: WarrantyExtensionDecisionIn,
    actor: User = Depends(require_perm(Perm.WARRANTY_APPROVE)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.decide_extension_request(
        db, actor, request_id, approve=body.approve, amount=body.amount, note=body.note
    )


@router.get("", response_model=Page[WarrantyOut])
async def list_warranties(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    customer_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await warranty_service.list_warranties(
        db, actor, page=page, page_size=page_size, customer_id=customer_id
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.get("/{warranty_id}", response_model=WarrantyOut)
async def get_warranty(
    warranty_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.get_warranty(db, actor, warranty_id)


@router.patch("/{warranty_id}", response_model=WarrantyOut)
async def classify_warranty(
    warranty_id: uuid.UUID,
    body: WarrantyUpdate,
    actor: User = Depends(require_perm(Perm.WARRANTY_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.set_coverage(db, actor, warranty_id, body.coverage_type)


@router.post("/{warranty_id}/extend", response_model=WarrantyOut)
async def extend_warranty(
    warranty_id: uuid.UUID,
    body: WarrantyExtend,
    actor: User = Depends(require_perm(Perm.WARRANTY_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.extend_warranty(
        db, actor, warranty_id, body.additional_months
    )


@router.get("/{warranty_id}/certificate")
async def warranty_certificate(
    warranty_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    pdf_bytes, number = await warranty_service.render_certificate(db, actor, warranty_id)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'inline; filename="warranty-{number}.pdf"'},
    )


@router.post("/{warranty_id}/certificate/link", response_model=LinkOut)
async def warranty_certificate_link(
    warranty_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    w = await warranty_service.get_warranty(db, actor, warranty_id)
    tok = await document_service.mint(db, DocumentType.WARRANTY_CERTIFICATE.value, w.id)
    return LinkOut(url=document_service.public_url(tok.token))


@router.post("/{warranty_id}/certificate/share", response_model=ShareResult)
async def warranty_certificate_share(
    warranty_id: uuid.UUID,
    body: ShareRequest,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Send the warranty certificate to the customer via WhatsApp / email."""
    w = await warranty_service.get_warranty(db, actor, warranty_id)
    results = await share_service.share_document(
        db, doc_type=DocumentType.WARRANTY_CERTIFICATE.value, ref_id=w.id, channels=body.channels
    )
    return ShareResult(results=results)
