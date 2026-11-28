from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from fastapi.responses import Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.document import LinkOut
from app.schemas.quotation import (
    QuotationConvertIn,
    QuotationCreate,
    QuotationOut,
    QuotationTransition,
    QuotationUpdate,
)
from app.models.document_token import DocumentType
from app.models.quotation import QuotationStatus
from app.core.exceptions import ConflictError
from app.models.order import OrderType
from app.schemas.order import OrderOut
from app.schemas.notification import ShareRequest, ShareResult
from app.services import document_service, order_service, quotation_service
from app.services.notification import share_service

router = APIRouter(prefix="/quotations", tags=["quotations"])


@router.get("", response_model=Page[QuotationOut])
async def list_quotations(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    search: str | None = None,
    lead_id: uuid.UUID | None = None,
    current_only: bool = False,
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await quotation_service.list_quotations(
        db, actor, page=page, page_size=page_size, status=status, search=search,
        lead_id=lead_id, current_only=current_only,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=QuotationOut, status_code=201)
async def create_quotation(
    body: QuotationCreate,
    actor: User = Depends(require_perm(Perm.QUOTE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await quotation_service.create_quotation(db, actor, body)


# Declared before /{quote_id} so "stock" isn't parsed as a quote id.
@router.get("/stock", response_model=dict[str, int])
async def quote_stock(
    franchise_id: uuid.UUID,
    product_ids: list[uuid.UUID] | None = Query(default=None),
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Live per-franchise stock keyed by product_id (spec Note 02). Display-only."""
    m = await quotation_service.stock_map(db, actor, franchise_id, product_ids)
    return {str(k): v for k, v in m.items()}


@router.get("/{quote_id}", response_model=QuotationOut)
async def get_quotation(
    quote_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await quotation_service.get_quotation(db, actor, quote_id)


@router.get("/{quote_id}/revisions", response_model=list[QuotationOut])
async def list_revisions(
    quote_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Every revision in the quote's chain, newest first."""
    return await quotation_service.list_revisions(db, actor, quote_id)


@router.get("/{quote_id}/pdf")
async def quotation_pdf(
    quote_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    quote, pdf = await quotation_service.render_pdf(db, actor, quote_id)
    return Response(
        content=pdf,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{quote.quote_number}.pdf"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.post("/{quote_id}/link", response_model=LinkOut)
async def quotation_link(
    quote_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Mint (or reuse) a public shareable link to the quotation PDF — only once the
    quotation is approved and shareable with the customer."""
    quote = await quotation_service.get_quotation(db, actor, quote_id)
    if QuotationStatus(quote.status) not in (
        QuotationStatus.APPROVED,
        QuotationStatus.SENT,
        QuotationStatus.CONVERTED,
    ):
        raise ConflictError("Only an approved quotation can be shared")
    tok = await document_service.mint(db, DocumentType.QUOTATION.value, quote.id)
    return LinkOut(url=document_service.public_url(tok.token))


@router.post("/{quote_id}/share", response_model=ShareResult)
async def quotation_share(
    quote_id: uuid.UUID,
    body: ShareRequest,
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Send the quotation to the customer via WhatsApp / email."""
    quote = await quotation_service.get_quotation(db, actor, quote_id)
    if QuotationStatus(quote.status) not in (
        QuotationStatus.APPROVED, QuotationStatus.SENT, QuotationStatus.CONVERTED,
    ):
        raise ConflictError("Only an approved quotation can be shared")
    results = await share_service.share_document(
        db, doc_type=DocumentType.QUOTATION.value, ref_id=quote.id, channels=body.channels
    )
    return ShareResult(results=results)


@router.patch("/{quote_id}", response_model=QuotationOut)
async def update_quotation(
    quote_id: uuid.UUID,
    body: QuotationUpdate,
    actor: User = Depends(require_perm(Perm.QUOTE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    """Amend the current revision → creates a new revision (rev N+1)."""
    return await quotation_service.update_quotation(db, actor, quote_id, body)


@router.post("/{quote_id}/revert", response_model=QuotationOut)
async def revert_quotation(
    quote_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.QUOTE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    """Clone this (older) revision as a new current revision."""
    return await quotation_service.revert_to(db, actor, quote_id)


@router.post("/{quote_id}/transition", response_model=QuotationOut)
async def transition_quotation(
    quote_id: uuid.UUID,
    body: QuotationTransition,
    # Gated at read; the service enforces manage vs approve per the target status.
    actor: User = Depends(require_perm(Perm.QUOTE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await quotation_service.transition(db, actor, quote_id, body.status)


@router.post("/{quote_id}/convert", response_model=OrderOut)
async def convert_quotation(
    quote_id: uuid.UUID,
    order_type: OrderType = OrderType.CASH,  # legacy query fallback
    body: QuotationConvertIn | None = None,
    # Same gate as raising a quote — lets sales/support create an order directly
    # from an existing customer's approved quote (no lead needed).
    actor: User = Depends(require_perm(Perm.QUOTE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    ot = body.order_type if body else order_type
    delivery = body.delivery_address if body else None
    return await order_service.create_from_quote(
        db, actor, quote_id, ot, delivery_address=delivery
    )
