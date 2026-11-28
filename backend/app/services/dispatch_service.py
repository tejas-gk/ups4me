"""Dispatch orders (SOW §13): HO warehouse → franchisee serial-tracked stock transfer.

One entity with an optional request stage: a franchisee raises a request (limited to
requested items); the warehouse fulfils it by picking exact serial-tracked units (or
auto-picking), which reserves HO stock; then dispatches (evidence) and the franchisee
receives (evidence) — landing the units in the franchisee's inventory. The warehouse
can also create a direct dispatch (no request, any items)."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Role
from app.deps.scoping import assert_can_access, attach_franchise_names, scope_query
from app.models.dispatch_media import DispatchMedia, DispatchMediaKind
from app.models.dispatch_order import DispatchOrder, DispatchOrderLine, DispatchStatus
from app.models.franchise import Franchise
from app.models.inventory_item import InventoryItem, InventoryStatus
from app.models.product import Product
from app.models.user import User
from app.services import (
    assignment,
    audit_service,
    code_service,
    inventory_service,
    procurement_service,
)
from app.services.installation_service import (
    _ALLOWED_MEDIA_TYPES,
    _MAX_MEDIA_BYTES,
    _sniff_image,
)
from app.services.notification.events import Audience, Event, emit_safe

MIN_SHIPMENT_PHOTOS = 2
MIN_POD_PHOTOS = 2


def _now() -> datetime:
    return datetime.now(timezone.utc)


async def _next_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "dispatch", franchise_id=franchise_id)


async def list_orders(
    db: AsyncSession, actor: User, *, status: str | None = None, page: int = 1, page_size: int = 50
) -> tuple[list[DispatchOrder], int]:
    stmt = scope_query(select(DispatchOrder), DispatchOrder, actor)
    if status:
        stmt = stmt.where(DispatchOrder.status == status)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(DispatchOrder.created_at.desc()).limit(page_size).offset((page - 1) * page_size)
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    return items, int(total or 0)


async def get_order(db: AsyncSession, actor: User, dispatch_id: uuid.UUID) -> DispatchOrder:
    do = await db.get(DispatchOrder, dispatch_id)
    if not do:
        raise NotFoundError("Dispatch order not found")
    assert_can_access(do.franchise_id, actor)
    return do


async def list_items(db: AsyncSession, dispatch_id: uuid.UUID) -> list[InventoryItem]:
    return list(
        await db.scalars(
            select(InventoryItem)
            .where(InventoryItem.dispatch_order_id == dispatch_id)
            .order_by(InventoryItem.product_name, InventoryItem.created_at)
        )
    )


# --- Creation ---------------------------------------------------------------
async def _resolve_warehouse(db: AsyncSession, warehouse_id):
    """Validate a chosen source warehouse (reference data only — picking one
    never changes which stock pool the units come from)."""
    if warehouse_id is None:
        return None
    from app.models.warehouse import Warehouse

    warehouse = await db.get(Warehouse, warehouse_id)
    if warehouse is None:
        raise ValidationError("Warehouse not found")
    return warehouse.id


async def create_request(db: AsyncSession, actor: User, data) -> DispatchOrder:
    """Franchisee requests stock from HO. Fulfilment is limited to requested items."""
    if actor.franchise_id is None:
        raise ValidationError("Only a franchise can request stock from the warehouse")
    lines: list[DispatchOrderLine] = []
    for ln in data.lines:
        product = await db.get(Product, ln.product_id)
        lines.append(
            DispatchOrderLine(
                product_id=ln.product_id,
                product_name=product.name if product else "Product",
                requested_qty=ln.quantity,
                fulfilled_qty=0,
            )
        )
    do = DispatchOrder(
        dispatch_number=await _next_number(db, actor.franchise_id),
        franchise_id=actor.franchise_id,
        status=DispatchStatus.REQUESTED.value,
        requested_by_id=actor.id,
        data={"note": data.note} if getattr(data, "note", None) else {},
        lines=lines,
    )
    db.add(do)
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_REQUESTED,
        context={
            "message": f"Franchise stock request {do.dispatch_number} awaiting fulfilment.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(),
    )
    return do


# --- Per-unit serial sheet + lock (mirrors the order Products box) ---------------
async def get_serial_sheet(db: AsyncSession, actor: User, dispatch_id: uuid.UUID) -> dict:
    """One row per requested line with `requested_qty` unit slots, the HO tagged/untagged
    stock options per product, pre-filled from any units already reserved to this
    dispatch. `locked` once the dispatch leaves the 'requested' state (the goods are
    committed); `complete` when every requested unit has an assigned unit."""
    do = await get_order(db, actor, dispatch_id)
    reserved_by_product: dict[uuid.UUID, list[InventoryItem]] = {}
    for it in await list_items(db, dispatch_id):
        if it.product_id is not None:
            reserved_by_product.setdefault(it.product_id, []).append(it)
    out_lines = []
    complete = True
    for ln in do.lines:
        avail = (
            await inventory_service.available_items(db, None, ln.product_id, limit=200)
            if ln.product_id else []
        )
        available_tagged = [
            {"ups4me_serial": i.ups4me_serial, "vendor_serial": i.vendor_serial}
            for i in avail if i.ups4me_serial
        ]
        untagged_available = sum(1 for i in avail if not i.ups4me_serial)
        reserved = reserved_by_product.get(ln.product_id, [])
        units = []
        for u in range(ln.requested_qty):
            it = reserved[u] if u < len(reserved) else None
            units.append({
                "unit_index": u,
                "ups4me_serial": it.ups4me_serial if it else None,
                "vendor_serial": it.vendor_serial if it else None,
                "auto": False,
            })
            if it is None:
                complete = False
        out_lines.append({
            "product_id": ln.product_id,
            "product_name": ln.product_name,
            "requested_qty": ln.requested_qty,
            "available_tagged": available_tagged,
            "untagged_available": untagged_available,
            "units": units,
        })
    locked = DispatchStatus(do.status) != DispatchStatus.REQUESTED
    return {"locked": locked, "complete": complete, "lines": out_lines}


async def set_serials(db: AsyncSession, actor: User, dispatch_id: uuid.UUID, data) -> dict:
    """Assign specific HO serial-tracked units to a dispatch's unit slots — a tagged
    match by serial, or stamp an untagged HO unit — reserving them out of HO on-hand.
    When every requested unit is assigned the dispatch LOCKS (requested → approved)."""
    do = await get_order(db, actor, dispatch_id)
    status = DispatchStatus(do.status)
    if status == DispatchStatus.REQUESTED:
        pass  # manager selecting/locking serials before hand-off
    elif status == DispatchStatus.APPROVED and do.assigned_executive_id == actor.id:
        pass  # the assigned executive may change the picked units before shipping
    else:
        raise ConflictError("This dispatch can no longer be edited")
    line_by_product = {ln.product_id: ln for ln in do.lines}
    # The same serial may not be submitted twice in one sheet (UAT).
    inventory_service.assert_batch_serials_unique(u.ups4me_serial for u in data.units)

    touched: set[uuid.UUID] = set()
    # Release any units previously reserved to this dispatch back to HO on-hand.
    for it in await list_items(db, dispatch_id):
        it.status = InventoryStatus.IN_STOCK.value
        it.dispatch_order_id = None
        if it.product_id:
            touched.add(it.product_id)
    await db.flush()

    counts: dict[uuid.UUID, int] = {}
    for u in data.units:
        pid = u.product_id
        if pid is None or pid not in line_by_product:
            continue
        serial = (u.ups4me_serial or "").strip()
        item = None
        if serial:
            item = await db.scalar(
                select(InventoryItem).where(
                    InventoryItem.owner_franchise_id.is_(None),
                    InventoryItem.product_id == pid,
                    InventoryItem.ups4me_serial == serial,
                    InventoryItem.status == InventoryStatus.IN_STOCK.value,
                ).limit(1)
            )
        if item is None:
            item = await db.scalar(
                select(InventoryItem).where(
                    InventoryItem.owner_franchise_id.is_(None),
                    InventoryItem.product_id == pid,
                    InventoryItem.ups4me_serial.is_(None),
                    InventoryItem.status == InventoryStatus.IN_STOCK.value,
                ).order_by(InventoryItem.created_at).limit(1)
            )
            if item is not None and serial:
                # Stamping a NEW serial onto an untagged unit: it must not already
                # be registered on any other unit.
                vendor = (u.vendor_serial or "").strip() or None
                await inventory_service.assert_serials_unique(
                    db, [serial], vendor_serials=[vendor], product_id=pid,
                    exclude_item_ids=[item.id],
                )
                item.ups4me_serial = serial
                item.vendor_serial = vendor
        if item is not None:
            item.status = InventoryStatus.RESERVED.value
            item.dispatch_order_id = do.id
            counts[pid] = counts.get(pid, 0) + 1
            touched.add(pid)

    for pid, n in counts.items():
        ln = line_by_product.get(pid)
        if ln and n > ln.requested_qty:
            raise ValidationError(f"Assigned more units than requested for {ln.product_name}")
    for ln in do.lines:
        ln.fulfilled_qty = counts.get(ln.product_id, 0)
    await db.flush()
    for pid in touched:
        await inventory_service.sync_cache(db, None, pid)

    # Lock the dispatch once every requested unit across all lines is assigned.
    fully = bool(do.lines) and all(
        counts.get(ln.product_id, 0) >= ln.requested_qty for ln in do.lines
    )
    if fully:
        do.approved_by_id = actor.id
        do.status = DispatchStatus.APPROVED.value
    await db.commit()
    await db.refresh(do)
    if fully:
        await emit_safe(
            event=Event.DISPATCH_APPROVED,
            context={
                "message": (
                    f"Dispatch {do.dispatch_number} locked — "
                    f"{sum(counts.values())} unit(s) reserved."
                ),
                "category": "dispatch",
                "data": {"dispatch_id": str(do.id)},
            },
            audience=Audience(franchise_id=str(do.franchise_id)),
        )
    return await get_serial_sheet(db, actor, dispatch_id)


async def _reserve_items(
    db: AsyncSession, do: DispatchOrder, items: list[InventoryItem]
) -> None:
    """Attach picked HO items to the dispatch and reserve them (out of HO on-hand)."""
    touched: set[uuid.UUID] = set()
    for it in items:
        it.status = InventoryStatus.RESERVED.value
        it.dispatch_order_id = do.id
        if it.product_id:
            touched.add(it.product_id)
    await db.flush()
    for pid in touched:
        await inventory_service.sync_cache(db, None, pid)  # HO cache down


def _collect_picked(item_ids: list[uuid.UUID], db_items: list[InventoryItem]) -> dict:
    by_product: dict[uuid.UUID, list[InventoryItem]] = {}
    for it in db_items:
        by_product.setdefault(it.product_id, []).append(it)
    return by_product


async def _load_available_ho_items(
    db: AsyncSession, item_ids: list[uuid.UUID]
) -> list[InventoryItem]:
    if not item_ids:
        return []
    items = list(
        await db.scalars(select(InventoryItem).where(InventoryItem.id.in_(item_ids)))
    )
    for it in items:
        if it.owner_franchise_id is not None or it.status != InventoryStatus.IN_STOCK.value:
            raise ValidationError("A selected unit is not available in HO stock")
    return items


async def fulfill(db: AsyncSession, actor: User, dispatch_id: uuid.UUID, data) -> DispatchOrder:
    """Warehouse fulfils a request: pick exact units (or auto-pick) → reserve → approved."""
    do = await get_order(db, actor, dispatch_id)
    if DispatchStatus(do.status) != DispatchStatus.REQUESTED:
        raise ConflictError("Only a requested dispatch can be fulfilled")
    chosen = await _resolve_warehouse(db, getattr(data, "warehouse_id", None))
    if chosen is not None:
        do.warehouse_id = chosen

    line_by_product = {ln.product_id: ln for ln in do.lines}
    picked: list[InventoryItem] = []

    # Explicit picks first.
    explicit = await _load_available_ho_items(db, data.item_ids)
    for it in explicit:
        if it.product_id not in line_by_product:
            raise ValidationError("A selected unit is not part of this request")
    picked.extend(explicit)

    # Auto-pick the remaining requested qty per line.
    counts: dict[uuid.UUID, int] = {}
    for it in explicit:
        counts[it.product_id] = counts.get(it.product_id, 0) + 1
    if data.auto:
        for ln in do.lines:
            need = ln.requested_qty - counts.get(ln.product_id, 0)
            if need > 0 and ln.product_id:
                avail = await inventory_service.available_items(db, None, ln.product_id, limit=need)
                picked.extend(avail)
                counts[ln.product_id] = counts.get(ln.product_id, 0) + len(avail)

    if not picked:
        raise ValidationError("Pick at least one unit (or enable auto-pick)")

    # Validate per-line ceilings (cannot exceed requested).
    for pid, n in counts.items():
        ln = line_by_product.get(pid)
        if ln and n > ln.requested_qty:
            raise ValidationError(f"Picked more units than requested for {ln.product_name}")

    await _reserve_items(db, do, picked)
    for ln in do.lines:
        ln.fulfilled_qty = counts.get(ln.product_id, 0)
    do.approved_by_id = actor.id
    do.status = DispatchStatus.APPROVED.value
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_APPROVED,
        context={
            "message": f"Dispatch {do.dispatch_number} approved — {len(picked)} unit(s) reserved.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(franchise_id=str(do.franchise_id)),
    )
    return do


async def create_direct(db: AsyncSession, actor: User, data) -> DispatchOrder:
    """Warehouse ships stock to a franchisee with no prior request (any units)."""
    franchise = await db.get(Franchise, data.franchise_id)
    if franchise is None:
        raise NotFoundError("Franchise not found")

    picked: list[InventoryItem] = await _load_available_ho_items(db, data.item_ids)
    counts: dict[uuid.UUID, int] = {}
    names: dict[uuid.UUID, str] = {}
    for it in picked:
        counts[it.product_id] = counts.get(it.product_id, 0) + 1
        names[it.product_id] = it.product_name
    # Auto-pick requested product/qty lines.
    for ln in data.lines:
        avail = await inventory_service.available_items(db, None, ln.product_id, limit=ln.quantity)
        if len(avail) < ln.quantity:
            product = await db.get(Product, ln.product_id)
            raise ValidationError(
                f"Not enough HO stock for {product.name if product else 'product'} "
                f"(have {len(avail)}, need {ln.quantity})"
            )
        picked.extend(avail)
        counts[ln.product_id] = counts.get(ln.product_id, 0) + len(avail)
        product = await db.get(Product, ln.product_id)
        names[ln.product_id] = product.name if product else "Product"
    if not picked:
        raise ValidationError("Select at least one unit to dispatch")

    lines = [
        DispatchOrderLine(
            product_id=pid, product_name=names.get(pid, "Product"),
            requested_qty=n, fulfilled_qty=n,
        )
        for pid, n in counts.items()
    ]
    do = DispatchOrder(
        dispatch_number=await _next_number(db, franchise.id),
        franchise_id=franchise.id,
        status=DispatchStatus.APPROVED.value,
        requested_by_id=actor.id,
        approved_by_id=actor.id,
        warehouse_id=await _resolve_warehouse(db, getattr(data, "warehouse_id", None)),
        data={
            "direct": True,
            **({"note": data.note} if getattr(data, "note", None) else {}),
        },
        lines=lines,
    )
    db.add(do)
    await db.flush()
    await _reserve_items(db, do, picked)
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_SHIPPED,
        context={
            "message": f"Dispatch {do.dispatch_number} created for {franchise.name}.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(franchise_id=str(franchise.id)),
    )
    return do


async def update_request(db: AsyncSession, actor: User, dispatch_id: uuid.UUID, data) -> DispatchOrder:
    """Amend a stock request while it is still awaiting warehouse approval. Once
    approved the units are committed and the request is frozen (item 6)."""
    do = await get_order(db, actor, dispatch_id)
    current = DispatchStatus(do.status)
    if current is not DispatchStatus.REQUESTED:
        raise ConflictError(
            f"This dispatch is already {current.value} — a request can only be "
            "edited while it is awaiting approval."
        )
    if data.lines is not None:
        lines: list[DispatchOrderLine] = []
        for ln in data.lines:
            product = await db.get(Product, ln.product_id)
            lines.append(
                DispatchOrderLine(
                    product_id=ln.product_id,
                    product_name=product.name if product else "Product",
                    requested_qty=ln.quantity,
                    fulfilled_qty=0,
                )
            )
        for stale in list(do.lines):
            await db.delete(stale)
        await db.flush()
        do.lines = lines
    if data.note is not None:
        do.data = {**(do.data or {}), "note": data.note}
    chosen = await _resolve_warehouse(db, getattr(data, "warehouse_id", None))
    if chosen is not None:
        do.warehouse_id = chosen
    await audit_service.record(
        db,
        actor,
        "Edited stock request",
        "dispatch_order",
        do.id,
        franchise_id=do.franchise_id,
        summary=do.dispatch_number,
    )
    await db.commit()
    await db.refresh(do)
    return do


async def cancel(db: AsyncSession, actor: User, dispatch_id: uuid.UUID) -> DispatchOrder:
    """Cancel a dispatch before it is committed; reserved units revert to HO
    on-hand. A franchise REQUEST can be cancelled only while it awaits the
    warehouse's approval. A warehouse-initiated DIRECT dispatch is born
    approved — it never passes an approval step — so it stays cancellable until
    it actually ships."""
    do = await get_order(db, actor, dispatch_id)
    current = DispatchStatus(do.status)
    direct = bool((do.data or {}).get("direct"))
    cancellable = current is DispatchStatus.REQUESTED or (
        direct and current is DispatchStatus.APPROVED
    )
    if not cancellable:
        raise ConflictError(
            f"This dispatch is already {current.value} — it can only be cancelled "
            + ("before it ships." if direct else "while it is awaiting approval.")
        )
    items = await list_items(db, do.id)
    touched: set[uuid.UUID] = set()
    for it in items:
        it.status = InventoryStatus.IN_STOCK.value
        it.dispatch_order_id = None
        if it.product_id:
            touched.add(it.product_id)
    await db.flush()
    for pid in touched:
        await inventory_service.sync_cache(db, None, pid)  # HO cache restored
    do.status = DispatchStatus.CANCELLED.value
    await db.commit()
    await db.refresh(do)
    return do


# --- Media ------------------------------------------------------------------
# Per-kind PHOTO caps — a field that requires N accepts exactly N. Signatures are
# single-capture on the client and are left uncapped so a redo can re-upload.
# Shipment + POD photos are uncapped (min 2 each, no upper limit).
_MEDIA_CAPS: dict[str, int] = {}


async def add_media(db: AsyncSession, actor: User, dispatch_id: uuid.UUID, data) -> DispatchMedia:
    do = await get_order(db, actor, dispatch_id)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Uploaded data is not a valid PNG/JPEG/WEBP image")
    kind = DispatchMediaKind(data.kind)
    cap = _MEDIA_CAPS.get(kind.value)
    if cap is not None and await _media_count(db, do.id, kind) >= cap:
        raise ValidationError(f"At most {cap} {kind.value.replace('_', ' ')}(s) can be added")
    media = DispatchMedia(
        dispatch_order_id=do.id,
        kind=kind.value,
        content_type=ctype,
        caption=data.caption,
        data=raw,
        created_by_id=actor.id,
    )
    db.add(media)
    await db.commit()
    await db.refresh(media)
    return media


async def list_media(db: AsyncSession, actor: User, dispatch_id: uuid.UUID) -> list[DispatchMedia]:
    await get_order(db, actor, dispatch_id)
    return list(
        await db.scalars(
            select(DispatchMedia)
            .where(DispatchMedia.dispatch_order_id == dispatch_id)
            .order_by(DispatchMedia.created_at.asc())
        )
    )


async def get_media(
    db: AsyncSession, actor: User, dispatch_id: uuid.UUID, media_id: uuid.UUID
) -> tuple[bytes, str]:
    await get_order(db, actor, dispatch_id)
    media = await db.get(DispatchMedia, media_id)
    if not media or media.dispatch_order_id != dispatch_id:
        raise NotFoundError("Media not found")
    return media.data, media.content_type


async def _media_count(db: AsyncSession, dispatch_id: uuid.UUID, kind: DispatchMediaKind) -> int:
    n = await db.scalar(
        select(func.count())
        .select_from(DispatchMedia)
        .where(DispatchMedia.dispatch_order_id == dispatch_id, DispatchMedia.kind == kind.value)
    )
    return int(n or 0)


# --- Ship / receive ---------------------------------------------------------
async def mark_dispatched(db: AsyncSession, actor: User, dispatch_id: uuid.UUID, data) -> DispatchOrder:
    do = await get_order(db, actor, dispatch_id)
    if DispatchStatus(do.status) != DispatchStatus.APPROVED:
        raise ConflictError("Only an approved dispatch can be dispatched")
    # The warehouse manager assigns an executive who then ships it.
    if do.assigned_executive_id is None:
        raise ConflictError("Assign a warehouse executive before dispatching this order")
    if do.assigned_executive_id != actor.id:
        raise ForbiddenError("This dispatch is assigned to a different warehouse executive")
    if await _media_count(db, do.id, DispatchMediaKind.SHIPMENT_PHOTO) < MIN_SHIPMENT_PHOTOS:
        raise ValidationError(f"At least {MIN_SHIPMENT_PHOTOS} shipment photos are required")
    do.courier_name = data.courier_name
    do.transporter_name = data.transporter_name
    do.transport_number = data.transport_number
    do.expected_delivery = data.expected_delivery
    do.dispatched_at = _now()
    do.status = DispatchStatus.DISPATCHED.value
    for it in await list_items(db, do.id):
        it.status = InventoryStatus.IN_TRANSIT.value
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_SHIPPED,
        context={
            "message": f"Dispatch {do.dispatch_number} is on its way.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(franchise_id=str(do.franchise_id)),
    )
    return do


async def mark_received(db: AsyncSession, actor: User, dispatch_id: uuid.UUID, data) -> DispatchOrder:
    """Franchisee confirms receipt: units land in the franchisee's inventory."""
    do = await get_order(db, actor, dispatch_id)
    # The franchise manager assigns a franchise executive who then receives it.
    if do.receive_executive_id is None:
        raise ConflictError("Assign a franchise executive to receive this dispatch")
    if do.receive_executive_id != actor.id:
        raise ForbiddenError("This dispatch is assigned to a different franchise executive to receive")
    if DispatchStatus(do.status) != DispatchStatus.DISPATCHED:
        raise ConflictError("Only a dispatched order can be received")
    if await _media_count(db, do.id, DispatchMediaKind.POD_PHOTO) < MIN_POD_PHOTOS:
        raise ValidationError(f"At least {MIN_POD_PHOTOS} proof-of-delivery photos are required")
    if await _media_count(db, do.id, DispatchMediaKind.RECEIVER_SIGNATURE) < 1:
        raise ValidationError("The receiver's signature is required")

    touched: set[uuid.UUID] = set()
    for it in await list_items(db, do.id):
        it.owner_franchise_id = do.franchise_id
        it.status = InventoryStatus.IN_STOCK.value
        if it.product_id:
            touched.add(it.product_id)
    await db.flush()
    for pid in touched:
        await inventory_service.sync_cache(db, do.franchise_id, pid)  # franchise cache up

    do.received_by = data.received_by
    do.damage_report = data.damage_report
    do.receipt_notes = data.receipt_notes
    do.received_at = _now()
    do.status = DispatchStatus.RECEIVED.value
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_RECEIVED,
        context={
            "message": f"Dispatch {do.dispatch_number} received — stock added to inventory.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(),
    )
    return do


# --- Executive assignment: warehouse ships, franchise receives ------------------
async def list_warehouse_executives(db: AsyncSession) -> list[tuple[User, int]]:
    """Warehouse executives (HO pool) + workload — the ship-side picker."""
    return await procurement_service.list_warehouse_executives(db)


async def assign_dispatch_executive(
    db: AsyncSession, actor: User, dispatch_id: uuid.UUID, exec_id: uuid.UUID | None
) -> DispatchOrder:
    """Manager assigns a warehouse executive to ship an APPROVED dispatch."""
    do = await get_order(db, actor, dispatch_id)
    if DispatchStatus(do.status) != DispatchStatus.APPROVED:
        raise ConflictError("Only an approved dispatch can be assigned to an executive")
    if exec_id is None:
        ex = await assignment.least_loaded(
            db, role=Role.WAREHOUSE_EXECUTIVE,
            counter=procurement_service.warehouse_executive_workload_counts, ho_global=True,
        )
        if ex is None:
            raise ValidationError("No active warehouse executive is available")
    else:
        ex = await assignment.resolve_assignee(
            db, exec_id, role=Role.WAREHOUSE_EXECUTIVE, ho_global=True,
            label="warehouse executive",
        )
    do.assigned_executive_id = ex.id
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_EXEC_ASSIGNED,
        context={
            "message": f"Dispatch {do.dispatch_number} was assigned to you to ship.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(user_ids=[str(ex.id)]),
    )
    return do


async def _franchise_receive_workload_counts(
    db: AsyncSession, exec_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Open (dispatched, awaiting-receipt) dispatches assigned per franchise executive."""
    if not exec_ids:
        return {}
    rows = await db.execute(
        select(DispatchOrder.receive_executive_id, func.count())
        .where(
            DispatchOrder.receive_executive_id.in_(exec_ids),
            DispatchOrder.status == DispatchStatus.DISPATCHED.value,
        )
        .group_by(DispatchOrder.receive_executive_id)
    )
    return {uid: n for uid, n in rows.all()}


RECEIVE_EXECUTIVE_ROLES = (Role.FRANCHISE_EXECUTIVE, Role.SHOP_EXECUTIVE)


async def list_franchise_executives(
    db: AsyncSession, actor: User, dispatch_id: uuid.UUID
) -> list[tuple[User, int]]:
    """Franchise/shop executives in the dispatch's destination franchise + workload."""
    do = await get_order(db, actor, dispatch_id)
    pool = await assignment.pool(
        db, role=RECEIVE_EXECUTIVE_ROLES, franchise_id=do.franchise_id
    )
    return await assignment.with_workload(db, pool, _franchise_receive_workload_counts)


async def assign_receive_executive(
    db: AsyncSession, actor: User, dispatch_id: uuid.UUID, exec_id: uuid.UUID | None
) -> DispatchOrder:
    """Franchise manager assigns a franchise executive to receive an incoming dispatch."""
    do = await get_order(db, actor, dispatch_id)
    if DispatchStatus(do.status) not in (DispatchStatus.APPROVED, DispatchStatus.DISPATCHED):
        raise ConflictError("Assign a receiver only once the dispatch is approved or in transit")
    if exec_id is None:
        ex = await assignment.least_loaded(
            db, role=RECEIVE_EXECUTIVE_ROLES,
            counter=_franchise_receive_workload_counts, franchise_id=do.franchise_id,
        )
        if ex is None:
            raise ValidationError("No active franchise/shop executive available in this franchise")
    else:
        ex = await assignment.resolve_assignee(
            db, exec_id, role=RECEIVE_EXECUTIVE_ROLES,
            franchise_id=do.franchise_id, label="franchise or shop executive",
        )
    do.receive_executive_id = ex.id
    await db.commit()
    await db.refresh(do)
    await emit_safe(
        event=Event.DISPATCH_RECEIVE_ASSIGNED,
        context={
            "message": f"Dispatch {do.dispatch_number} was assigned to you to receive.",
            "category": "dispatch",
            "data": {"dispatch_id": str(do.id)},
        },
        audience=Audience(user_ids=[str(ex.id)]),
    )
    return do
