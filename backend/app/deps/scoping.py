"""Franchise row-level scoping — the tenancy core.

- ``scope_query`` filters a list query to the actor's franchise (HO roles see all).
- ``assert_can_access`` guards get-by-id / update / delete against cross-franchise
  IDOR (scoping the list query alone is not enough).
"""

from __future__ import annotations

import uuid
from collections.abc import Iterable

from sqlalchemy import Select, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ForbiddenError
from app.models.user import User


def _sees_all_franchises(user: User) -> bool:
    """Cross-franchise visibility is decided by whether the user is bound to a
    franchise, NOT purely by role. HO roles (admin/ho_executive/warehouse and an
    unbound finance user) have ``franchise_id IS NULL`` → see all. A franchise-bound
    finance user (new: optional franchise on the account) has a franchise_id → is
    scoped to it, exactly like any franchise role. This is behaviour-preserving for
    every existing user (HO roles are unbound today) while enabling scoped finance.
    """
    return user.franchise_id is None


def _active_scope_ids(user: User) -> list[uuid.UUID]:
    """The HO Executive's persisted franchise selection (empty = all franchises)."""
    raw = getattr(user, "active_franchise_ids", None) or []
    out: list[uuid.UUID] = []
    for v in raw:
        try:
            out.append(v if isinstance(v, uuid.UUID) else uuid.UUID(str(v)))
        except (ValueError, TypeError):
            continue
    return out


def scope_query(
    stmt: Select,
    model,
    user: User,
    *,
    franchise_filter: uuid.UUID | list[uuid.UUID] | None = None,
) -> Select:
    """Apply franchise scoping to ``stmt`` on ``model.franchise_id``.

    HO roles see all franchises, but honour (a) an explicit ``franchise_filter``
    (single id or list), else (b) the user's persisted ``active_franchise_ids``
    selection. Franchise roles are always forced to their own franchise.
    """
    if _sees_all_franchises(user):
        if franchise_filter is None:
            active = _active_scope_ids(user)
            if not active:
                return stmt  # no narrowing → all franchises
            franchise_filter = active
        if isinstance(franchise_filter, (list, tuple, set)):
            ids = list(franchise_filter)
            if not ids:
                return stmt
            return stmt.where(model.franchise_id.in_(ids))
        return stmt.where(model.franchise_id == franchise_filter)
    # Franchise roles are forced to their own franchise; any supplied filter ignored.
    return stmt.where(model.franchise_id == user.franchise_id)


def assert_can_access(entity_franchise_id: uuid.UUID | None, user: User) -> None:
    """Raise if a franchise-scoped user is touching another franchise's row."""
    if _sees_all_franchises(user):
        return
    if entity_franchise_id != user.franchise_id:
        raise ForbiddenError("You cannot access resources outside your franchise")


def resolve_franchise_for_create(role: str, requested: uuid.UUID | None, user: User):
    """Server-authoritative franchise_id for entities a user creates."""
    if _sees_all_franchises(user):
        return requested  # unbound (HO) can assign to any franchise (or None)
    # Franchise-bound users can only create within their own franchise.
    return user.franchise_id


async def attach_franchise_names(db: AsyncSession, items: Iterable) -> list:
    """Set a transient ``franchise_name`` on each row from its ``franchise_id`` in one
    query (no N+1). The row's *Out schema MUST declare ``franchise_name`` or FastAPI's
    response_model strips it. Used so an all-franchises finance/customer_support user
    sees which franchise each entry belongs to."""
    items = list(items)
    ids = {getattr(it, "franchise_id", None) for it in items}
    ids.discard(None)
    if not ids:
        for it in items:
            it.franchise_name = getattr(it, "franchise_name", None)
        return items
    from app.models.franchise import Franchise

    rows = await db.execute(select(Franchise.id, Franchise.name).where(Franchise.id.in_(ids)))
    name_by_id = {fid: name for fid, name in rows.all()}
    for it in items:
        it.franchise_name = name_by_id.get(getattr(it, "franchise_id", None))
    return items


async def attach_expected_delivery(db: AsyncSession, items: Iterable, *, order_id_attr: str) -> list:
    """Set a transient ``expected_delivery_on`` on each row from the order it points
    at, in ONE query (no N+1). The row's *Out schema MUST declare the field or
    FastAPI's response_model strips it (same trap as ``franchise_name``)."""
    items = list(items)
    ids = {getattr(it, order_id_attr, None) for it in items}
    ids.discard(None)
    if not ids:
        for it in items:
            it.expected_delivery_on = getattr(it, "expected_delivery_on", None)
        return items
    from app.models.order import Order

    rows = await db.execute(
        select(Order.id, Order.expected_delivery_on).where(Order.id.in_(ids))
    )
    by_id = {oid: due for oid, due in rows.all()}
    for it in items:
        it.expected_delivery_on = by_id.get(getattr(it, order_id_attr, None))
    return items


async def attach_expected_delivery_by_lead(db: AsyncSession, items: Iterable) -> list:
    """A lead reaches its order only through the quotation it was won on
    (lead <- quotation <- order), so resolve the expected delivery with ONE
    joined reverse lookup rather than per-row walks."""
    items = list(items)
    ids = {getattr(it, "id", None) for it in items}
    ids.discard(None)
    if not ids:
        return items
    from app.models.order import Order
    from app.models.quotation import Quotation

    rows = await db.execute(
        select(Quotation.lead_id, Order.expected_delivery_on)
        .join(Order, Order.quotation_id == Quotation.id)
        .where(Quotation.lead_id.in_(ids), Order.expected_delivery_on.is_not(None))
    )
    by_lead = {lid: due for lid, due in rows.all()}
    for it in items:
        it.expected_delivery_on = by_lead.get(getattr(it, "id", None))
    return items
