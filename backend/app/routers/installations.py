from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.installation import JobStatus
from app.models.user import User
from app.schemas.checklist import ChecklistSubmit, JobChecklistItemOut
from app.schemas.common import Page
from app.schemas.installation import (
    InstallationJobAssign,
    InstallationJobCreate,
    InstallationJobOut,
    InstallationJobReschedule,
    TechnicianBrief,
)
from app.schemas.media import InstallationMediaCreate, InstallationMediaOut
from app.schemas.report import ReportIn, ReportOut
from app.schemas.warranty import (
    WarrantyExtensionRequestIn,
    WarrantyExtensionRequestOut,
)
from app.services import installation_service, warranty_service

router = APIRouter(prefix="/installations", tags=["installations"])


@router.get("", response_model=Page[InstallationJobOut])
async def list_installations(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    customer_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await installation_service.list_jobs(
        db, actor, page=page, page_size=page_size, status=status, customer_id=customer_id
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=InstallationJobOut, status_code=201)
async def create_installation(
    body: InstallationJobCreate,
    actor: User = Depends(require_perm(Perm.INSTALL_SCHEDULE)),
    db: AsyncSession = Depends(get_db),
):
    # Direct create is restricted to schedulers (HO exec / service manager / admin).
    # The primary path is POST /orders/{id}/schedule-installation (products from invoice).
    return await installation_service.create_job(db, actor, body)


# Declared before /{job_id} so "technicians" isn't parsed as a job id.
@router.get("/technicians", response_model=list[TechnicianBrief])
async def list_technicians(
    actor: User = Depends(require_perm(Perm.INSTALL_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.list_technicians(db, actor)


@router.get("/{job_id}", response_model=InstallationJobOut)
async def get_installation(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.get_job(db, actor, job_id)


@router.post("/{job_id}/assign", response_model=InstallationJobOut)
async def assign_installation(
    job_id: uuid.UUID,
    body: InstallationJobAssign,
    actor: User = Depends(require_perm(Perm.INSTALL_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.assign_job(db, actor, job_id, body.technician_id)


@router.post("/{job_id}/reschedule", response_model=InstallationJobOut)
async def reschedule_installation(
    job_id: uuid.UUID,
    body: InstallationJobReschedule,
    actor: User = Depends(require_perm(Perm.INSTALL_SCHEDULE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.reschedule_job(db, actor, job_id, body)


@router.post("/{job_id}/start", response_model=InstallationJobOut)
async def start_installation(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.transition(db, actor, job_id, JobStatus.IN_PROGRESS)


@router.post("/{job_id}/hold", response_model=InstallationJobOut)
async def hold_installation(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.transition(db, actor, job_id, JobStatus.ON_HOLD)


@router.get("/{job_id}/checklist", response_model=list[JobChecklistItemOut])
async def get_checklist(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.get_checklist(db, actor, job_id)


@router.put("/{job_id}/checklist", response_model=list[JobChecklistItemOut])
async def save_checklist(
    job_id: uuid.UUID,
    body: ChecklistSubmit,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.save_checklist(db, actor, job_id, body.items)


@router.post("/{job_id}/begin", response_model=InstallationJobOut)
async def begin_install(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.begin_install(db, actor, job_id)


@router.get("/{job_id}/report", response_model=ReportOut | None)
async def get_report(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.get_report(db, actor, job_id)


@router.put("/{job_id}/report", response_model=ReportOut)
async def save_report(
    job_id: uuid.UUID,
    body: ReportIn,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.save_report(db, actor, job_id, body)


# --- Warranty section (post-report): register + request extension ---
@router.post("/{job_id}/warranties/register", response_model=InstallationJobOut)
async def register_warranties(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    await installation_service.register_warranties(db, actor, job_id)
    return await installation_service.get_job(db, actor, job_id)


@router.get("/{job_id}/warranty-extension", response_model=list[WarrantyExtensionRequestOut])
async def list_warranty_extensions(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.list_job_extension_requests(db, actor, job_id)


@router.post("/{job_id}/warranty-extension", response_model=WarrantyExtensionRequestOut, status_code=201)
async def request_warranty_extension(
    job_id: uuid.UUID,
    body: WarrantyExtensionRequestIn,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await warranty_service.create_extension_request(
        db, actor, job_id,
        warranty_ids=body.warranty_ids, total_months=body.total_months, note=body.note,
    )


@router.post("/{job_id}/complete", response_model=InstallationJobOut)
async def complete_installation(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.complete(db, actor, job_id)


# --- Site photos + customer signature (SOW §7/§19) ---
@router.get("/{job_id}/media", response_model=list[InstallationMediaOut])
async def list_media(
    job_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.list_media(db, actor, job_id)


@router.post("/{job_id}/media", response_model=InstallationMediaOut, status_code=201)
async def add_media(
    job_id: uuid.UUID,
    body: InstallationMediaCreate,
    actor: User = Depends(require_perm(Perm.INSTALL_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await installation_service.add_media(db, actor, job_id, body)


@router.get("/{job_id}/media/{media_id}")
async def get_media_file(
    job_id: uuid.UUID,
    media_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.INSTALL_READ)),
    db: AsyncSession = Depends(get_db),
):
    content, content_type = await installation_service.get_media(db, actor, job_id, media_id)
    # nosniff + inline disposition: even though uploads are allowlisted to raster
    # images, defend against any stored blob being sniffed/executed by a browser.
    return Response(
        content=content,
        media_type=content_type,
        headers={
            "X-Content-Type-Options": "nosniff",
            "Content-Disposition": "inline",
        },
    )
