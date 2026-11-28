"""Admin-configurable AMC plans (SOW §9). Global master data (not franchise-scoped)."""

from __future__ import annotations

import uuid
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFoundError
from app.models.amc_plan import AMCPlan
from app.schemas.amc_plan import AMCPlanIn


async def list_plans(db: AsyncSession, *, active_only: bool = False) -> list[AMCPlan]:
    stmt = select(AMCPlan)
    if active_only:
        stmt = stmt.where(AMCPlan.is_active.is_(True))
    return list(await db.scalars(stmt.order_by(AMCPlan.sort, AMCPlan.name)))


async def get_plan(db: AsyncSession, plan_id: uuid.UUID) -> AMCPlan:
    plan = await db.get(AMCPlan, plan_id)
    if plan is None:
        raise NotFoundError("AMC plan not found")
    return plan


async def create_plan(db: AsyncSession, data: AMCPlanIn) -> AMCPlan:
    plan = AMCPlan(
        name=data.name, months=data.months, visits_included=data.visits_included,
        cost=Decimal(str(data.cost)), params=data.params, is_active=data.is_active, sort=data.sort,
    )
    db.add(plan)
    await db.commit()
    await db.refresh(plan)
    return plan


async def update_plan(db: AsyncSession, plan_id: uuid.UUID, data: AMCPlanIn) -> AMCPlan:
    plan = await get_plan(db, plan_id)
    plan.name = data.name
    plan.months = data.months
    plan.visits_included = data.visits_included
    plan.cost = Decimal(str(data.cost))
    plan.params = data.params
    plan.is_active = data.is_active
    plan.sort = data.sort
    await db.commit()
    await db.refresh(plan)
    return plan


async def delete_plan(db: AsyncSession, plan_id: uuid.UUID) -> None:
    plan = await get_plan(db, plan_id)
    await db.delete(plan)
    await db.commit()
