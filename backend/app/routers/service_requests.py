from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.service_request import ServiceStatus
from app.models.user import User
from app.schemas.common import Page
from app.schemas.service_report import (
    ServiceChecklistItemOut,
    ServiceChecklistSubmit,
    ServiceMediaIn,
    ServiceMediaOut,
    ServiceReportIn,
    ServiceReportOut,
)
from app.models.document_token import DocumentType
from app.schemas.document import LinkOut
from app.schemas.service_request import (
    ServiceCoveragePreviewOut,
    ServiceInvoicePreviewOut,
    ServiceOverrideDecision,
    ServiceOverrideIn,
    ServiceRequestAssign,
    ServiceRequestCreate,
    ServiceRequestOut,
    ServiceStageUpdate,
    TechnicianBrief,
)
from app.schemas.notification import ShareRequest, ShareResult
from app.services import document_service, service_request_service as svc
from app.services.notification import share_service

router = APIRouter(prefix="/services", tags=["services"])


@router.get("", response_model=Page[ServiceRequestOut])
async def list_services(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    priority: str | None = None,
    customer_id: uuid.UUID | None = None,
    override_status: str | None = None,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await svc.list_service_requests(
        db, actor, page=page, page_size=page_size, status=status,
        priority=priority, customer_id=customer_id, override_status=override_status,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=ServiceRequestOut, status_code=201)
async def create_service(
    body: ServiceRequestCreate,
    actor: User = Depends(require_perm(Perm.SERVICE_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.create_request(db, actor, body)


# Declared before /{request_id} so "technicians" isn't parsed as a request id.
@router.get("/technicians", response_model=list[TechnicianBrief])
async def list_technicians(
    actor: User = Depends(require_perm(Perm.SERVICE_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_technicians(db, actor)


# The configured normal service charge, readable by any service-capable role so
# the support create flow can preview the chargeable amount. Declared before
# /{request_id} so "config" isn't parsed as a request id.
@router.get("/config/service-charge")
async def service_charge_config(
    _: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    from app.services import settings_service

    return {"service_charge": float(await settings_service.get_service_charge(db))}


# Coverage a new request would resolve to (warranty onsite/offsite, AMC or
# chargeable) — previewed on the create screen. Declared before /{request_id}.
@router.get("/coverage-preview", response_model=ServiceCoveragePreviewOut)
async def coverage_preview(
    customer_id: uuid.UUID,
    product_ids: list[uuid.UUID] = Query(default=[]),
    actor: User = Depends(require_perm(Perm.SERVICE_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.preview_coverage(db, actor, customer_id, product_ids)


@router.get("/{request_id}", response_model=ServiceRequestOut)
async def get_service(
    request_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_request(db, actor, request_id)


@router.patch("/{request_id}", response_model=ServiceRequestOut)
async def update_service_stage(
    request_id: uuid.UUID,
    body: ServiceStageUpdate,
    actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.update_stage(db, actor, request_id, body)


@router.post("/{request_id}/assign", response_model=ServiceRequestOut)
async def assign_service(
    request_id: uuid.UUID,
    body: ServiceRequestAssign,
    actor: User = Depends(require_perm(Perm.SERVICE_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.assign_request(db, actor, request_id, body.technician_id, body.scheduled_at)


def _transition_route(verb: str, to: ServiceStatus) -> None:
    @router.post(f"/{{request_id}}/{verb}", response_model=ServiceRequestOut, name=f"service_{verb}")
    async def _route(
        request_id: uuid.UUID,
        actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
        db: AsyncSession = Depends(get_db),
    ):
        return await svc.transition(db, actor, request_id, to)


# Funnel transitions (SOW §22 actions).
_transition_route("inspect", ServiceStatus.INSPECTION_PENDING)
_transition_route("estimate", ServiceStatus.WAITING_APPROVAL)
_transition_route("approve", ServiceStatus.IN_PROGRESS)
_transition_route("parts", ServiceStatus.PARTS_PENDING)
_transition_route("start", ServiceStatus.IN_PROGRESS)
_transition_route("complete", ServiceStatus.COMPLETED)
_transition_route("close", ServiceStatus.CLOSED)
_transition_route("cancel", ServiceStatus.CANCELLED)


# ---- Service checklist (technician) ----
@router.get("/{service_id}/checklist", response_model=list[ServiceChecklistItemOut])
async def get_service_checklist(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_checklist(db, actor, service_id)


@router.put("/{service_id}/checklist", response_model=list[ServiceChecklistItemOut])
async def save_service_checklist(
    service_id: uuid.UUID,
    body: ServiceChecklistSubmit,
    actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.save_checklist(db, actor, service_id, body.items)


# ---- Service commissioning report (technician) ----
@router.get("/{service_id}/report", response_model=ServiceReportOut | None)
async def get_service_report(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_report(db, actor, service_id)


@router.put("/{service_id}/report", response_model=ServiceReportOut)
async def save_service_report(
    service_id: uuid.UUID,
    body: ServiceReportIn,
    actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.save_report(db, actor, service_id, body)


# ---- Service media (photos + signature) ----
@router.get("/{service_id}/media", response_model=list[ServiceMediaOut])
async def list_service_media(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.list_media(db, actor, service_id)


@router.post("/{service_id}/media", response_model=ServiceMediaOut, status_code=201)
async def add_service_media(
    service_id: uuid.UUID,
    body: ServiceMediaIn,
    actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.add_media(db, actor, service_id, body)


@router.get("/{service_id}/media/{media_id}")
async def get_service_media(
    service_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    raw, content_type = await svc.get_media(db, actor, service_id, media_id)
    return Response(content=raw, media_type=content_type,
                    headers={"X-Content-Type-Options": "nosniff"})


# ---- Service invoice preview + cost-override approval + finalize ----
@router.get("/{service_id}/invoice-preview", response_model=ServiceInvoicePreviewOut)
async def service_invoice_preview(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.preview_invoice(db, actor, service_id)


@router.post("/{service_id}/override", response_model=ServiceRequestOut)
async def request_cost_override(
    service_id: uuid.UUID,
    body: ServiceOverrideIn,
    actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.request_override(db, actor, service_id, amount=body.amount, note=body.note)


@router.post("/{service_id}/override-decision", response_model=ServiceRequestOut)
async def decide_cost_override(
    service_id: uuid.UUID,
    body: ServiceOverrideDecision,
    actor: User = Depends(require_perm(Perm.SERVICE_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.decide_override(db, actor, service_id, approve=body.approve, note=body.note)


@router.post("/{service_id}/finalize", response_model=ServiceRequestOut)
async def finalize_service(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.finalize_service(db, actor, service_id)


@router.get("/{service_id}/summary/pdf")
async def service_summary_pdf(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    from app.models.franchise import Franchise
    from app.services.service_summary_pdf import render_service_summary_pdf

    sr = await svc.get_request(db, actor, service_id)
    seller = await db.get(Franchise, sr.franchise_id)
    pdf = await render_service_summary_pdf(db, sr, seller)
    return Response(content=pdf, media_type="application/pdf",
                    headers={"Content-Disposition": f'inline; filename="{sr.service_number}-summary.pdf"',
                             "X-Content-Type-Options": "nosniff"})


@router.post("/{service_id}/summary/link", response_model=LinkOut)
async def service_summary_link(
    service_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    sr = await svc.get_request(db, actor, service_id)
    tok = await document_service.mint(db, DocumentType.SERVICE_SUMMARY.value, sr.id)
    return LinkOut(url=document_service.public_url(tok.token))


@router.post("/{service_id}/summary/share", response_model=ShareResult)
async def service_summary_share(
    service_id: uuid.UUID,
    body: ShareRequest,
    actor: User = Depends(require_perm(Perm.SERVICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    """Send the service summary to the customer via WhatsApp / email."""
    sr = await svc.get_request(db, actor, service_id)
    results = await share_service.share_document(
        db, doc_type=DocumentType.SERVICE_SUMMARY.value, ref_id=sr.id, channels=body.channels
    )
    return ShareResult(results=results)
