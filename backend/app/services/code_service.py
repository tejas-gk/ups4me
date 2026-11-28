"""Central, concurrency-safe human-readable code/number generation.

One utility for every entity's display code. Format:

- franchise-scoped entities  →  ``<FRANCHISE>-<SYS>-00001``   (e.g. ``KOL-ORD-00042``)
- head-office / global entities →  ``<SYS>-00001``             (e.g. ``VN-00007``)
- products                    →  ``<TYPE_PREFIX>-00001``       (e.g. ``UPS-00013``)

The running number restarts **per scope** (per franchise + entity, or per product
prefix), per the product decision. Allocation is a single atomic upsert-returning
so concurrent creates never collide and deletes never cause re-use.

Franchise codes themselves are NOT generated here — they are entered manually
(≤5 alphanumeric); see ``franchise_service``.
"""

from __future__ import annotations

import uuid

from sqlalchemy import Integer, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.code_counter import CodeCounter
from app.models.franchise import Franchise

# System prefixes per entity. Franchise-scoped entities are prefixed with the
# franchise code at call time; HO/global entities use these verbatim.
SYSTEM_PREFIX: dict[str, str] = {
    "lead": "LD",
    "customer": "CS",
    "order": "ORD",
    "quotation": "QT",
    "invoice": "INV",
    "dispatch": "DSP",
    "po": "PO",
    "service": "SR",
    "amc": "AMC",
    "warranty": "WR",
    "installation": "INS",
    "vendor": "VN",  # HO master data
    "warehouse": "WH",  # HO master data
}

# Purchase orders can be central (no franchise) — this fallback prefix is used
# for those instead of a franchise code.
HO_PO_PREFIX = "HO-PO"

# Product code fallback when a product has no type, or its type has no prefix.
PRODUCT_FALLBACK_PREFIX = "PRD"

PAD = 5


async def _allocate(db: AsyncSession, scope_key: str) -> int:
    """Atomically allocate and return the next integer for ``scope_key``.

    First allocation for a scope returns 1, next 2, and so on. Uses an
    INSERT .. ON CONFLICT DO UPDATE .. RETURNING so the whole read-modify-write
    is a single statement (row-locked by Postgres), safe under concurrency.
    """
    stmt = (
        insert(CodeCounter)
        .values(scope_key=scope_key, next_value=1)
        .on_conflict_do_update(
            index_elements=[CodeCounter.scope_key],
            set_={"next_value": CodeCounter.next_value + 1},
        )
        .returning(CodeCounter.next_value.cast(Integer))
    )
    value = await db.scalar(stmt)
    return int(value or 1)


async def next_code(
    db: AsyncSession,
    entity: str,
    *,
    franchise_code: str | None = None,
) -> str:
    """Next display code for a standard entity (see module docstring).

    - franchise-scoped: pass ``franchise_code`` → ``<FR>-<SYS>-00001``.
    - HO/global (e.g. ``vendor``), or a franchise-scoped entity with no franchise
      (e.g. a central purchase order) → ``<SYS>-00001`` / ``HO-PO-00001``.
    """
    if entity == "po" and not franchise_code:
        prefix, scope = HO_PO_PREFIX, "po:__ho__"
    else:
        sys = SYSTEM_PREFIX[entity]
        if franchise_code:
            prefix, scope = f"{franchise_code}-{sys}", f"{entity}:{franchise_code}"
        else:
            prefix, scope = sys, entity
    n = await _allocate(db, scope)
    return f"{prefix}-{n:0{PAD}d}"


async def franchise_code(db: AsyncSession, franchise_id: uuid.UUID | None) -> str | None:
    """Resolve a franchise's manual code from its id (None for HO/central)."""
    if franchise_id is None:
        return None
    return await db.scalar(select(Franchise.code).where(Franchise.id == franchise_id))


async def next_for(
    db: AsyncSession,
    entity: str,
    *,
    franchise_id: uuid.UUID | None = None,
) -> str:
    """Convenience: resolve the franchise code from ``franchise_id`` then allocate.

    This is what the per-entity services call at create time — they hold a
    ``franchise_id`` (nullable for central purchase orders) but not the code.
    """
    fcode = await franchise_code(db, franchise_id)
    return await next_code(db, entity, franchise_code=fcode)


async def next_product_code(db: AsyncSession, type_prefix: str | None) -> str:
    """Next product code ``<TYPE_PREFIX>-00001`` (falls back to ``PRD`` when the
    product has no type or the type defines no prefix)."""
    prefix = (type_prefix or "").strip().upper() or PRODUCT_FALLBACK_PREFIX
    n = await _allocate(db, f"product:{prefix}")
    return f"{prefix}-{n:0{PAD}d}"
