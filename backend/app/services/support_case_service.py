"""Customer-support cases: a ticket HO support can raise and transfer to a
franchise's customer support (assign via the shared searchable + auto-assign picker)."""

from __future__ import annotations

import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFoundError, ValidationError
from app.core.permissions import Role
from app.deps.scoping import (
    assert_can_access,
    attach_franchise_names,
    resolve_franchise_for_create,
    scope_query,
)
from app.models.support_case import SupportCase, SupportCaseStatus
from app.models.user import User
from app.services import assignment, audit_service
from app.services.notification.events import Audience, Event, emit_safe


def _case_number() -> str:
    return f"SC-{uuid.uuid4().hex[:8].upper()}"


async def _cs_workload_counts(
    db: AsyncSession, cs_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Open (open/in_progress) cases assigned per customer-support user."""
    if not cs_ids:
        return {}
    rows = await db.execute(
        select(SupportCase.assigned_to_id, func.count())
        .where(
            SupportCase.assigned_to_id.in_(cs_ids),
            SupportCase.status != SupportCaseStatus.RESOLVED.value,
        )
        .group_by(SupportCase.assigned_to_id)
    )
    return {uid: n for uid, n in rows.all()}


async def list_customer_support(
    db: AsyncSession, franchise_id: uuid.UUID
) -> list[tuple[User, int]]:
    """Customer-support users in a franchise + their live open-case count (picker)."""
    pool = await assignment.pool(
        db, role=Role.CUSTOMER_SUPPORT, franchise_id=franchise_id
    )
    return await assignment.with_workload(db, pool, _cs_workload_counts)


async def list_support_cases(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    status: str | None = None,
    franchise_id: uuid.UUID | None = None,
    assigned_to_id: uuid.UUID | None = None,
) -> tuple[list[SupportCase], int]:
    stmt = select(SupportCase)
    stmt = scope_query(stmt, SupportCase, actor, franchise_filter=franchise_id)
    if status:
        stmt = stmt.where(SupportCase.status == status)
    if assigned_to_id is not None:
        stmt = stmt.where(SupportCase.assigned_to_id == assigned_to_id)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(SupportCase.created_at.desc()).limit(page_size).offset(
        (page - 1) * page_size
    )
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    return items, int(total or 0)


async def get_support_case(db: AsyncSession, actor: User, case_id: uuid.UUID) -> SupportCase:
    case = await db.get(SupportCase, case_id)
    if case is None:
        raise NotFoundError("Support case not found")
    assert_can_access(case.franchise_id, actor)
    await attach_franchise_names(db, [case])
    return case


async def _notify_assignee(case: SupportCase) -> None:
    if case.assigned_to_id is None:
        return
    await emit_safe(
        event=Event.SUPPORT_CASE_ASSIGNED,
        context={
            "message": f"Support case {case.case_number} ({case.subject}) was assigned to you.",
            "category": "service",
            "data": {"support_case_id": str(case.id), "case_number": case.case_number},
        },
        audience=Audience(user_ids=[str(case.assigned_to_id)]),
    )


async def create_support_case(db: AsyncSession, actor: User, data) -> SupportCase:
    franchise_id = resolve_franchise_for_create(actor.role, data.franchise_id, actor)
    if franchise_id is None:
        raise ValidationError("Choose the franchise whose support should handle this case")

    case = SupportCase(
        case_number=_case_number(),
        franchise_id=franchise_id,
        customer_id=data.customer_id,
        customer_name=data.customer_name,
        customer_phone=data.customer_phone,
        subject=data.subject,
        details=data.details,
        ref_order_id=data.ref_order_id,
        ref_service_request_id=data.ref_service_request_id,
        created_by_id=actor.id,
        status=SupportCaseStatus.OPEN.value,
    )
    # Assign: explicit choice validated, else auto-assign the least-loaded CS.
    if data.assigned_to_id is not None:
        assignee = await assignment.resolve_assignee(
            db, data.assigned_to_id, role=Role.CUSTOMER_SUPPORT,
            franchise_id=franchise_id, label="customer support",
        )
        case.assigned_to_id = assignee.id
    else:
        assignee = await assignment.least_loaded(
            db, role=Role.CUSTOMER_SUPPORT, counter=_cs_workload_counts,
            franchise_id=franchise_id,
        )
        if assignee is not None:
            case.assigned_to_id = assignee.id

    db.add(case)
    await audit_service.record(
        db, actor, "Created support case", "support_case", case.id,
        franchise_id=franchise_id, summary=case.subject[:200],
    )
    await db.commit()
    await db.refresh(case)
    await _notify_assignee(case)
    return case


async def assign_support_case(
    db: AsyncSession, actor: User, case_id: uuid.UUID, assignee_id: uuid.UUID | None
) -> SupportCase:
    case = await get_support_case(db, actor, case_id)
    if assignee_id is None:
        assignee = await assignment.least_loaded(
            db, role=Role.CUSTOMER_SUPPORT, counter=_cs_workload_counts,
            franchise_id=case.franchise_id,
        )
        if assignee is None:
            raise ValidationError("No active customer support is available in this franchise")
    else:
        assignee = await assignment.resolve_assignee(
            db, assignee_id, role=Role.CUSTOMER_SUPPORT,
            franchise_id=case.franchise_id, label="customer support",
        )
    case.assigned_to_id = assignee.id
    await audit_service.record(
        db, actor, "Assigned support case", "support_case", case.id,
        franchise_id=case.franchise_id, summary=f"To {assignee.full_name}",
    )
    await db.commit()
    await db.refresh(case)
    await _notify_assignee(case)
    return case


async def update_support_case(
    db: AsyncSession, actor: User, case_id: uuid.UUID, data
) -> SupportCase:
    case = await get_support_case(db, actor, case_id)
    payload = data.model_dump(exclude_unset=True)
    prev_status = case.status
    for field, value in payload.items():
        setattr(case, field, value.value if hasattr(value, "value") else value)
    if "status" in payload and case.status != prev_status:
        await audit_service.record(
            db, actor, "Updated support case", "support_case", case.id,
            franchise_id=case.franchise_id, status_from=prev_status, status_to=case.status,
        )
    await db.commit()
    await db.refresh(case)
    return case
