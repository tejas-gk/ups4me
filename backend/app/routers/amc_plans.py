from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.amc_plan import AMCPlanIn, AMCPlanOut
from app.schemas.common import Message
from app.services import amc_plan_service

router = APIRouter(prefix="/amc-plans", tags=["amc-plans"])


@router.get("", response_model=list[AMCPlanOut])
async def list_plans(
    active_only: bool = False,
    _: User = Depends(require_perm(Perm.AMC_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_plan_service.list_plans(db, active_only=active_only)


@router.post("", response_model=AMCPlanOut, status_code=201)
async def create_plan(
    body: AMCPlanIn,
    _: User = Depends(require_perm(Perm.AMC_PLAN_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_plan_service.create_plan(db, body)


@router.put("/{plan_id}", response_model=AMCPlanOut)
async def update_plan(
    plan_id: uuid.UUID,
    body: AMCPlanIn,
    _: User = Depends(require_perm(Perm.AMC_PLAN_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_plan_service.update_plan(db, plan_id, body)


@router.delete("/{plan_id}", response_model=Message)
async def delete_plan(
    plan_id: uuid.UUID,
    _: User = Depends(require_perm(Perm.AMC_PLAN_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    await amc_plan_service.delete_plan(db, plan_id)
    return Message(message="AMC plan deleted")
