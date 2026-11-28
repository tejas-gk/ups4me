"""Share a document with the CUSTOMER on demand (staff clicks Share).

Sends synchronously (renders the PDF + calls Meta/SMTP inline) so the UI gets an
immediate per-channel success/failure. Reuses the document token + the customer's
share.* message templates. WhatsApp = approved template (link as a body param);
Email = HTML body + the document PDF attached.
"""
from __future__ import annotations

import uuid

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFoundError, ValidationError
from app.core.logging import get_logger
from app.models.customer import Customer
from app.models.invoice import Invoice
from app.models.lead import Lead
from app.models.order import Order
from app.models.quotation import Quotation
from app.models.service_request import ServiceRequest
from app.models.warranty import Warranty
from app.services import document_service
from app.services.notification import customer_contact, templates
from app.services.notification.connectors import email as email_connector
from app.services.notification.connectors import whatsapp as whatsapp_connector
from app.services.notification.events import Event

log = get_logger(__name__)

# doc_type (DocumentType value) → the share.* event whose templates drive the message.
DOC_EVENT = {
    "invoice": Event.SHARE_INVOICE,
    "quotation": Event.SHARE_QUOTATION,
    "delivery_receipt": Event.SHARE_DELIVERY_RECEIPT,
    "warranty_certificate": Event.SHARE_WARRANTY_CERTIFICATE,
    "service_summary": Event.SHARE_SERVICE_SUMMARY,
}


async def _entity_params(db: AsyncSession, doc_type: str, ref_id: uuid.UUID) -> dict:
    """Customer contact + message params for the document being shared."""
    if doc_type == "invoice":
        inv = await db.get(Invoice, ref_id)
        if not inv:
            raise NotFoundError("Invoice not found")
        return {"customer_id": str(inv.customer_id), "doc_number": inv.invoice_number,
                "amount": f"{inv.total}", "customer_name": inv.customer_name}
    if doc_type == "quotation":
        q = await db.get(Quotation, ref_id)
        if not q:
            raise NotFoundError("Quotation not found")
        p = {"doc_number": q.quote_number, "amount": f"{q.total}", "customer_name": q.customer_name}
        if q.customer_id:
            p["customer_id"] = str(q.customer_id)
        elif q.lead_id:
            lead = await db.get(Lead, q.lead_id)
            if lead:
                p["phone"] = lead.phone
                p["customer_name"] = lead.customer_name
        return p
    if doc_type == "delivery_receipt":
        o = await db.get(Order, ref_id)
        if not o:
            raise NotFoundError("Order not found")
        return {"customer_id": str(o.customer_id), "doc_number": o.order_number,
                "customer_name": o.customer_name}
    if doc_type == "warranty_certificate":
        w = await db.get(Warranty, ref_id)
        if not w:
            raise NotFoundError("Warranty not found")
        return {"customer_id": str(w.customer_id), "doc_number": w.product_name or "warranty",
                "product_name": w.product_name or "your product"}
    if doc_type == "service_summary":
        sr = await db.get(ServiceRequest, ref_id)
        if not sr:
            raise NotFoundError("Service request not found")
        p = {"customer_id": str(sr.customer_id), "doc_number": sr.service_number}
        if sr.contact_phone:
            p["phone"] = sr.contact_phone
        if sr.contact_name:
            p["customer_name"] = sr.contact_name
        return p
    raise ValidationError("This document type cannot be shared with a customer")


async def _document_attachment(db: AsyncSession, doc_type: str, ref_id: uuid.UUID):
    tok = await document_service.mint(db, doc_type, ref_id)
    pdf, filename = await document_service.render(db, tok.token)
    return [(pdf, filename)]


async def share_document(
    db: AsyncSession, *, doc_type: str, ref_id: uuid.UUID, channels: list[str]
) -> list[dict]:
    event_key = DOC_EVENT.get(doc_type)
    if not event_key:
        raise ValidationError("This document type cannot be shared with a customer")

    params = await _entity_params(db, doc_type, ref_id)
    contact = await customer_contact.resolve(db, params)
    if not contact or not (contact.phone or contact.email):
        raise ValidationError("No customer phone or email on file for this document")

    tok = await document_service.mint(db, doc_type, ref_id)
    params = {**params, "customer_name": contact.name or params.get("customer_name"),
              "link": document_service.public_url(tok.token)}

    results: list[dict] = []
    for ch in channels:
        try:
            if ch == "whatsapp":
                if not contact.phone:
                    raise ValidationError("No phone number for this customer")
                tmpl = await templates.get_template(db, event_key, "whatsapp")
                await whatsapp_connector.send_template(
                    db, to=contact.phone,
                    template_meta=(tmpl.meta if tmpl else None), params=params,
                )
            elif ch == "email":
                if not contact.email:
                    raise ValidationError("No email address for this customer")
                subject, body = await templates.render(
                    db, event_key=event_key, connector="email", context={"data": params}
                )
                atts = await _document_attachment(db, doc_type, ref_id)
                await email_connector.send_email(
                    db, to=contact.email, subject=subject, html_body=body, attachments=atts
                )
            else:
                raise ValidationError(f"Unsupported channel: {ch}")
            results.append({"channel": ch, "ok": True, "detail": None})
        except Exception as exc:  # noqa: BLE001
            log.warning("share %s ref=%s channel=%s failed: %s", doc_type, ref_id, ch, exc)
            results.append({"channel": ch, "ok": False, "detail": str(exc)})
    return results
