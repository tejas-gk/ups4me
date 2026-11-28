"""Lead follow-ups (feature #6): multiple schedulable follow-ups per lead, each
completable/reschedulable. lead.next_follow_up is kept as the earliest OPEN due
date so list badges and the daily reminder cron keep working."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError
from app.deps.scoping import assert_can_access
from app.models.lead import Lead
from app.models.lead_followup import FollowupStatus, LeadFollowup
from app.models.user import User
from app.services.lead_service import get_lead


async def _open_followups(db: AsyncSession, lead_id: uuid.UUID) -> list[LeadFollowup]:
    return list(
        await db.scalars(
            select(LeadFollowup)
            .where(
                LeadFollowup.lead_id == lead_id,
                LeadFollowup.status == FollowupStatus.OPEN.value,
            )
            .order_by(LeadFollowup.due_on)
        )
    )


async def _recompute_next_followup(db: AsyncSession, lead: Lead) -> None:
    """Denormalise lead.next_follow_up = earliest open follow-up due date (or None)."""
    open_items = await _open_followups(db, lead.id)
    lead.next_follow_up = open_items[0].due_on if open_items else None


async def list_followups(
    db: AsyncSession, actor: User, lead_id: uuid.UUID
) -> list[LeadFollowup]:
    lead = await get_lead(db, actor, lead_id)
    return list(
        await db.scalars(
            select(LeadFollowup)
            .where(LeadFollowup.lead_id == lead.id)
            .order_by(LeadFollowup.status, LeadFollowup.due_on)
        )
    )


async def create_followup(
    db: AsyncSession, actor: User, lead_id: uuid.UUID, data
) -> LeadFollowup:
    lead = await get_lead(db, actor, lead_id)
    item = LeadFollowup(
        lead_id=lead.id,
        due_on=data.due_on,
        note=data.note,
        status=FollowupStatus.OPEN.value,
        created_by_id=actor.id,
    )
    db.add(item)
    await db.flush()
    await _recompute_next_followup(db, lead)
    await db.commit()
    await db.refresh(item)
    return item


async def _get_followup(
    db: AsyncSession, actor: User, followup_id: uuid.UUID
) -> tuple[LeadFollowup, Lead]:
    item = await db.get(LeadFollowup, followup_id)
    if item is None:
        raise NotFoundError("Follow-up not found")
    lead = await db.get(Lead, item.lead_id)
    if lead is None:
        raise NotFoundError("Lead not found")
    assert_can_access(lead.franchise_id, actor)
    return item, lead


async def complete_followup(
    db: AsyncSession, actor: User, followup_id: uuid.UUID
) -> LeadFollowup:
    item, lead = await _get_followup(db, actor, followup_id)
    if item.status == FollowupStatus.DONE.value:
        return item
    item.status = FollowupStatus.DONE.value
    item.completed_at = datetime.now(timezone.utc)
    await db.flush()
    await _recompute_next_followup(db, lead)
    await db.commit()
    await db.refresh(item)
    return item


async def reschedule_followup(
    db: AsyncSession, actor: User, followup_id: uuid.UUID, data
) -> LeadFollowup:
    item, lead = await _get_followup(db, actor, followup_id)
    if item.status != FollowupStatus.OPEN.value:
        raise ConflictError("Only an open follow-up can be rescheduled")
    item.due_on = data.due_on
    if data.note is not None:
        item.note = data.note
    await db.flush()
    await _recompute_next_followup(db, lead)
    await db.commit()
    await db.refresh(item)
    return item
