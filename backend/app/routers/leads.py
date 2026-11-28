from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.followup import FollowupCreate, FollowupOut, FollowupReschedule
from app.schemas.lead import (
    LeadAssign,
    LeadAssigneeBrief,
    LeadConvert,
    LeadConvertOut,
    LeadCreate,
    LeadOut,
    LeadTransition,
    LeadUpdate,
)
from app.services import followup_service, lead_service

router = APIRouter(prefix="/leads", tags=["leads"])


@router.get("", response_model=Page[LeadOut])
async def list_leads(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    source: str | None = None,
    search: str | None = None,
    actor: User = Depends(require_perm(Perm.LEAD_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await lead_service.list_leads(
        db, actor, page=page, page_size=page_size, status=status, source=source, search=search
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=LeadOut, status_code=201)
async def create_lead(
    body: LeadCreate,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await lead_service.create_lead(db, actor, body)


# Declared before /{lead_id} so "assignees" isn't parsed as a lead id.
@router.get("/assignees", response_model=list[LeadAssigneeBrief])
async def list_assignees(
    franchise_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.LEAD_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    rows = await lead_service.list_assignees(db, actor, franchise_id=franchise_id)
    return [
        LeadAssigneeBrief(
            id=u.id, full_name=u.full_name, role=u.role, active_lead_count=n
        )
        for u, n in rows
    ]


@router.get("/{lead_id}", response_model=LeadOut)
async def get_lead(
    lead_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.LEAD_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await lead_service.get_lead(db, actor, lead_id)


@router.patch("/{lead_id}", response_model=LeadOut)
async def update_lead(
    lead_id: uuid.UUID,
    body: LeadUpdate,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await lead_service.update_lead(db, actor, lead_id, body)


@router.post("/{lead_id}/assign", response_model=LeadOut)
async def assign_lead(
    lead_id: uuid.UUID,
    body: LeadAssign,
    actor: User = Depends(require_perm(Perm.LEAD_ASSIGN)),
    db: AsyncSession = Depends(get_db),
):
    return await lead_service.assign_lead(db, actor, lead_id, body.assigned_to_id)


@router.post("/{lead_id}/transition", response_model=LeadOut)
async def transition_lead(
    lead_id: uuid.UUID,
    body: LeadTransition,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await lead_service.transition(db, actor, lead_id, body.status)


@router.post("/{lead_id}/convert", response_model=LeadConvertOut, status_code=201)
async def convert_lead(
    lead_id: uuid.UUID,
    body: LeadConvert,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    customer, order, invoice = await lead_service.convert_and_fulfil(
        db, actor, lead_id, body.quotation_id, body.order_type,
        billing_address=body.billing_address,
        delivery_address=body.delivery_address,
    )
    return LeadConvertOut(customer=customer, order=order, invoice=invoice)


# ---- Follow-ups (feature #6) ----
@router.get("/{lead_id}/followups", response_model=list[FollowupOut])
async def list_followups(
    lead_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.LEAD_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await followup_service.list_followups(db, actor, lead_id)


@router.post("/{lead_id}/followups", response_model=FollowupOut, status_code=201)
async def create_followup(
    lead_id: uuid.UUID,
    body: FollowupCreate,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await followup_service.create_followup(db, actor, lead_id, body)


@router.post("/followups/{followup_id}/complete", response_model=FollowupOut)
async def complete_followup(
    followup_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await followup_service.complete_followup(db, actor, followup_id)


@router.patch("/followups/{followup_id}", response_model=FollowupOut)
async def reschedule_followup(
    followup_id: uuid.UUID,
    body: FollowupReschedule,
    actor: User = Depends(require_perm(Perm.LEAD_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await followup_service.reschedule_followup(db, actor, followup_id, body)
