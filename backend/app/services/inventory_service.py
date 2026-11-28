"""Inventory (SOW §13): a 2-tier model — central warehouse on-hand
(``Product.current_stock``) dispatched to per-franchise ``StockLevel`` (the sellable
stock quotes/orders read). Franchise-scoped reads; warehouse dispatches + sees demand."""

from __future__ import annotations

import uuid
from collections.abc import Iterable

from sqlalchemy import and_, case, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Role, is_ho_role
from app.deps.scoping import scope_query
from app.models.franchise import Franchise
from app.models.inventory_item import InventoryItem, InventoryStatus
from app.models.product import Product
from app.models.stock_level import StockLevel
from app.models.user import User
from app.services import audit_service
from app.services.notification.events import Audience, Event, emit_safe

LOW_STOCK_THRESHOLD = 3


# ---------------------------------------------------------------------------
# Serial-tracked inventory items — the source of truth for stock (SOW §12/§13).
# Product.current_stock (HO) and StockLevel.quantity (franchise) are denormalized
# caches kept in sync with the count of in_stock items via _sync_cache().
# ---------------------------------------------------------------------------
def _owner_clause(owner_franchise_id: uuid.UUID | None):
    if owner_franchise_id is None:
        return InventoryItem.owner_franchise_id.is_(None)
    return InventoryItem.owner_franchise_id == owner_franchise_id


async def _count_available(
    db: AsyncSession, owner_franchise_id: uuid.UUID | None, product_id: uuid.UUID
) -> int:
    n = await db.scalar(
        select(func.count())
        .select_from(InventoryItem)
        .where(
            InventoryItem.product_id == product_id,
            InventoryItem.status == InventoryStatus.IN_STOCK.value,
            _owner_clause(owner_franchise_id),
        )
    )
    return int(n or 0)


async def _set_stock(
    db: AsyncSession, franchise_id: uuid.UUID, product_id: uuid.UUID, quantity: int
) -> StockLevel:
    """Set a franchise's cached on-hand for a product to an absolute value."""
    sl = await db.scalar(
        select(StockLevel).where(
            StockLevel.franchise_id == franchise_id,
            StockLevel.product_id == product_id,
        )
    )
    if sl is None:
        sl = StockLevel(franchise_id=franchise_id, product_id=product_id, quantity=0)
        db.add(sl)
    sl.quantity = quantity
    return sl


async def sync_cache(
    db: AsyncSession, owner_franchise_id: uuid.UUID | None, product_id: uuid.UUID
) -> None:
    """Recompute the denormalized stock cache for (owner, product) from items."""
    count = await _count_available(db, owner_franchise_id, product_id)
    if owner_franchise_id is None:
        product = await db.get(Product, product_id)
        if product is not None:
            product.current_stock = count
    else:
        await _set_stock(db, owner_franchise_id, product_id, count)


def _norm_serial(s: str | None) -> str:
    return (s or "").strip().lower()


def assert_batch_serials_unique(
    serials: Iterable[str | None], *, label: str = "Serial"
) -> None:
    """Reject the same serial appearing twice in one submitted batch (trimmed,
    case-insensitive). Blank entries are ignored."""
    seen: set[str] = set()
    for s in serials:
        key = _norm_serial(s)
        if not key:
            continue
        if key in seen:
            raise ValidationError(f"Duplicate {label.lower()} {s.strip()} in this submission")
        seen.add(key)


async def assert_serials_unique(
    db: AsyncSession,
    serials: Iterable[str | None] = (),
    *,
    vendor_serials: Iterable[str | None] = (),
    product_id: uuid.UUID | None = None,
    exclude_item_ids: Iterable[uuid.UUID] = (),
) -> None:
    """Single guard for serial uniqueness on every write path (UAT: a serial must not
    be accepted twice). Application-level only — there is no DB unique constraint
    because legacy rows may already contain duplicates.

    * UPS4ME serials: unique within the batch AND across every InventoryItem.
    * Vendor serials: unique within the batch AND across items of the SAME product
      (different vendors' products may legitimately reuse a vendor serial).
    ``exclude_item_ids`` skips the unit(s) being (re)stamped themselves."""
    serials = [s for s in serials if _norm_serial(s)]
    vendor_serials = [s for s in vendor_serials if _norm_serial(s)]
    assert_batch_serials_unique(serials, label="Serial")
    assert_batch_serials_unique(vendor_serials, label="Vendor serial")
    excluded = [i for i in exclude_item_ids if i is not None]

    if serials:
        stmt = select(InventoryItem.ups4me_serial).where(
            func.lower(func.trim(InventoryItem.ups4me_serial)).in_(
                {_norm_serial(s) for s in serials}
            )
        )
        if excluded:
            stmt = stmt.where(InventoryItem.id.notin_(excluded))
        hit = await db.scalar(stmt.limit(1))
        if hit is not None:
            raise ConflictError(f"Serial {hit.strip()} is already registered")

    if vendor_serials and product_id is not None:
        stmt = select(InventoryItem.vendor_serial).where(
            InventoryItem.product_id == product_id,
            func.lower(func.trim(InventoryItem.vendor_serial)).in_(
                {_norm_serial(s) for s in vendor_serials}
            ),
        )
        if excluded:
            stmt = stmt.where(InventoryItem.id.notin_(excluded))
        hit = await db.scalar(stmt.limit(1))
        if hit is not None:
            raise ConflictError(
                f"Vendor serial {hit.strip()} is already registered for this product"
            )


async def create_items(
    db: AsyncSession,
    *,
    product: Product,
    owner_franchise_id: uuid.UUID | None,
    units: list[dict],
    source_purchase_order_id: uuid.UUID | None = None,
) -> list[InventoryItem]:
    """Create one in_stock InventoryItem per unit. Each unit dict: {ups4me_serial, vendor_serial}."""
    await assert_serials_unique(
        db,
        [u.get("ups4me_serial") for u in units],
        vendor_serials=[u.get("vendor_serial") for u in units],
        product_id=product.id,
    )
    created: list[InventoryItem] = []
    for u in units:
        item = InventoryItem(
            product_id=product.id,
            product_name=product.name,
            ups4me_serial=(u.get("ups4me_serial") or None),
            vendor_serial=(u.get("vendor_serial") or None),
            owner_franchise_id=owner_franchise_id,
            status=InventoryStatus.IN_STOCK.value,
            vendor_warranty_months=product.vendor_warranty_months,
            source_purchase_order_id=source_purchase_order_id,
        )
        db.add(item)
        created.append(item)
    return created


async def available_items(
    db: AsyncSession,
    owner_franchise_id: uuid.UUID | None,
    product_id: uuid.UUID,
    *,
    limit: int | None = None,
) -> list[InventoryItem]:
    stmt = (
        select(InventoryItem)
        .where(
            InventoryItem.product_id == product_id,
            InventoryItem.status == InventoryStatus.IN_STOCK.value,
            _owner_clause(owner_franchise_id),
        )
        # Always consume TAGGED stock (has a UPS4ME serial) before untagged, so
        # serialised units leave first and untagged stock lingers for later tagging.
        .order_by(InventoryItem.ups4me_serial.is_(None), InventoryItem.created_at)
    )
    if limit is not None:
        stmt = stmt.limit(limit)
    return list(await db.scalars(stmt))


async def counts_by_product(
    db: AsyncSession, owner_franchise_id: uuid.UUID | None
) -> dict[uuid.UUID, int]:
    rows = await db.execute(
        select(InventoryItem.product_id, func.count())
        .where(
            InventoryItem.status == InventoryStatus.IN_STOCK.value,
            _owner_clause(owner_franchise_id),
        )
        .group_by(InventoryItem.product_id)
    )
    return {pid: int(cnt) for pid, cnt in rows.all() if pid is not None}


async def list_items(
    db: AsyncSession,
    actor: User,
    *,
    product_id: uuid.UUID | None = None,
    status: str | None = None,
    search: str | None = None,
    tagged: bool | None = None,
    page: int = 1,
    page_size: int = 100,
) -> tuple[list[InventoryItem], int]:
    """Serial-aware unit list. HO/warehouse see HO-owned units; franchise roles their own."""
    owner_id = None if is_ho_role(actor.role) else actor.franchise_id
    stmt = select(InventoryItem).where(_owner_clause(owner_id))
    if product_id is not None:
        stmt = stmt.where(InventoryItem.product_id == product_id)
    if status:
        stmt = stmt.where(InventoryItem.status == status)
    else:
        # Default view = units the owner currently HOLDS. Terminal statuses (sold to a
        # customer / returned to HO) are no longer stock and must never appear here.
        stmt = stmt.where(
            InventoryItem.status.notin_(
                [InventoryStatus.SOLD.value, InventoryStatus.RETURNED.value]
            )
        )
    if tagged is True:
        stmt = stmt.where(InventoryItem.ups4me_serial.is_not(None))
    elif tagged is False:
        stmt = stmt.where(InventoryItem.ups4me_serial.is_(None))
    if search:
        like = f"%{search}%"
        stmt = stmt.where(
            (InventoryItem.ups4me_serial.ilike(like))
            | (InventoryItem.vendor_serial.ilike(like))
            | (InventoryItem.product_name.ilike(like))
        )
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(InventoryItem.product_name, InventoryItem.created_at).limit(
        page_size
    ).offset((page - 1) * page_size)
    return list(await db.scalars(stmt)), int(total or 0)


# Statuses in which a unit still physically belongs to the actor and may be tagged.
_TAGGABLE_STATUSES = (
    InventoryStatus.IN_STOCK.value,
    InventoryStatus.RESERVED.value,
    InventoryStatus.IN_TRANSIT.value,
)


async def untagged_summary(db: AsyncSession, actor: User) -> list[dict]:
    """Untagged (no UPS4ME serial) in_stock units the actor owns, grouped by product."""
    owner_id = None if is_ho_role(actor.role) else actor.franchise_id
    rows = await db.execute(
        select(InventoryItem.product_id, InventoryItem.product_name, func.count())
        .where(
            InventoryItem.status == InventoryStatus.IN_STOCK.value,
            InventoryItem.ups4me_serial.is_(None),
            _owner_clause(owner_id),
        )
        .group_by(InventoryItem.product_id, InventoryItem.product_name)
        .order_by(InventoryItem.product_name)
    )
    return [
        {"product_id": pid, "product_name": name, "count": int(cnt)}
        for pid, name, cnt in rows.all()
    ]


async def tag_item(
    db: AsyncSession, actor: User, item_id: uuid.UUID, ups4me_serial: str, vendor_serial: str | None
) -> InventoryItem:
    """Assign a UPS4ME serial (and optional vendor serial) to one untagged unit the
    actor owns. Idempotently no-ops nothing — it only tags an as-yet-untagged unit."""
    item = await db.get(InventoryItem, item_id)
    if item is None:
        raise NotFoundError("Inventory unit not found")
    owner_id = None if is_ho_role(actor.role) else actor.franchise_id
    if item.owner_franchise_id != owner_id:
        raise ValidationError("This unit is not in your inventory")
    if item.status not in _TAGGABLE_STATUSES:
        raise ValidationError("Only stocked or in-transit units can be serialised")
    serial = (ups4me_serial or "").strip()
    if not serial:
        raise ValidationError("A UPS4ME serial is required")
    if (item.ups4me_serial or "").strip():
        raise ValidationError("This unit is already serialised")
    vendor = (vendor_serial or "").strip() or None
    await assert_serials_unique(
        db, [serial], vendor_serials=[vendor], product_id=item.product_id,
        exclude_item_ids=[item.id],
    )
    item.ups4me_serial = serial
    item.vendor_serial = vendor
    await db.commit()
    await db.refresh(item)
    return item


# Roles that may flag a unit in their own inventory as faulty/damaged. The router
# gates on INVENTORY_READ; this role list + the ownership check below are the real
# guard (warehouse side → HO-owned units, franchise side → own franchise's units).
FAULTY_MARK_ROLES: frozenset[Role] = frozenset(
    {
        Role.ADMIN,
        Role.WAREHOUSE_MANAGER,
        Role.WAREHOUSE_EXECUTIVE,
        Role.FRANCHISE_MANAGER,
        Role.FRANCHISE_EXECUTIVE,
        Role.SHOP_EXECUTIVE,
    }
)
_FAULTY_MARKABLE = (InventoryStatus.IN_STOCK.value, InventoryStatus.RETURNED.value)


async def mark_faulty(
    db: AsyncSession, actor: User, item_id: uuid.UUID, reason: str
) -> InventoryItem:
    """Register a held unit as Faulty/Damaged — it drops out of available stock (only
    in_stock counts) until fixed or discarded from the Faulty list. The reason is kept
    in the audit log (InventoryItem has no notes column)."""
    role = Role(actor.role)
    if role not in FAULTY_MARK_ROLES:
        raise ForbiddenError("You cannot mark units as faulty")
    item = await db.get(InventoryItem, item_id)
    if item is None:
        raise NotFoundError("Inventory unit not found")
    if role != Role.ADMIN:
        if item.owner_franchise_id is None:
            if not is_ho_role(role):
                raise ForbiddenError("This unit is not in your inventory")
        elif item.owner_franchise_id != actor.franchise_id:
            raise ForbiddenError("This unit is not in your inventory")
    if item.status not in _FAULTY_MARKABLE:
        raise ValidationError("Only in-stock or returned units can be marked faulty")
    # Faulty units are tracked individually through repair, so they need an
    # identity: an untagged unit is just a count and cannot be followed.
    if not item.ups4me_serial:
        raise ValidationError(
            "Only tagged (serialised) units can be marked faulty — tag this unit first"
        )
    reason = (reason or "").strip()
    if not reason:
        raise ValidationError("A reason is required")
    prev = item.status
    item.status = InventoryStatus.FAULTY.value
    await db.flush()
    if item.product_id:
        await sync_cache(db, item.owner_franchise_id, item.product_id)
    await audit_service.record(
        db,
        actor,
        "inventory.mark_faulty",
        "inventory_item",
        item.id,
        franchise_id=item.owner_franchise_id,
        status_from=prev,
        status_to=item.status,
        summary=f"{item.product_name} ({item.ups4me_serial or 'untagged'}) marked faulty: {reason}",
        meta={"reason": reason},
    )
    await db.commit()
    await db.refresh(item)
    return item


async def stock_overview(db: AsyncSession, actor: User, *, search: str | None = None):
    """Per-product on-hand overview for the actor's owner scope (HO warehouse or a
    franchise): the complete stock — in-stock tagged + in-stock untagged + faulty.
    One row per product; the client expands a row to browse its tagged units."""
    from app.schemas.inventory import StockOverviewRow

    owner_id = None if is_ho_role(actor.role) else actor.franchise_id
    in_stock = InventoryStatus.IN_STOCK.value
    faulty = InventoryStatus.FAULTY.value
    tagged_c = func.sum(
        case((and_(InventoryItem.status == in_stock, InventoryItem.ups4me_serial.is_not(None)), 1), else_=0)
    )
    untagged_c = func.sum(
        case((and_(InventoryItem.status == in_stock, InventoryItem.ups4me_serial.is_(None)), 1), else_=0)
    )
    faulty_c = func.sum(case((InventoryItem.status == faulty, 1), else_=0))
    stmt = (
        select(
            InventoryItem.product_id,
            InventoryItem.product_name,
            func.max(Product.code),
            tagged_c,
            untagged_c,
            faulty_c,
        )
        .outerjoin(Product, Product.id == InventoryItem.product_id)
        .where(InventoryItem.status.in_([in_stock, faulty]), _owner_clause(owner_id))
        .group_by(InventoryItem.product_id, InventoryItem.product_name)
        .order_by(InventoryItem.product_name)
    )
    if search:
        like = f"%{search}%"
        stmt = stmt.where(
            (InventoryItem.product_name.ilike(like)) | (Product.code.ilike(like))
        )
    rows = (await db.execute(stmt)).all()
    return [
        StockOverviewRow(
            product_id=pid,
            product_name=name,
            product_code=code,
            tagged=int(t or 0),
            untagged=int(u or 0),
            faulty=int(f or 0),
            total=int((t or 0) + (u or 0) + (f or 0)),
        )
        for pid, name, code, t, u, f in rows
    ]


async def list_stock(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 100,
    search: str | None = None,
    low_stock: int | None = None,
) -> tuple[list[StockLevel], int]:
    stmt = scope_query(select(StockLevel), StockLevel, actor).join(
        Product, Product.id == StockLevel.product_id
    )
    if search:
        like = f"%{search}%"
        stmt = stmt.where((Product.name.ilike(like)) | (Product.code.ilike(like)))
    rows = list(await db.scalars(stmt.order_by(Product.name)))
    # The StockLevel cache drifts (a dispatch path bumps it without backing units, and
    # it isn't decremented on every sale — it can even go negative). Show the TRUTH by
    # overwriting each row's quantity with the live IN_STOCK unit count, and drop rows
    # that have no real stock. (Display-only; not persisted here.)
    fids = {sl.franchise_id for sl in rows}
    owners = [fid for fid in fids if fid is not None]
    owner_filter = InventoryItem.owner_franchise_id.in_(owners) if owners else None
    if None in fids:
        none_filter = InventoryItem.owner_franchise_id.is_(None)
        owner_filter = or_(owner_filter, none_filter) if owner_filter is not None else none_filter
    live: dict = {}
    if owner_filter is not None:
        count_rows = await db.execute(
            select(
                InventoryItem.owner_franchise_id,
                InventoryItem.product_id,
                func.count(),
            )
            .where(InventoryItem.status == InventoryStatus.IN_STOCK.value, owner_filter)
            .group_by(InventoryItem.owner_franchise_id, InventoryItem.product_id)
        )
        live = {
            (fid, pid): int(n)
            for fid, pid, n in count_rows.all()
            if pid is not None
        }
    healed = []
    for sl in rows:
        q = live.get((sl.franchise_id, sl.product_id), 0)
        if q <= 0:
            continue
        sl.quantity = q
        if low_stock is not None and q > low_stock:
            continue
        healed.append(sl)
    total = len(healed)
    start = (page - 1) * page_size
    return healed[start:start + page_size], total


async def _upsert_stock(
    db: AsyncSession, franchise_id: uuid.UUID, product_id: uuid.UUID, delta: int
) -> StockLevel:
    """Increment (or decrement) a franchise's on-hand for a product, creating the row."""
    sl = await db.scalar(
        select(StockLevel).where(
            StockLevel.franchise_id == franchise_id,
            StockLevel.product_id == product_id,
        )
    )
    if sl is None:
        sl = StockLevel(franchise_id=franchise_id, product_id=product_id, quantity=0)
        db.add(sl)
    sl.quantity = max(0, sl.quantity + delta)  # never let cached on-hand go negative
    return sl


async def dispatch_to_franchise(db: AsyncSession, actor: User, data) -> list[StockLevel]:
    """Move central warehouse on-hand → a franchise's sellable StockLevel (2-tier)."""
    franchise = await db.get(Franchise, data.franchise_id)
    if franchise is None:
        raise NotFoundError("Franchise not found")
    updated: list[StockLevel] = []
    for item in data.items:
        product = await db.get(Product, item.product_id)
        if product is None:
            raise NotFoundError("Product not found")
        if (product.current_stock or 0) < item.quantity:
            raise ValidationError(
                f"Not enough central stock for {product.name} "
                f"(have {product.current_stock or 0}, need {item.quantity})"
            )
        product.current_stock = (product.current_stock or 0) - item.quantity
        updated.append(await _upsert_stock(db, franchise.id, item.product_id, item.quantity))
    await db.commit()
    for sl in updated:
        await db.refresh(sl)
    await emit_safe(
        event=Event.STOCK_DISPATCHED,
        context={
            "message": f"{len(updated)} product(s) dispatched to {franchise.name}.",
            "category": "inventory",
            "data": {"franchise_id": str(franchise.id)},
        },
        audience=Audience(franchise_id=str(franchise.id)),
    )
    return updated


async def demand(db: AsyncSession, actor: User, *, threshold: int = LOW_STOCK_THRESHOLD):
    """Fulfilment view: central items running low + franchise stock that is low/negative
    (i.e. needs a dispatch). Warehouse/HO see all; franchise roles see their own. The
    low-stock threshold is caller-configurable (the warehouse tunes it live)."""
    from app.schemas.inventory import DemandFranchiseRow, DemandOut, DemandProductRow

    # Central warehouse stock is HO-only data — never expose it to franchise roles
    # (they only need their own franchise's low stock, below).
    central_low: list[DemandProductRow] = []
    if is_ho_role(actor.role):
        central_rows = (
            await db.execute(
                select(Product.id, Product.name, Product.current_stock)
                .where(
                    Product.is_active.is_(True),
                    Product.archived_at.is_(None),
                    Product.current_stock <= threshold,
                )
                .order_by(Product.current_stock)
            )
        ).all()
        central_low = [
            DemandProductRow(product_id=pid, product_name=name, central_stock=int(stock or 0))
            for pid, name, stock in central_rows
        ]

    fr_stmt = (
        scope_query(select(StockLevel), StockLevel, actor)
        .join(Product, Product.id == StockLevel.product_id)
        .join(Franchise, Franchise.id == StockLevel.franchise_id)
        .where(StockLevel.quantity <= threshold)
        .add_columns(Product.name, Franchise.name)
        .order_by(StockLevel.quantity)
    )
    franchise_low = [
        DemandFranchiseRow(
            franchise_id=sl.franchise_id,
            franchise_name=fr_name,
            product_id=sl.product_id,
            product_name=prod_name,
            on_hand=sl.quantity,
        )
        for sl, prod_name, fr_name in (await db.execute(fr_stmt)).all()
    ]
    return DemandOut(central_low=central_low, franchise_low=franchise_low)


# --- Per-unit evidence (label + product photo) ------------------------------
# Both are OPTIONAL: serialising a unit never blocks on a photo. At most one of
# each kind per unit, so re-uploading replaces rather than piles up.
async def add_item_media(db: AsyncSession, actor: User, item_id: uuid.UUID, data):
    from app.models.inventory_item_media import InventoryItemMedia, InventoryItemMediaKind
    from app.services.installation_service import (
        _ALLOWED_MEDIA_TYPES,
        _MAX_MEDIA_BYTES,
        _sniff_image,
    )

    item = await _owned_item(db, actor, item_id)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Uploaded data is not a valid PNG/JPEG/WEBP image")

    kind = InventoryItemMediaKind(data.kind)
    existing = await db.scalar(
        select(InventoryItemMedia).where(
            InventoryItemMedia.inventory_item_id == item.id,
            InventoryItemMedia.kind == kind.value,
        )
    )
    if existing is not None:
        existing.content_type, existing.data, existing.created_by_id = ctype, raw, actor.id
        await db.commit()
        await db.refresh(existing)
        return existing
    media = InventoryItemMedia(
        inventory_item_id=item.id, kind=kind.value, content_type=ctype,
        data=raw, created_by_id=actor.id,
    )
    db.add(media)
    await db.commit()
    await db.refresh(media)
    return media


async def list_item_media(db: AsyncSession, actor: User, item_id: uuid.UUID):
    from app.models.inventory_item_media import InventoryItemMedia

    item = await _owned_item(db, actor, item_id)
    return list(
        await db.scalars(
            select(InventoryItemMedia)
            .where(InventoryItemMedia.inventory_item_id == item.id)
            .order_by(InventoryItemMedia.kind)
        )
    )


async def get_item_media(db: AsyncSession, actor: User, item_id: uuid.UUID, media_id: uuid.UUID):
    from app.models.inventory_item_media import InventoryItemMedia

    item = await _owned_item(db, actor, item_id)
    media = await db.get(InventoryItemMedia, media_id)
    if media is None or media.inventory_item_id != item.id:
        raise NotFoundError("Photo not found")
    return media


async def _owned_item(db: AsyncSession, actor: User, item_id: uuid.UUID) -> InventoryItem:
    """The unit, scoped the same way marking it faulty is."""
    item = await db.get(InventoryItem, item_id)
    if item is None:
        raise NotFoundError("Inventory unit not found")
    role = Role(actor.role)
    if role != Role.ADMIN:
        if item.owner_franchise_id is None:
            if not is_ho_role(role):
                raise ForbiddenError("This unit is not in your inventory")
        elif item.owner_franchise_id != actor.franchise_id:
            raise ForbiddenError("This unit is not in your inventory")
    return item
