from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Page
from app.schemas.order import WorkloadBrief
from app.schemas.support_case import (
    SupportCaseAssign,
    SupportCaseCreate,
    SupportCaseOut,
    SupportCaseUpdate,
)
from app.services import support_case_service as svc

router = APIRouter(prefix="/support-cases", tags=["support-cases"])


@router.get("", response_model=Page[SupportCaseOut])
async def list_support_cases(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    franchise_id: uuid.UUID | None = None,
    assigned_to_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.SUPPORT_CASE_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await svc.list_support_cases(
        db, actor, page=page, page_size=page_size, status=status,
        franchise_id=franchise_id, assigned_to_id=assigned_to_id,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=SupportCaseOut, status_code=201)
async def create_support_case(
    body: SupportCaseCreate,
    actor: User = Depends(require_perm(Perm.SUPPORT_CASE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.create_support_case(db, actor, body)


# Declared before /{case_id} so "customer-support" isn't parsed as an id.
@router.get("/customer-support", response_model=list[WorkloadBrief])
async def list_customer_support(
    franchise_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SUPPORT_CASE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    rows = await svc.list_customer_support(db, franchise_id)
    return [
        WorkloadBrief(id=u.id, full_name=u.full_name, role=u.role, workload=n)
        for u, n in rows
    ]


@router.get("/{case_id}", response_model=SupportCaseOut)
async def get_support_case(
    case_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.SUPPORT_CASE_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.get_support_case(db, actor, case_id)


@router.post("/{case_id}/assign", response_model=SupportCaseOut)
async def assign_support_case(
    case_id: uuid.UUID,
    body: SupportCaseAssign,
    actor: User = Depends(require_perm(Perm.SUPPORT_CASE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.assign_support_case(db, actor, case_id, body.assigned_to_id)


@router.patch("/{case_id}", response_model=SupportCaseOut)
async def update_support_case(
    case_id: uuid.UUID,
    body: SupportCaseUpdate,
    actor: User = Depends(require_perm(Perm.SUPPORT_CASE_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await svc.update_support_case(db, actor, case_id, body)
