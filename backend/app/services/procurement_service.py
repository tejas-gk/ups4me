"""Procurement (SOW §12): a purchase-order funnel — requested → approved →
ordered → (partially_received →) received — where receiving lands stock into the
franchise's inventory. Lines may be received separately and in several goes."""

from __future__ import annotations

import uuid
from datetime import date, datetime, timezone
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Role, is_ho_role
from app.deps.scoping import assert_can_access, resolve_franchise_for_create, scope_query
from app.models.dispatch_order import DispatchOrder, DispatchStatus
from app.models.po_media import POMedia, POMediaKind
from app.models.product import Product
from app.models.purchase_order import PurchaseOrder, PurchaseOrderLine, PurchaseOrderStatus
from app.models.user import User
from app.models.vendor import Vendor
from app.schemas.purchase_order import PurchaseOrderCreate
from app.services import assignment, audit_service, code_service, inventory_service
from app.services.settings_service import get_gst_rate
from app.services.installation_service import (
    _ALLOWED_MEDIA_TYPES,
    _MAX_MEDIA_BYTES,
    _sniff_image,
)
from app.services.notification.events import Audience, Event, emit_safe

_PO_TRANSITIONS: dict[PurchaseOrderStatus, set[PurchaseOrderStatus]] = {
    PurchaseOrderStatus.REQUESTED: {
        PurchaseOrderStatus.APPROVED,
        PurchaseOrderStatus.REJECTED,
        PurchaseOrderStatus.CANCELLED,
    },
    # A PO can be amended or cancelled only BEFORE financial approval; once
    # approved the commitment stands and it must run through to received —
    # receiving may happen in parts (partially_received) before completing.
    PurchaseOrderStatus.APPROVED: {PurchaseOrderStatus.ORDERED},
    PurchaseOrderStatus.ORDERED: {
        PurchaseOrderStatus.PARTIALLY_RECEIVED,
        PurchaseOrderStatus.RECEIVED,
    },
    PurchaseOrderStatus.PARTIALLY_RECEIVED: {PurchaseOrderStatus.RECEIVED},
    PurchaseOrderStatus.RECEIVED: set(),
    PurchaseOrderStatus.REJECTED: set(),
    PurchaseOrderStatus.CANCELLED: set(),
}


def _now() -> datetime:
    return datetime.now(timezone.utc)


# Statuses in which the assigned warehouse executive still has stock to obtain.
_OBTAINABLE = (PurchaseOrderStatus.ORDERED.value, PurchaseOrderStatus.PARTIALLY_RECEIVED.value)


async def _next_po_number(db: AsyncSession, franchise_id) -> str:
    # Central/HO purchase orders (franchise_id NULL) fall back to the HO-PO prefix.
    return await code_service.next_for(db, "po", franchise_id=franchise_id)


async def list_orders(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    status: str | None = None,
) -> tuple[list[PurchaseOrder], int]:
    stmt = scope_query(select(PurchaseOrder), PurchaseOrder, actor)
    if status:
        stmt = stmt.where(PurchaseOrder.status == status)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(PurchaseOrder.created_at.desc()).limit(page_size).offset((page - 1) * page_size)
    return list(await db.scalars(stmt)), int(total or 0)


async def get_order(db: AsyncSession, actor: User, po_id: uuid.UUID) -> PurchaseOrder:
    po = await db.get(PurchaseOrder, po_id)
    if not po:
        raise NotFoundError("Purchase order not found")
    assert_can_access(po.franchise_id, actor)
    return po


async def _build_po_lines(db: AsyncSession, items) -> tuple[list[PurchaseOrderLine], Decimal]:
    """Line rows + the PO total (taxable, GST-exclusive). Effective input GST%
    per line: the line override → the product's rate → the company-wide rate."""
    company_rate = await get_gst_rate(db)
    total = Decimal("0")
    lines: list[PurchaseOrderLine] = []
    for it in items:
        cost = Decimal(str(it.unit_cost))
        line_total = (cost * it.quantity).quantize(Decimal("0.01"))
        total += line_total
        rate = it.gst_percent
        if rate is None and it.product_id is not None:
            prod = await db.get(Product, it.product_id)
            rate = prod.gst_percent if prod and prod.gst_percent is not None else None
        if rate is None:
            rate = company_rate
        lines.append(
            PurchaseOrderLine(
                product_id=it.product_id,
                description=it.description,
                quantity=it.quantity,
                unit_cost=cost,
                gst_percent=Decimal(rate),
                line_total=line_total,
            )
        )
    return lines, total.quantize(Decimal("0.01"))


async def _resolve_addresses(db: AsyncSession, data, *, vendor) -> tuple[str | None, str | None, "uuid.UUID | None"]:
    """Stamp the source/delivery addresses onto the PO at save time.

    Goods come FROM the vendor, so the source defaults to the vendor's address;
    they are delivered TO a warehouse, so the delivery address is read from the
    chosen warehouse. Both are SNAPSHOTS — editing a vendor or warehouse later
    must not silently rewrite a historical document.
    """
    from app.models.warehouse import Warehouse

    warehouse_id = getattr(data, "warehouse_id", None)
    delivery = getattr(data, "delivery_address", None)
    if warehouse_id is not None:
        warehouse = await db.get(Warehouse, warehouse_id)
        if warehouse is None:
            raise ValidationError("Warehouse not found")
        delivery = warehouse.address or delivery

    same_as_vendor = getattr(data, "source_same_as_vendor", None)
    source = getattr(data, "source_address", None)
    # Only fall back to the vendor's address when no explicit one was typed —
    # the web form sends source_address=null when the box is ticked, while older
    # clients post a typed address with no flag at all and must keep working.
    if same_as_vendor and not source:
        source = vendor.address if vendor else None
    return source, delivery, warehouse_id


async def create_order(db: AsyncSession, actor: User, data: PurchaseOrderCreate) -> PurchaseOrder:
    # HO warehouse vendor POs are HO-owned (franchise_id NULL → procure into central
    # inventory). Franchise-role callers stay scoped to their own franchise (legacy).
    franchise_id = resolve_franchise_for_create(actor.role, data.franchise_id, actor)

    lines, total = await _build_po_lines(db, data.lines)
    vendor = await db.get(Vendor, data.vendor_id) if data.vendor_id is not None else None
    if data.vendor_id is not None and vendor is None:
        raise ValidationError("Vendor not found")
    source, delivery, warehouse_id = await _resolve_addresses(db, data, vendor=vendor)

    po = PurchaseOrder(
        franchise_id=franchise_id,
        po_number=await _next_po_number(db, franchise_id),
        vendor_id=data.vendor_id,
        warehouse_id=warehouse_id,
        status=PurchaseOrderStatus.REQUESTED.value,
        total_amount=total,
        source_address=source,
        delivery_address=delivery,
        notes=data.notes,
        expected_delivery_on=data.expected_delivery_on,
        created_by_id=actor.id,
        lines=lines,
    )
    db.add(po)
    await db.commit()
    await db.refresh(po)

    await emit_safe(
        event=Event.PROCUREMENT_RAISED,
        context={
            "message": f"Purchase order {po.po_number} (₹{po.total_amount}) needs approval.",
            "category": "procurement",
            "data": {"purchase_order_id": str(po.id), "po_number": po.po_number},
        },
        audience=Audience(),
    )
    return po


async def update_order(db: AsyncSession, actor: User, po_id: uuid.UUID, data) -> PurchaseOrder:
    """Amend a PO while it is still awaiting approval. Once it has been approved
    the order is a financial commitment and is frozen (item 6)."""
    po = await get_order(db, actor, po_id)
    current = PurchaseOrderStatus(po.status)
    if current is not PurchaseOrderStatus.REQUESTED:
        raise ConflictError(
            f"This purchase order is already {current.value} — a PO can only be "
            "edited while it is awaiting approval."
        )
    for field in ("notes", "expected_delivery_on"):
        value = getattr(data, field, None)
        if value is not None:
            setattr(po, field, value)
    # Re-stamp the addresses from the (possibly changed) warehouse / vendor.
    source, delivery, warehouse_id = await _resolve_addresses(
        db, data, vendor=await db.get(Vendor, po.vendor_id) if po.vendor_id else None
    )
    if warehouse_id is not None:
        po.warehouse_id = warehouse_id
    if source is not None:
        po.source_address = source
    if delivery is not None:
        po.delivery_address = delivery
    if data.lines is not None:
        lines, total = await _build_po_lines(db, data.lines)
        for stale in list(po.lines):
            await db.delete(stale)
        await db.flush()
        po.lines = lines
        po.total_amount = total
    await audit_service.record(
        db,
        actor,
        "Edited purchase order",
        "purchase_order",
        po.id,
        franchise_id=po.franchise_id,
        summary=po.po_number,
    )
    await db.commit()
    await db.refresh(po)
    return po


async def transition(
    db: AsyncSession, actor: User, po_id: uuid.UUID, to: PurchaseOrderStatus
) -> PurchaseOrder:
    po = await get_order(db, actor, po_id)
    current = PurchaseOrderStatus(po.status)
    if to not in _PO_TRANSITIONS.get(current, set()):
        if to == PurchaseOrderStatus.CANCELLED:
            raise ConflictError(
                f"This purchase order is already {current.value} — a PO can only be "
                "cancelled while it is awaiting approval."
            )
        raise ConflictError(f"Cannot move purchase order from '{current.value}' to '{to.value}'")
    if to in (PurchaseOrderStatus.RECEIVED, PurchaseOrderStatus.PARTIALLY_RECEIVED):
        raise ValidationError("Use the obtain flow (serials + photos) to receive stock")
    if to == PurchaseOrderStatus.ORDERED and po.vendor_id is None:
        raise ValidationError("Assign a vendor before ordering")
    if to == PurchaseOrderStatus.APPROVED:
        po.approved_by_id = actor.id
    po.status = to.value
    await db.commit()
    await db.refresh(po)

    ctx = {
        "message": f"Purchase order {po.po_number} is now {to.value}.",
        "category": "procurement",
        "data": {"purchase_order_id": str(po.id), "po_number": po.po_number},
    }
    if to == PurchaseOrderStatus.APPROVED:
        await emit_safe(
            event=Event.PROCUREMENT_APPROVED, context=ctx,
            audience=Audience(franchise_id=str(po.franchise_id)) if po.franchise_id is not None else Audience(),
        )
    return po


async def order_po(
    db: AsyncSession,
    actor: User,
    po_id: uuid.UUID,
    vendor_id: uuid.UUID | None = None,
    expected_delivery_on: date | None = None,
) -> PurchaseOrder:
    po = await get_order(db, actor, po_id)
    if PurchaseOrderStatus(po.status) != PurchaseOrderStatus.APPROVED:
        raise ConflictError(f"Cannot move purchase order from '{po.status}' to 'ordered'")
    # The manager may set/adjust the expected delivery date while placing the order
    # (omitted → keep the one captured at creation).
    if expected_delivery_on is not None:
        po.expected_delivery_on = expected_delivery_on
        await db.commit()
    # The vendor is fixed when the PO is created and cannot be changed at order
    # time. Only fall back to the supplied vendor when none was set at creation.
    if po.vendor_id is None:
        if vendor_id is None:
            raise ValidationError("Assign a vendor when creating the purchase order")
        if not await db.get(Vendor, vendor_id):
            raise ValidationError("Vendor not found")
        po.vendor_id = vendor_id
        await db.commit()
    result = await transition(db, actor, po_id, PurchaseOrderStatus.ORDERED)
    if po.franchise_id is not None:
        await emit_safe(
            event=Event.PROCUREMENT_ORDERED,
            context={
                "message": f"Purchase order {po.po_number} was placed with the vendor.",
                "category": "procurement",
                "data": {"purchase_order_id": str(po.id), "po_number": po.po_number},
            },
            audience=Audience(franchise_id=str(po.franchise_id)),
        )
    return result


# ---------------------------------------------------------------------------
# Obtain-evidence media (label/product photos + receiver signature)
# ---------------------------------------------------------------------------
# Per-kind PHOTO caps (minimums: 1 label + 2 product photos). Signatures are
# single-capture on the client and are left uncapped so a redo can re-upload.
# Shipment photos are uncapped (min 2, no upper limit); the per-unit label and
# product shots live on the inventory unit now, not here.
_MEDIA_CAPS: dict[str, int] = {}


async def add_media(db: AsyncSession, actor: User, po_id: uuid.UUID, data) -> POMedia:
    po = await get_order(db, actor, po_id)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Uploaded data is not a valid PNG/JPEG/WEBP image")
    kind = POMediaKind(data.kind)
    cap = _MEDIA_CAPS.get(kind.value)
    if cap is not None and await _media_count(db, po.id, kind) >= cap:
        raise ValidationError(f"At most {cap} {kind.value.replace('_', ' ')}(s) can be added")
    media = POMedia(
        purchase_order_id=po.id,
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


async def list_media(db: AsyncSession, actor: User, po_id: uuid.UUID) -> list[POMedia]:
    await get_order(db, actor, po_id)
    return list(
        await db.scalars(
            select(POMedia).where(POMedia.purchase_order_id == po_id).order_by(POMedia.created_at.asc())
        )
    )


async def get_media(
    db: AsyncSession, actor: User, po_id: uuid.UUID, media_id: uuid.UUID
) -> tuple[bytes, str]:
    await get_order(db, actor, po_id)
    media = await db.get(POMedia, media_id)
    if not media or media.purchase_order_id != po_id:
        raise NotFoundError("Media not found")
    return media.data, media.content_type


async def _media_count(db: AsyncSession, po_id: uuid.UUID, kind: POMediaKind) -> int:
    n = await db.scalar(
        select(func.count())
        .select_from(POMedia)
        .where(POMedia.purchase_order_id == po_id, POMedia.kind == kind.value)
    )
    return int(n or 0)


# ---------------------------------------------------------------------------
# Obtain: per-unit serials + acknowledgement → HO inventory items (SOW §12)
# ---------------------------------------------------------------------------
MIN_SHIPMENT_PHOTOS = 2


# --- Warehouse-executive assignment (manager assigns → executive obtains) --------
async def warehouse_executive_workload_counts(
    db: AsyncSession, exec_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Combined live field load per warehouse executive: POs still to obtain
    (ORDERED / PARTIALLY_RECEIVED, assigned) + dispatches still to ship (APPROVED, assigned). Shared by the
    procurement and dispatch pickers so auto-assign balances a warehouse exec's whole
    workload, not one task type."""
    if not exec_ids:
        return {}
    counts: dict[uuid.UUID, int] = {uid: 0 for uid in exec_ids}
    po_rows = await db.execute(
        select(PurchaseOrder.assigned_executive_id, func.count())
        .where(
            PurchaseOrder.assigned_executive_id.in_(exec_ids),
            PurchaseOrder.status.in_(_OBTAINABLE),
        )
        .group_by(PurchaseOrder.assigned_executive_id)
    )
    for uid, n in po_rows.all():
        counts[uid] = counts.get(uid, 0) + n
    d_rows = await db.execute(
        select(DispatchOrder.assigned_executive_id, func.count())
        .where(
            DispatchOrder.assigned_executive_id.in_(exec_ids),
            DispatchOrder.status == DispatchStatus.APPROVED.value,
        )
        .group_by(DispatchOrder.assigned_executive_id)
    )
    for uid, n in d_rows.all():
        counts[uid] = counts.get(uid, 0) + n
    return counts


async def list_warehouse_executives(db: AsyncSession) -> list[tuple[User, int]]:
    """Warehouse executives (HO-global pool) + their live field workload (picker)."""
    pool = await assignment.pool(db, role=Role.WAREHOUSE_EXECUTIVE, ho_global=True)
    return await assignment.with_workload(db, pool, warehouse_executive_workload_counts)


async def assign_obtain_executive(
    db: AsyncSession, actor: User, po_id: uuid.UUID, exec_id: uuid.UUID | None
) -> PurchaseOrder:
    """Manager assigns a warehouse executive to obtain an ORDERED (or partially
    received) purchase order. ``exec_id=None`` auto-assigns the least-loaded
    warehouse executive."""
    po = await get_order(db, actor, po_id)
    if po.status not in _OBTAINABLE:
        raise ConflictError(
            "Only an 'ordered' or 'partially received' purchase order can be assigned for obtaining"
        )
    if exec_id is None:
        ex = await assignment.least_loaded(
            db, role=Role.WAREHOUSE_EXECUTIVE,
            counter=warehouse_executive_workload_counts, ho_global=True,
        )
        if ex is None:
            raise ValidationError("No active warehouse executive is available")
    else:
        ex = await assignment.resolve_assignee(
            db, exec_id, role=Role.WAREHOUSE_EXECUTIVE, ho_global=True,
            label="warehouse executive",
        )
    po.assigned_executive_id = ex.id
    await db.commit()
    await db.refresh(po)
    await emit_safe(
        event=Event.PROCUREMENT_OBTAIN_ASSIGNED,
        context={
            "message": f"Purchase order {po.po_number} was assigned to you to obtain.",
            "category": "procurement",
            "data": {"purchase_order_id": str(po.id), "po_number": po.po_number},
        },
        audience=Audience(user_ids=[str(ex.id)]),
    )
    return po


_ReceiptPlan = list[tuple[PurchaseOrderLine, int, list[dict]]]


def _serial_rows(units) -> list[dict]:
    return [{"ups4me_serial": u.ups4me_serial, "vendor_serial": u.vendor_serial} for u in units]


def _plan_legacy_receipt(po: PurchaseOrder, data) -> _ReceiptPlan:
    """Legacy obtain body (no ``lines``): receive every remaining unit. Optional
    per-unit serials arrive grouped by product and are handed out to that
    product's lines in order."""
    units_by_product: dict[uuid.UUID, list] = {}
    for u in data.units:
        units_by_product.setdefault(u.product_id, []).append(u)
    remaining_by_product: dict[uuid.UUID, int] = {}
    for ln in po.lines:
        if ln.product_id is not None:
            remaining_by_product[ln.product_id] = remaining_by_product.get(ln.product_id, 0) + max(
                ln.quantity - ln.received_qty, 0
            )
    for pid, provided in units_by_product.items():
        expected = remaining_by_product.get(pid, 0)
        if len(provided) != expected:
            raise ValidationError(f"Expected {expected} serial rows for a product, got {len(provided)}")
    plan: _ReceiptPlan = []
    for ln in po.lines:
        remaining = ln.quantity - ln.received_qty
        if remaining <= 0:
            continue
        take: list = []
        if ln.product_id is not None and units_by_product.get(ln.product_id):
            pool = units_by_product[ln.product_id]
            take, units_by_product[ln.product_id] = pool[:remaining], pool[remaining:]
        plan.append((ln, remaining, _serial_rows(take)))
    return plan


def _plan_line_receipt(po: PurchaseOrder, data) -> _ReceiptPlan:
    """Per-line receipt: each entry receives ``quantity`` (<= remaining) units of
    one line, with either no serial rows (untagged) or exactly ``quantity``."""
    by_id = {ln.id: ln for ln in po.lines}
    asked: dict[uuid.UUID, int] = {}
    plan: _ReceiptPlan = []
    for r in data.lines:
        ln = by_id.get(r.line_id)
        if ln is None:
            raise ValidationError("Line does not belong to this purchase order")
        asked[ln.id] = asked.get(ln.id, 0) + r.quantity
        remaining = ln.quantity - ln.received_qty
        if asked[ln.id] > remaining:
            raise ValidationError(f"{ln.description}: only {max(remaining, 0)} unit(s) left to receive")
        if r.units and len(r.units) != r.quantity:
            raise ValidationError(
                f"{ln.description}: expected {r.quantity} serial rows, got {len(r.units)}"
            )
        plan.append((ln, r.quantity, _serial_rows(r.units)))
    if not plan:
        raise ValidationError("Select at least one line to receive")
    return plan


async def obtain_order(db: AsyncSession, actor: User, po_id: uuid.UUID, data) -> PurchaseOrder:
    """Receive (part of) an ordered PO: validate evidence, capture per-unit serials,
    and create serial-tracked inventory items for just the received units.
    Franchise-destined POs land in the destination franchise's inventory; HO POs
    land in central (owner NULL).

    Each line can be received separately and in several goes; the PO is
    PARTIALLY_RECEIVED while anything remains and RECEIVED once every line is
    complete. Evidence (label/product photos + signature) is PO-level and
    cumulative, so it gates the first receipt; later receipts may add more
    photos up to the caps but are not forced to.

    Done by the assigned warehouse executive; "Accepted by" is auto-stamped with the
    executive's own name."""
    # Serialise concurrent receipts of the same PO (received_qty read-modify-write).
    await db.execute(select(PurchaseOrder.id).where(PurchaseOrder.id == po_id).with_for_update())
    po = await get_order(db, actor, po_id)
    if po.status not in _OBTAINABLE:
        raise ConflictError("Only an 'ordered' or 'partially received' purchase order can be obtained")
    # Only the assigned executive obtains (the manager assigns first).
    if po.assigned_executive_id is None:
        raise ConflictError("Assign a warehouse executive before obtaining this stock")
    if po.assigned_executive_id != actor.id:
        raise ForbiddenError("This purchase order is assigned to a different warehouse executive")

    if await _media_count(db, po.id, POMediaKind.SHIPMENT_PHOTO) < MIN_SHIPMENT_PHOTOS:
        raise ValidationError(f"At least {MIN_SHIPMENT_PHOTOS} shipment photos are required")
    if await _media_count(db, po.id, POMediaKind.RECEIVER_SIGNATURE) < 1:
        raise ValidationError("The receiver's signature is required")
    # "Accepted by" is auto = the executive who completed the obtain.
    accepted_by = actor.full_name

    plan = _plan_line_receipt(po, data) if data.lines is not None else _plan_legacy_receipt(po, data)

    touched: set[uuid.UUID] = set()
    receipt_lines: list[dict] = []
    for ln, qty, units in plan:
        if ln.product_id is not None:
            product = await db.get(Product, ln.product_id)
            # Serials are optional at procurement: no rows lands the units UNTAGGED
            # — they can be serialised later at inventory, dispatch, receiving, or
            # (unskippably) at order creation.
            await inventory_service.create_items(
                db,
                product=product,
                owner_franchise_id=po.franchise_id,
                units=units or [{} for _ in range(qty)],
                source_purchase_order_id=po.id,
            )
            touched.add(ln.product_id)
        ln.received_qty = ln.received_qty + qty
        receipt_lines.append({"line_id": str(ln.id), "quantity": qty})

    complete = all(ln.received_qty >= ln.quantity for ln in po.lines)
    obtain = {
        "accepted_by": accepted_by,
        "delivered_by": data.delivered_by,
        "note": data.note,
    }
    receipts = list((po.data or {}).get("receipts") or [])
    receipts.append({**obtain, "at": _now().isoformat(), "lines": receipt_lines})
    po.data = {**(po.data or {}), "obtain": obtain, "receipts": receipts}
    if complete:
        po.received_at = _now()
        po.status = PurchaseOrderStatus.RECEIVED.value
    else:
        po.status = PurchaseOrderStatus.PARTIALLY_RECEIVED.value
    await db.commit()
    # Refresh caches for each product that just landed.
    for pid in touched:
        await inventory_service.sync_cache(db, po.franchise_id, pid)
    await db.commit()
    await db.refresh(po)

    await emit_safe(
        event=Event.STOCK_INWARD,
        context={
            "message": (
                f"Purchase order {po.po_number} obtained — stock added to inventory."
                if complete
                else f"Purchase order {po.po_number} partially received — stock added to inventory."
            ),
            "category": "procurement",
            "data": {"purchase_order_id": str(po.id), "po_number": po.po_number},
        },
        audience=Audience(),
    )
    return po
