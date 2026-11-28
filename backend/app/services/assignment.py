"""Reusable assignee selection: build a role pool (franchise-scoped or HO-global),
attach a live workload count, pick the least-loaded, and validate a manual choice.

The SIDE-EFFECTS of assignment (persisting the FK, auditing, emitting notifications)
stay in each domain service; this module owns only the SELECTION mechanics so every
"searchable picker + auto-assign least-loaded" flow — service manager, technician,
warehouse / franchise / logistics executive, franchise support — behaves identically.
"""
from __future__ import annotations

import uuid
from collections.abc import Awaitable, Callable, Iterable

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ValidationError
from app.core.permissions import Role
from app.models.user import User

# A workload counter: given candidate user ids, return {user_id: open-work count}.
Counter = Callable[[AsyncSession, list[uuid.UUID]], Awaitable[dict[uuid.UUID, int]]]


def _roles(role: Role | Iterable[Role]) -> tuple[Role, ...]:
    return (role,) if isinstance(role, Role) else tuple(role)


def _pool_stmt(
    role: Role | Iterable[Role], franchise_id: uuid.UUID | None, ho_global: bool
):
    values = [r.value for r in _roles(role)]
    stmt = select(User).where(User.role.in_(values), User.is_active.is_(True))
    if not ho_global and franchise_id is not None:
        stmt = stmt.where(User.franchise_id == franchise_id)
    return stmt


async def pool(
    db: AsyncSession,
    *,
    role: Role | Iterable[Role],
    franchise_id: uuid.UUID | None = None,
    ho_global: bool = False,
    fallback_role: Role | None = None,
) -> list[User]:
    """Active users of ``role`` (or any of several roles). Franchise-scoped by
    default; ``ho_global=True`` ignores franchise (an HO-wide pool, e.g. warehouse
    executives). Falls back to ``fallback_role`` (same scope) only when the
    primary pool is empty."""
    users = list(await db.scalars(_pool_stmt(role, franchise_id, ho_global)))
    if not users and fallback_role is not None:
        users = list(await db.scalars(_pool_stmt(fallback_role, franchise_id, ho_global)))
    return users


async def with_workload(
    db: AsyncSession, users: list[User], counter: Counter
) -> list[tuple[User, int]]:
    """Sort users by name and pair each with its workload count (picker rows)."""
    ordered = sorted(users, key=lambda u: u.full_name)
    counts = await counter(db, [u.id for u in ordered])
    return [(u, counts.get(u.id, 0)) for u in ordered]


async def least_loaded(
    db: AsyncSession,
    *,
    role: Role | Iterable[Role],
    counter: Counter,
    franchise_id: uuid.UUID | None = None,
    ho_global: bool = False,
    fallback_role: Role | None = None,
) -> User | None:
    """The least-loaded active user of ``role``, or None if the pool is empty. Ties
    broken by full_name for deterministic auto-assign."""
    candidates = await pool(
        db,
        role=role,
        franchise_id=franchise_id,
        ho_global=ho_global,
        fallback_role=fallback_role,
    )
    if not candidates:
        return None
    counts = await counter(db, [u.id for u in candidates])
    return min(candidates, key=lambda u: (counts.get(u.id, 0), u.full_name))


async def resolve_assignee(
    db: AsyncSession,
    user_id: uuid.UUID,
    *,
    role: Role | Iterable[Role],
    franchise_id: uuid.UUID | None = None,
    ho_global: bool = False,
    label: str = "assignee",
) -> User:
    """Validate a manually-chosen assignee: exists, right role, active, in scope."""
    user = await db.get(User, user_id)
    values = {r.value for r in _roles(role)}
    if user is None or user.role not in values:
        raise ValidationError(f"Assignee must be a {label}")
    if not user.is_active:
        raise ValidationError(f"{label.capitalize()} is inactive")
    if not ho_global and franchise_id is not None and user.franchise_id != franchise_id:
        raise ValidationError(f"{label.capitalize()} must belong to the order's franchise")
    return user
