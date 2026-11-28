"""Public document links: mint an unguessable, revocable token for a customer-facing
PDF (quotation / invoice / delivery receipt) and re-render it on demand for the
unauthenticated GET /d/{token} route."""

from __future__ import annotations

import re
import secrets
import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import NotFoundError
from app.models.document_token import DocumentToken, DocumentType


def public_url(token: str) -> str:
    return f"{settings.api_url}/d/{token}"


def _safe_filename(value: object) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", str(value)).strip("._")
    return cleaned[:120] or "document"


async def mint(db: AsyncSession, doc_type: str, ref_id: uuid.UUID) -> DocumentToken:
    """Return the existing unexpired token for (doc_type, ref_id) or create a new one."""
    now = datetime.now(UTC)
    existing = await db.scalar(
        select(DocumentToken).where(
            DocumentToken.doc_type == doc_type,
            DocumentToken.ref_id == ref_id,
            DocumentToken.is_active.is_(True),
            DocumentToken.expires_at > now,
        )
    )
    if existing is not None:
        return existing
    tok = DocumentToken(
        token=secrets.token_urlsafe(24),
        doc_type=doc_type,
        ref_id=ref_id,
        expires_at=now + timedelta(days=settings.DOCUMENT_LINK_TTL_DAYS),
        is_active=True,
    )
    db.add(tok)
    await db.commit()
    await db.refresh(tok)
    return tok


async def resolve(db: AsyncSession, token: str) -> DocumentToken | None:
    return await db.scalar(
        select(DocumentToken).where(
            DocumentToken.token == token,
            DocumentToken.is_active.is_(True),
            DocumentToken.expires_at > datetime.now(UTC),
        )
    )


async def revoke(db: AsyncSession, token: str) -> None:
    doc = await resolve(db, token)
    if doc is None:
        raise NotFoundError("Document link not found or already revoked")
    doc.is_active = False
    await db.commit()


async def render(db: AsyncSession, token: str) -> tuple[bytes, str]:
    """Re-render the referenced document to (pdf_bytes, filename). Unauthenticated —
    the token itself is the capability, so NO franchise scoping is applied."""
    from app.models.franchise import Franchise

    doc = await resolve(db, token)
    if doc is None:
        raise NotFoundError("Document link not found or revoked")

    if doc.doc_type == DocumentType.QUOTATION.value:
        from app.models.quotation import Quotation
        from app.services.quotation_pdf import render_quotation_pdf

        quote = await db.get(Quotation, doc.ref_id)
        if quote is None:
            raise NotFoundError("Quotation not found")
        seller = await db.get(Franchise, quote.franchise_id)
        return render_quotation_pdf(quote, seller), f"{_safe_filename(quote.quote_number)}.pdf"

    if doc.doc_type == DocumentType.INVOICE.value:
        from app.models.invoice import Invoice
        from app.services.invoice_service import render_invoice_pdf

        invoice = await db.get(Invoice, doc.ref_id)
        if invoice is None:
            raise NotFoundError("Invoice not found")
        seller = await db.get(Franchise, invoice.franchise_id)
        return render_invoice_pdf(invoice, seller), f"{_safe_filename(invoice.invoice_number)}.pdf"

    if doc.doc_type == DocumentType.DELIVERY_RECEIPT.value:
        from app.models.order import Order
        from app.services.delivery_pdf import render_delivery_receipt_pdf

        order = await db.get(Order, doc.ref_id)
        if order is None:
            raise NotFoundError("Order not found")
        seller = await db.get(Franchise, order.franchise_id)
        name = f"{_safe_filename(order.order_number)}-delivery.pdf"
        return render_delivery_receipt_pdf(order, seller), name

    if doc.doc_type == DocumentType.PURCHASE_ORDER.value:
        from app.models.purchase_order import PurchaseOrder
        from app.services.purchase_order_pdf import render_purchase_order_pdf

        po = await db.get(PurchaseOrder, doc.ref_id)
        if po is None:
            raise NotFoundError("Purchase order not found")
        buyer = await db.get(Franchise, po.franchise_id) if po.franchise_id else None
        return render_purchase_order_pdf(po, buyer), f"{_safe_filename(po.po_number)}.pdf"

    if doc.doc_type == DocumentType.DISPATCH_NOTE.value:
        from app.models.dispatch_order import DispatchOrder
        from app.services.dispatch_pdf import render_dispatch_note_pdf

        dispatch = await db.get(DispatchOrder, doc.ref_id)
        if dispatch is None:
            raise NotFoundError("Dispatch order not found")
        seller = await db.get(Franchise, dispatch.franchise_id)
        name = f"{_safe_filename(dispatch.dispatch_number)}.pdf"
        return render_dispatch_note_pdf(dispatch, seller), name

    if doc.doc_type == DocumentType.WARRANTY_CERTIFICATE.value:
        from app.models.customer import Customer
        from app.models.warranty import Warranty
        from app.services.warranty_service import render_warranty_pdf

        w = await db.get(Warranty, doc.ref_id)
        if w is None:
            raise NotFoundError("Warranty not found")
        seller = await db.get(Franchise, w.franchise_id)
        customer = await db.get(Customer, w.customer_id)
        number = w.ups4me_serial or str(w.id)[:8].upper()
        return render_warranty_pdf(w, seller, customer), f"{_safe_filename(number)}-warranty.pdf"

    if doc.doc_type == DocumentType.SERVICE_SUMMARY.value:
        from app.models.service_request import ServiceRequest
        from app.services.service_summary_pdf import render_service_summary_pdf

        sr = await db.get(ServiceRequest, doc.ref_id)
        if sr is None:
            raise NotFoundError("Service request not found")
        seller = await db.get(Franchise, sr.franchise_id)
        name = f"{_safe_filename(sr.service_number)}-service.pdf"
        return await render_service_summary_pdf(db, sr, seller), name

    raise NotFoundError("Unknown document type")
