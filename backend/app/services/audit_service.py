"""Mandatory audit trail.

Every meaningful mutation across the platform (leads, quotations, orders, customers,
installations, deliveries, services, payments, transfers) records an `AuditLog` row via
`record(...)`. The row captures WHO (user id + denormalised name/email/phone/role), WHAT
(a human action label), on WHICH entity (resource_type/id), and any status transition or
short detail — so each entity's detail page can show a complete "who did what" timeline.

`record()` only stages the row (db.add) inside the caller's existing transaction; the
caller's own commit persists it atomically with the mutation it describes.
"""
from __future__ import annotations

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.audit import AuditLog
from app.models.user import User


async def record(
    db: AsyncSession,
    actor: User | None,
    action: str,
    resource_type: str,
    resource_id: uuid.UUID | str,
    *,
    franchise_id: uuid.UUID | None = None,
    status_from: str | None = None,
    status_to: str | None = None,
    summary: str | None = None,
    meta: dict | None = None,
) -> AuditLog:
    """Stage an audit entry in the current transaction (no commit)."""
    payload: dict = {}
    if actor is not None:
        payload.update(
            actor_name=actor.full_name,
            actor_email=actor.email,
            actor_phone=actor.phone,
            actor_role=actor.role,
        )
    if status_from is not None:
        payload["status_from"] = status_from
    if status_to is not None:
        payload["status_to"] = status_to
    if summary:
        payload["summary"] = summary
    if meta:
        payload.update(meta)

    entry = AuditLog(
        actor_user_id=actor.id if actor is not None else None,
        action=action[:100],
        resource_type=resource_type,
        resource_id=str(resource_id),
        franchise_id=franchise_id,
        meta=payload,
    )
    db.add(entry)
    return entry


async def list_for(
    db: AsyncSession,
    actor: User,
    resource_type: str,
    resource_id: uuid.UUID | str,
    *,
    limit: int = 200,
) -> list[AuditLog]:
    """Newest-first audit timeline for one entity. Access is gated by the caller (the
    audit router verifies the entity is visible via its own getter first), so this
    returns the entity's full timeline without re-applying franchise scoping — which
    would otherwise wrongly hide rows for an entity the caller can legitimately see."""
    stmt = (
        select(AuditLog)
        .where(
            AuditLog.resource_type == resource_type,
            AuditLog.resource_id == str(resource_id),
        )
        .order_by(AuditLog.created_at.desc())
        .limit(limit)
    )
    return list(await db.scalars(stmt))


async def last_action(
    db: AsyncSession, resource_type: str, resource_id: uuid.UUID | str
) -> AuditLog | None:
    """The most recent audit entry for an entity (drives 'last action by')."""
    return await db.scalar(
        select(AuditLog)
        .where(
            AuditLog.resource_type == resource_type,
            AuditLog.resource_id == str(resource_id),
        )
        .order_by(AuditLog.created_at.desc())
        .limit(1)
    )
