"""Order logic: convert an approved quote into an order (SOW §7→§8), track the
post-sale stages, and link the technician installation job."""

from __future__ import annotations

import uuid
from datetime import date, datetime, timedelta, timezone
from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Perm, Role, has_permission
from app.deps.scoping import assert_can_access, attach_franchise_names, scope_query
from app.services import assignment
from app.models.customer import Customer
from app.models.installation import InstallationJob, JobStatus
from app.models.invoice import Invoice, InvoiceStatus
from app.models.lead import Lead
from app.models.order import (
    DeliveryType,
    DispatchStatus,
    InstallStatus,
    Order,
    OrderType,
    PaymentStatus,
)
from app.models.order_media import OrderMedia, OrderMediaKind
from app.models.order_payment import OrderPayment, PaymentType
from app.models.inventory_item import InventoryItem, InventoryStatus
from app.models.order_product_serial import OrderProductSerial
from app.models.product import Product
from app.models.quotation import Quotation, QuotationStatus
from app.models.user import User
from app.schemas.installation import InstallationJobCreate, InstallationJobItemIn
from app.schemas.order import OrderScheduleInstall, OrderStatusUpdate
from app.services import audit_service, code_service, installation_service, inventory_service
from app.services.installation_service import (
    _ALLOWED_MEDIA_TYPES,
    _MAX_MEDIA_BYTES,
    _sniff_image,
)
from app.services.notification.events import Audience, Event, emit_safe

_Q2 = Decimal("0.01")


def _money(v: Decimal) -> Decimal:
    return v.quantize(_Q2, rounding=ROUND_HALF_UP)


async def _next_order_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "order", franchise_id=franchise_id)


async def _ensure_customer(db: AsyncSession, quote: Quotation) -> Customer:
    """Resolve (or create) the customer a quote's order belongs to."""
    # A quote raised for an existing customer binds directly — reuse that record.
    if quote.customer_id:
        existing = await db.get(Customer, quote.customer_id)
        if existing:
            return existing
    if quote.lead_id:
        lead = await db.get(Lead, quote.lead_id)
        if lead and lead.converted_customer_id:
            existing = await db.get(Customer, lead.converted_customer_id)
            if existing:
                return existing
    lead = await db.get(Lead, quote.lead_id) if quote.lead_id else None
    # A lead-linked quote carries the lead's captured address + email onto the
    # new customer (site + billing), so it's never typed again downstream.
    from app.services.lead_service import lead_full_address

    address = lead_full_address(lead) if lead else None
    customer = Customer(
        franchise_id=quote.franchise_id,
        code=await code_service.next_for(db, "customer", franchise_id=quote.franchise_id),
        name=quote.customer_name,
        email=lead.email if lead else None,
        site_address=address,
        billing_address=address,
    )
    db.add(customer)
    await db.flush()
    if lead and lead.converted_customer_id is None:
        lead.converted_customer_id = customer.id
    return customer


async def list_orders(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    payment_status: str | None = None,
    search: str | None = None,
    customer_id: uuid.UUID | None = None,
) -> tuple[list[Order], int]:
    stmt = scope_query(select(Order), Order, actor)
    # A service manager only sees the orders assigned to them.
    if actor.role == Role.SERVICE_MANAGER.value:
        stmt = stmt.where(Order.assigned_service_manager_id == actor.id)
    # A logistics executive only sees the orders whose delivery is assigned to them.
    elif actor.role == Role.LOGISTICS_EXECUTIVE.value:
        stmt = stmt.where(Order.assigned_logistics_executive_id == actor.id)
    if customer_id is not None:
        stmt = stmt.where(Order.customer_id == customer_id)
    if payment_status:
        stmt = stmt.where(Order.payment_status == payment_status)
    if search:
        stmt = stmt.where(Order.customer_name.ilike(f"%{search}%"))
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Order.created_at.desc()).limit(page_size).offset((page - 1) * page_size)
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    return items, int(total or 0)


async def get_order(db: AsyncSession, actor: User, order_id: uuid.UUID) -> Order:
    order = await db.get(Order, order_id)
    if not order:
        raise NotFoundError("Order not found")
    assert_can_access(order.franchise_id, actor)
    # A service manager may only touch the orders assigned to them (404, not 403,
    # so an unassigned order's existence isn't leaked to other service managers).
    if (
        actor.role == Role.SERVICE_MANAGER.value
        and order.assigned_service_manager_id != actor.id
    ):
        raise NotFoundError("Order not found")
    return order


def _assert_order_mutable(order: Order, actor: User) -> None:
    """After an order is transferred to a service manager, its original handler keeps
    read-only visibility but can no longer influence it (SOW hand-off). HO/admin, the
    branch franchisee and the assigned service manager retain control."""
    if not order.transferred:
        return
    if order.assigned_service_manager_id == actor.id:
        return
    if actor.role in (Role.ADMIN.value, Role.HO_EXECUTIVE.value, Role.FRANCHISE_MANAGER.value):
        return
    if order.owner_id == actor.id:
        raise ForbiddenError(
            "This order has been transferred to the service team — you now have "
            "read-only access to it."
        )


async def get_order_detail(db: AsyncSession, actor: User, order_id: uuid.UUID) -> Order:
    """get_order + transient 'last action' fields for the detail view."""
    order = await get_order(db, actor, order_id)
    last = await audit_service.last_action(db, "order", order.id)
    order.last_action = last.action if last else None
    order.last_action_by = (last.meta or {}).get("actor_name") if last else None
    order.last_action_at = last.created_at if last else None
    return order


# --- Per-unit serials → invoice gate (SOW §6) -----------------------------------
async def _live_invoice(db: AsyncSession, order_id: uuid.UUID) -> Invoice | None:
    return await db.scalar(
        select(Invoice).where(
            Invoice.order_id == order_id, Invoice.status != InvoiceStatus.CANCELLED.value
        )
    )


async def _require_invoiced(db: AsyncSession, order: Order) -> None:
    if await _live_invoice(db, order.id) is None:
        raise ConflictError(
            "Define the order's serial numbers and generate the invoice before this step"
        )


async def _quote_lines_for_order(db: AsyncSession, order: Order):
    if order.quotation_id is None:
        return []
    quote = await db.get(Quotation, order.quotation_id)
    return list(quote.lines) if quote else []


async def get_serial_sheet(db: AsyncSession, actor: User, order_id: uuid.UUID) -> dict:
    """The per-unit serial-entry sheet: one row per line, each with `quantity` unit
    slots pre-filled from any saved serials."""
    order = await get_order(db, actor, order_id)
    lines = await _quote_lines_for_order(db, order)
    saved: dict[tuple, OrderProductSerial] = {}
    for s in await db.scalars(
        select(OrderProductSerial).where(OrderProductSerial.order_id == order.id)
    ):
        saved[(s.product_id, s.unit_index)] = s

    out_lines = []
    complete = True
    for ql in lines:
        product = await db.get(Product, ql.product_id) if ql.product_id else None
        own = product.is_own_brand if product else True
        # Available on-hand stock for this product — the Products editor lets the
        # user pick a specific TAGGED serial, or enter a serial on UNTAGGED stock.
        avail = (
            await inventory_service.available_items(
                db, order.franchise_id, ql.product_id, limit=200
            )
            if ql.product_id else []
        )
        available_tagged = [
            {"ups4me_serial": i.ups4me_serial, "vendor_serial": i.vendor_serial}
            for i in avail if i.ups4me_serial
        ]
        untagged_available = sum(1 for i in avail if not i.ups4me_serial)
        sug = iter(avail)
        units = []
        for u in range(ql.quantity):
            s = saved.get((ql.product_id, u))
            if s is not None:
                ups, ven, auto = s.ups4me_serial, s.vendor_serial, False
            else:
                item = next(sug, None)
                ups = item.ups4me_serial if item else None
                ven = item.vendor_serial if item else None
                auto = item is not None
            units.append({
                "unit_index": u,
                "ups4me_serial": ups,
                "vendor_serial": ven,
                "auto": auto,  # suggested from stock (vs saved/manual)
            })
            # The invoice gate counts SAVED serials only (suggestions must be submitted).
            if own and (s is None or not (s.ups4me_serial or "").strip()):
                complete = False
        out_lines.append({
            "product_id": ql.product_id,
            "product_name": ql.description,
            "is_own_brand": own,
            "quantity": ql.quantity,
            # Prices come from the approved quotation, never the ledger.
            "unit_price": float(ql.unit_price),
            "discount_percent": float(ql.discount_percent),
            "gst_percent": float(ql.gst_percent),
            "line_total": float(ql.line_total),
            "available_tagged": available_tagged,
            "untagged_available": untagged_available,
            "units": units,
        })
    invoiced = (await _live_invoice(db, order.id)) is not None
    return {
        "invoiced": invoiced,
        "locked": invoiced,  # products are frozen once the invoice (lock) is generated
        "complete": complete,
        "lines": out_lines,
    }


async def set_serials(db: AsyncSession, actor: User, order_id: uuid.UUID, data) -> dict:
    """Replace the order's per-unit serials, allocating matching serial-tracked units
    from the franchise's stock (with manual override). When every own-brand unit has a
    UPS4ME serial, the sale invoice is generated automatically (carrying those serials)."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    if await _live_invoice(db, order.id) is not None:
        raise ConflictError("The invoice is already generated — serials are locked")
    names = {ql.product_id: ql.description for ql in await _quote_lines_for_order(db, order)}
    # The same serial may not be submitted twice in one sheet (UAT).
    inventory_service.assert_batch_serials_unique(u.ups4me_serial for u in data.units)

    touched: set[uuid.UUID] = set()
    # Release any units previously allocated to this order back to on-hand.
    for it in await db.scalars(
        select(InventoryItem).where(
            InventoryItem.order_id == order.id,
            InventoryItem.status == InventoryStatus.ALLOCATED.value,
        )
    ):
        it.status = InventoryStatus.IN_STOCK.value
        it.order_id = None
        it.customer_id = None
        if it.product_id:
            touched.add(it.product_id)

    for s in await db.scalars(
        select(OrderProductSerial).where(OrderProductSerial.order_id == order.id)
    ):
        await db.delete(s)
    for u in data.units:
        db.add(OrderProductSerial(
            order_id=order.id,
            customer_id=order.customer_id,
            product_id=u.product_id,
            product_name=names.get(u.product_id),
            unit_index=u.unit_index,
            ups4me_serial=(u.ups4me_serial or None),
            vendor_serial=(u.vendor_serial or None),
        ))
    await db.flush()

    # Allocate a stock unit for each provided serial. Preference: an already-tagged
    # unit carrying that serial; otherwise (order creation is the unskippable
    # serialisation point) consume an UNTAGGED unit and stamp the serial onto it —
    # tagging it system-wide. A serial matching no stock is still recorded, just
    # not stock-bound (manual override).
    for u in data.units:
        serial = (u.ups4me_serial or "").strip()
        if not serial or u.product_id is None:
            continue
        item = await db.scalar(
            select(InventoryItem)
            .where(
                InventoryItem.owner_franchise_id == order.franchise_id,
                InventoryItem.product_id == u.product_id,
                InventoryItem.ups4me_serial == serial,
                InventoryItem.status == InventoryStatus.IN_STOCK.value,
            )
            .limit(1)
        )
        if item is None:
            item = await db.scalar(
                select(InventoryItem)
                .where(
                    InventoryItem.owner_franchise_id == order.franchise_id,
                    InventoryItem.product_id == u.product_id,
                    InventoryItem.ups4me_serial.is_(None),
                    InventoryItem.status == InventoryStatus.IN_STOCK.value,
                )
                .order_by(InventoryItem.created_at)
                .limit(1)
            )
            if item is not None:
                # Stamping a NEW serial onto an untagged unit: it must not already
                # be registered on any other unit.
                vendor = (u.vendor_serial or "").strip() or None
                await inventory_service.assert_serials_unique(
                    db, [serial], vendor_serials=[vendor], product_id=u.product_id,
                    exclude_item_ids=[item.id],
                )
                item.ups4me_serial = serial
                item.vendor_serial = vendor
        if item is not None:
            item.status = InventoryStatus.ALLOCATED.value
            item.order_id = order.id
            item.customer_id = order.customer_id
            touched.add(u.product_id)
    await db.flush()
    for pid in touched:
        await inventory_service.sync_cache(db, order.franchise_id, pid)
    await db.commit()

    sheet = await get_serial_sheet(db, actor, order.id)
    if sheet["complete"] and not sheet["invoiced"]:
        from app.schemas.invoice import InvoiceCreate
        from app.services import invoice_service

        await invoice_service.generate_from_order(db, actor, InvoiceCreate(order_id=order.id))
        # The sale is final — allocated units for this order become sold.
        for it in await db.scalars(
            select(InventoryItem).where(
                InventoryItem.order_id == order.id,
                InventoryItem.status == InventoryStatus.ALLOCATED.value,
            )
        ):
            it.status = InventoryStatus.SOLD.value
        await audit_service.record(
            db, actor, "Locked products & generated invoice", "order", order.id,
            franchise_id=order.franchise_id,
        )
        await db.commit()
        sheet = await get_serial_sheet(db, actor, order.id)
    return sheet


# --- Service-manager assignment (post-conversion hand-off) ----------------------
async def _sm_workload_counts(
    db: AsyncSession, sm_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Live workload per service manager = open orders assigned to them + open
    installation jobs on those orders (the jobs they coordinate). Service requests
    carry no per-SM link, so they aren't attributable here."""
    if not sm_ids:
        return {}
    counts: dict[uuid.UUID, int] = {uid: 0 for uid in sm_ids}
    order_rows = await db.execute(
        select(Order.assigned_service_manager_id, func.count())
        .where(
            Order.assigned_service_manager_id.in_(sm_ids),
            Order.installation_status != InstallStatus.COMPLETED.value,
        )
        .group_by(Order.assigned_service_manager_id)
    )
    for uid, n in order_rows.all():
        counts[uid] = counts.get(uid, 0) + n
    job_rows = await db.execute(
        select(Order.assigned_service_manager_id, func.count())
        .select_from(InstallationJob)
        .join(Order, InstallationJob.order_id == Order.id)
        .where(
            Order.assigned_service_manager_id.in_(sm_ids),
            InstallationJob.status.notin_(
                [JobStatus.COMPLETED.value, JobStatus.CANCELLED.value]
            ),
        )
        .group_by(Order.assigned_service_manager_id)
    )
    for uid, n in job_rows.all():
        counts[uid] = counts.get(uid, 0) + n
    return counts


async def _service_manager_pool(db: AsyncSession, franchise_id: uuid.UUID) -> list[User]:
    return await assignment.pool(db, role=Role.SERVICE_MANAGER, franchise_id=franchise_id)


async def _least_loaded_service_manager(
    db: AsyncSession, franchise_id: uuid.UUID
) -> User | None:
    return await assignment.least_loaded(
        db, role=Role.SERVICE_MANAGER, counter=_sm_workload_counts, franchise_id=franchise_id
    )


async def list_service_managers(
    db: AsyncSession, actor: User, order_id: uuid.UUID
) -> list[tuple[User, int]]:
    """Service managers in the order's franchise + their live workload (transfer UI)."""
    order = await get_order(db, actor, order_id)
    return await assignment.with_workload(
        db, await _service_manager_pool(db, order.franchise_id), _sm_workload_counts
    )


async def assign_service_manager(
    db: AsyncSession, actor: User, order_id: uuid.UUID, sm_id: uuid.UUID | None
) -> Order:
    """Transfer the order to a service manager. `sm_id=None` auto-assigns the
    least-loaded one in the franchise. Only available once the order is locked
    (invoiced); the original owner may transfer, but not after it's already handed off."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    await _require_invoiced(db, order)
    if sm_id is None:
        sm = await _least_loaded_service_manager(db, order.franchise_id)
        if sm is None:
            raise ValidationError("No active service manager is available in this franchise")
    else:
        sm = await assignment.resolve_assignee(
            db, sm_id, role=Role.SERVICE_MANAGER,
            franchise_id=order.franchise_id, label="service manager",
        )
    order.assigned_service_manager_id = sm.id
    await audit_service.record(
        db, actor, "Transferred to service manager", "order", order.id,
        franchise_id=order.franchise_id, summary=f"Handed to {sm.full_name}",
    )
    await db.commit()
    await db.refresh(order)
    await emit_safe(
        event=Event.ORDER_SM_ASSIGNED,
        context={
            "message": (
                f"Order {order.order_number} ({order.customer_name}) was assigned to you."
            ),
            "category": "order",
            "data": {"order_id": str(order.id), "order_number": order.order_number},
        },
        audience=Audience(user_ids=[str(sm.id)]),
    )
    return order


# --- Technician workload (rich picker + auto-assign) ----------------------------
async def _active_tech_job_counts(
    db: AsyncSession, tech_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    if not tech_ids:
        return {}
    rows = await db.execute(
        select(InstallationJob.technician_id, func.count())
        .where(
            InstallationJob.technician_id.in_(tech_ids),
            InstallationJob.status.notin_(
                [JobStatus.COMPLETED.value, JobStatus.CANCELLED.value]
            ),
        )
        .group_by(InstallationJob.technician_id)
    )
    return {uid: n for uid, n in rows.all()}


async def _technician_pool(db: AsyncSession, franchise_id: uuid.UUID) -> list[User]:
    return await assignment.pool(db, role=Role.TECHNICIAN, franchise_id=franchise_id)


async def _least_loaded_technician(
    db: AsyncSession, franchise_id: uuid.UUID
) -> User | None:
    return await assignment.least_loaded(
        db, role=Role.TECHNICIAN, counter=_active_tech_job_counts, franchise_id=franchise_id
    )


async def list_technicians(
    db: AsyncSession, actor: User, order_id: uuid.UUID
) -> list[tuple[User, int]]:
    """Technicians in the order's franchise + their live active-job count."""
    order = await get_order(db, actor, order_id)
    return await assignment.with_workload(
        db, await _technician_pool(db, order.franchise_id), _active_tech_job_counts
    )


# --- Logistics-executive assignment (delivery hand-off) -------------------------
async def _logistics_workload_counts(
    db: AsyncSession, exec_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Live workload per logistics executive = orders assigned to them still in an
    open delivery stage (not yet delivered; orders have no cancelled state)."""
    if not exec_ids:
        return {}
    rows = await db.execute(
        select(Order.assigned_logistics_executive_id, func.count())
        .where(
            Order.assigned_logistics_executive_id.in_(exec_ids),
            Order.dispatch_status != DispatchStatus.DELIVERED.value,
        )
        .group_by(Order.assigned_logistics_executive_id)
    )
    return {uid: n for uid, n in rows.all()}


async def list_logistics_executives(
    db: AsyncSession, actor: User, order_id: uuid.UUID
) -> list[tuple[User, int]]:
    """Logistics executives in the order's franchise + their live workload (picker)."""
    order = await get_order(db, actor, order_id)
    pool = await assignment.pool(
        db, role=Role.LOGISTICS_EXECUTIVE, franchise_id=order.franchise_id
    )
    return await assignment.with_workload(db, pool, _logistics_workload_counts)


async def assign_logistics_executive(
    db: AsyncSession, actor: User, order_id: uuid.UUID, exec_id: uuid.UUID | None
) -> Order:
    """Assign a logistics executive to run this order's delivery. ``exec_id=None``
    auto-assigns the least-loaded one in the franchise. Only once invoiced."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    await _require_invoiced(db, order)
    if exec_id is None:
        ex = await assignment.least_loaded(
            db, role=Role.LOGISTICS_EXECUTIVE, counter=_logistics_workload_counts,
            franchise_id=order.franchise_id,
        )
        if ex is None:
            raise ValidationError("No active logistics executive is available in this franchise")
    else:
        ex = await assignment.resolve_assignee(
            db, exec_id, role=Role.LOGISTICS_EXECUTIVE,
            franchise_id=order.franchise_id, label="logistics executive",
        )
    order.assigned_logistics_executive_id = ex.id
    await audit_service.record(
        db, actor, "Assigned logistics executive", "order", order.id,
        franchise_id=order.franchise_id, summary=f"Delivery to {ex.full_name}",
    )
    await db.commit()
    await db.refresh(order)
    await emit_safe(
        event=Event.ORDER_LOGISTICS_ASSIGNED,
        context={
            "message": (
                f"Delivery of order {order.order_number} ({order.customer_name}) "
                f"was assigned to you."
            ),
            "category": "order",
            "data": {"order_id": str(order.id), "order_number": order.order_number},
        },
        audience=Audience(user_ids=[str(ex.id)]),
    )
    return order


def _assert_can_deliver(order: Order, actor: User) -> None:
    """Delivery actions (set-delivery → dispatch → delivered) are open to order
    managers; a logistics executive may act only on the order assigned to them."""
    if has_permission(actor.role, Perm.ORDER_MANAGE):
        return
    if (
        has_permission(actor.role, Perm.ORDER_DELIVER)
        and order.assigned_logistics_executive_id == actor.id
    ):
        return
    raise ForbiddenError(
        "This order's delivery is handled by its assigned logistics executive."
    )


# --- Escalation (customer support flags an in-process order) --------------------
async def escalate_order(
    db: AsyncSession, actor: User, order_id: uuid.UUID, note: str
) -> Order:
    """Customer support flags an in-process order for the handler's attention."""
    order = await get_order(db, actor, order_id)
    await _require_invoiced(db, order)
    if order.dispatch_status == DispatchStatus.DELIVERED.value:
        raise ConflictError("Only an in-process order can be escalated")
    order.escalated = True
    order.escalated_at = datetime.now(timezone.utc)
    order.escalation_note = note
    order.escalated_by_id = actor.id
    await audit_service.record(
        db, actor, "Escalated order", "order", order.id,
        franchise_id=order.franchise_id, summary=note[:200],
    )
    await db.commit()
    await db.refresh(order)
    # Notify whoever currently handles the order (service manager if transferred,
    # else the owner) plus the assigned logistics executive, if any.
    targets = {
        str(uid)
        for uid in (
            order.assigned_service_manager_id,
            order.owner_id,
            order.assigned_logistics_executive_id,
        )
        if uid is not None
    }
    if targets:
        await emit_safe(
            event=Event.ORDER_ESCALATED,
            context={
                "message": (
                    f"Order {order.order_number} ({order.customer_name}) was escalated "
                    f"and needs attention: {note[:200]}"
                ),
                "category": "order",
                "data": {"order_id": str(order.id), "order_number": order.order_number},
            },
            audience=Audience(user_ids=list(targets)),
        )
    return order


async def resolve_escalation(db: AsyncSession, actor: User, order_id: uuid.UUID) -> Order:
    """Clear an order's escalation flag (the handler has picked it up)."""
    order = await get_order(db, actor, order_id)
    if not order.escalated:
        return order
    order.escalated = False
    order.escalated_at = None
    order.escalation_note = None
    order.escalated_by_id = None
    await audit_service.record(
        db, actor, "Resolved escalation", "order", order.id,
        franchise_id=order.franchise_id,
    )
    await db.commit()
    await db.refresh(order)
    return order


async def create_from_quote(
    db: AsyncSession,
    actor: User,
    quotation_id: uuid.UUID,
    order_type: OrderType,
    *,
    delivery_address: str | None = None,
) -> Order:
    quote = await db.get(Quotation, quotation_id)
    if not quote:
        raise NotFoundError("Quotation not found")
    assert_can_access(quote.franchise_id, actor)
    # Only approved/sent quotes convert — so a deviation reverted to Submitted
    # (spec Note 03) is blocked here until it is re-approved.
    if QuotationStatus(quote.status) not in (QuotationStatus.APPROVED, QuotationStatus.SENT):
        raise ConflictError("Only an approved or sent quotation can be converted to an order")

    # Stock-availability gate: convert only when the franchise has enough on-hand
    # (in-stock) units for every line — otherwise dispatch stock to the franchise
    # first. Quotation create/approve/send are intentionally NOT stock-gated.
    counts = await inventory_service.counts_by_product(db, quote.franchise_id)
    need: dict = {}
    for ql in quote.lines:
        if ql.product_id is not None:
            need[ql.product_id] = need.get(ql.product_id, 0) + ql.quantity
    short: list[str] = []
    for ql in quote.lines:
        if ql.product_id and need.get(ql.product_id, 0) > counts.get(ql.product_id, 0):
            label = ql.description or str(ql.product_id)
            if label not in short:
                short.append(label)
    if short:
        raise ConflictError(
            "The requested products are not available right now in inventory: "
            f"{', '.join(short)}. Dispatch stock to the franchise before converting."
        )

    customer = await _ensure_customer(db, quote)
    # Materialise the quote's "deliver within N days" commitment into a concrete date.
    committed = (
        date.today() + timedelta(days=quote.delivery_within_days)
        if quote.delivery_within_days is not None
        else None
    )
    order = Order(
        franchise_id=quote.franchise_id,
        order_number=await _next_order_number(db, quote.franchise_id),
        quotation_id=quote.id,
        customer_id=customer.id,
        customer_name=quote.customer_name,
        order_type=order_type.value,
        total_amount=quote.total,
        delivery_committed_on=committed,  # promised date carries over
        shipping_address=delivery_address,  # captured at creation; prefills delivery step
        # The converting user owns the order until they explicitly transfer it to a
        # service manager. No auto-assignment (SOW hand-off is a deliberate action).
        owner_id=actor.id,
    )
    db.add(order)
    quote.status = QuotationStatus.CONVERTED.value
    await db.flush()  # populate order.id before recording the audit entry
    await audit_service.record(
        db, actor, "Order created", "order", order.id,
        franchise_id=order.franchise_id,
        summary=f"{order.order_number} · {order.customer_name} · ₹{order.total_amount}",
    )
    await db.commit()
    await db.refresh(order)
    # Serials are NOT auto-filled and the order is NOT auto-invoiced on convert. The
    # order owner reviews the Products box, picks/edits each unit's serial, then
    # explicitly locks it (which generates the invoice). This lets them assign a
    # specific serialised unit before committing the sale.
    order_ctx = {
        "message": (
            f"Order {order.order_number} ({order.customer_name}, "
            f"₹{order.total_amount}) was created."
        ),
        "category": "order",
        "data": {"order_id": str(order.id), "order_number": order.order_number},
    }
    await emit_safe(
        event=Event.ORDER_CREATED,
        context=order_ctx,
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    # Customer-facing order confirmation (WhatsApp/email per the matrix).
    await emit_safe(
        event=Event.CONSUMER_ORDER_CONFIRMED,
        context={
            "category": "order",
            "data": {
                "customer_id": str(order.customer_id),
                "ref_id": str(order.id),
                "doc_number": order.order_number,
                "amount": f"{order.total_amount}",
            },
        },
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    return order


async def update_status(
    db: AsyncSession, actor: User, order_id: uuid.UUID, data: OrderStatusUpdate
) -> Order:
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    fields = data.model_dump(exclude_unset=True)
    for field, value in fields.items():
        setattr(order, field, value.value if hasattr(value, "value") else value)
    # Capture the actual delivery date when dispatch is marked delivered (#10).
    if (
        "dispatch_status" in fields
        and order.dispatch_status == DispatchStatus.DELIVERED.value
        and order.delivered_on is None
    ):
        order.delivered_on = date.today()
    # Stamp the dispatch date when dispatch is first marked dispatched (SOW §6.1).
    if (
        "dispatch_status" in fields
        and order.dispatch_status == DispatchStatus.DISPATCHED.value
        and order.dispatched_on is None
    ):
        order.dispatched_on = date.today()
    if fields:
        await audit_service.record(
            db, actor, "Updated order", "order", order.id,
            franchise_id=order.franchise_id,
            status_to=order.dispatch_status if "dispatch_status" in fields else None,
            summary=", ".join(sorted(fields.keys())),
        )
    await db.commit()
    await db.refresh(order)
    # Payment status has its own endpoint (set_payment_status/record_payment); the
    # generic PATCH only carries dispatch/packing/notes edits now.
    if "dispatch_status" in fields and order.dispatch_status != "pending":
        await emit_safe(
            event=Event.ORDER_DISPATCH_UPDATED,
            context={
                "message": f"Order {order.order_number} dispatch is now {order.dispatch_status}.",
                "category": "order",
                "data": {"order_id": str(order.id), "order_number": order.order_number},
            },
            audience=Audience(franchise_id=str(order.franchise_id)),
        )
    return order


async def schedule_installation(
    db: AsyncSession, actor: User, order_id: uuid.UUID, data: OrderScheduleInstall
) -> Order:
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    if order.installation_job_id is not None:
        raise ConflictError("Installation is already scheduled for this order")
    # Installation may only be scheduled once the goods have been delivered (SOW §6).
    if order.dispatch_status != DispatchStatus.DELIVERED.value:
        raise ConflictError("Mark the order delivered before scheduling installation")

    # Products must come from the order's live invoice (the source of truth).
    invoice = await db.scalar(
        select(Invoice).where(
            Invoice.order_id == order.id, Invoice.status != InvoiceStatus.CANCELLED.value
        )
    )
    if invoice is None:
        raise ValidationError("Generate the GST invoice before scheduling installation")
    if not data.items:
        raise ValidationError("Select at least one product from the invoice to install")
    allowed = {ln.product_id for ln in invoice.lines if ln.product_id is not None}
    items = []
    for it in data.items:
        if it.product_id not in allowed:
            raise ValidationError("Installation products must come from the order's invoice")
        items.append(
            InstallationJobItemIn(
                product_id=it.product_id, description=it.description, quantity=it.quantity
            )
        )

    # Explicit technician, or auto-assign the least-loaded one in the franchise.
    technician_id = data.technician_id
    if technician_id is None:
        chosen = await _least_loaded_technician(db, order.franchise_id)
        technician_id = chosen.id if chosen else None

    job = await installation_service.create_job(
        db,
        actor,
        InstallationJobCreate(
            customer_id=order.customer_id,
            technician_id=technician_id,
            order_id=order.id,
            invoice_id=invoice.id,
            invoice_number=invoice.invoice_number,
            site_address=data.site_address,
            slot_start=data.slot_start,
            slot_end=data.slot_end,
            items=items,
        ),
    )
    order.installation_job_id = job.id
    order.installation_status = InstallStatus.SCHEDULED.value
    await audit_service.record(
        db, actor, "Scheduled installation", "order", order.id,
        franchise_id=order.franchise_id, status_to=InstallStatus.SCHEDULED.value,
    )
    await db.commit()
    await db.refresh(order)
    return order


# --- Payments ledger (SOW §6) --------------------------------------------------
async def list_payments(
    db: AsyncSession, actor: User, order_id: uuid.UUID
) -> list[OrderPayment]:
    await get_order(db, actor, order_id)  # access check
    return list(
        await db.scalars(
            select(OrderPayment)
            .where(OrderPayment.order_id == order_id)
            .order_by(OrderPayment.paid_on, OrderPayment.created_at)
        )
    )


async def record_payment(
    db: AsyncSession, actor: User, order_id: uuid.UUID, data
) -> Order:
    """Record a partial/full payment. Partial ≤ remaining; full settles the whole
    remaining balance (amount not editable). When cumulative == total → Fully paid."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    await _require_invoiced(db, order)
    total = Decimal(order.total_amount)
    paid = Decimal(order.amount_paid or 0)
    remaining = total - paid
    if remaining <= 0:
        raise ConflictError("This order is already fully paid")

    if PaymentType(data.payment_type) == PaymentType.FULL:
        amount = remaining  # not editable — settles the balance
    else:
        amount = _money(Decimal(str(data.amount)))
        if amount <= 0:
            raise ValidationError("Payment amount must be greater than zero")
        if amount > remaining:
            raise ValidationError(
                f"Partial payment exceeds the remaining balance of {remaining}"
            )

    payment = OrderPayment(
        order_id=order.id,
        paid_on=data.paid_on or date.today(),
        payment_type=PaymentType(data.payment_type).value,
        amount=amount,
        created_by_id=actor.id,
    )
    db.add(payment)
    new_paid = _money(paid + amount)
    order.amount_paid = new_paid
    # Paid is auto-set only when the balance is fully settled; otherwise an order on
    # explicit CREDIT terms stays CREDIT, everything else is UNPAID.
    if new_paid >= total:
        order.payment_status = PaymentStatus.PAID.value
        # An order fully closes only when paid AND installed — if the installation is
        # already complete, settling the balance closes the order now.
        done_job = await db.scalar(
            select(InstallationJob).where(
                InstallationJob.order_id == order.id,
                InstallationJob.status == JobStatus.COMPLETED.value,
            )
        )
        if done_job is not None:
            order.installation_status = InstallStatus.COMPLETED.value
    elif order.payment_status != PaymentStatus.CREDIT.value:
        order.payment_status = PaymentStatus.UNPAID.value
    await audit_service.record(
        db, actor, "Recorded payment", "order", order.id,
        franchise_id=order.franchise_id,
        status_to=order.payment_status,
        summary=(
            f"{PaymentType(data.payment_type).value} ₹{amount} · "
            f"paid ₹{new_paid} of ₹{total}"
        ),
    )
    await db.commit()
    await db.refresh(order)

    payment_ctx = {
        "message": (
            f"Order {order.order_number} received a "
            f"{PaymentType(data.payment_type).value} payment of ₹{amount}. "
            f"Status: {order.payment_status}."
        ),
        "category": "order",
        "data": {"order_id": str(order.id), "order_number": order.order_number},
    }
    await emit_safe(
        event=Event.ORDER_PAYMENT_UPDATED,
        context=payment_ctx,
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    return order


# --- Delivery: configuration + dispatch + delivered (SOW §6) --------------------
async def set_delivery(db: AsyncSession, actor: User, order_id: uuid.UUID, data) -> Order:
    """Set the delivery type + carrier/shipping details before dispatch."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    _assert_can_deliver(order, actor)
    await _require_invoiced(db, order)
    if order.dispatch_status == DispatchStatus.DELIVERED.value:
        raise ConflictError("This order has already been delivered")
    order.delivery_type = DeliveryType(data.delivery_type).value
    order.courier_name = data.courier_name
    order.transporter_name = data.transporter_name
    order.transport_number = data.transport_number
    order.expected_delivery_on = data.expected_delivery_on
    # shipping_address is intentionally NOT updated here — it is fixed at order creation.
    await audit_service.record(
        db, actor, "Set delivery details", "order", order.id,
        franchise_id=order.franchise_id, summary=DeliveryType(data.delivery_type).value,
    )
    await db.commit()
    await db.refresh(order)
    return order


async def set_payment_status(
    db: AsyncSession, actor: User, order_id: uuid.UUID, status: str
) -> Order:
    """Manually mark an order Unpaid or on Credit terms. 'Paid' is auto-only (it is set
    only when recorded payments settle the full balance) and can never be chosen here."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    if status == PaymentStatus.PAID.value:
        raise ValidationError("Record payments to mark this order paid")
    if status not in (PaymentStatus.UNPAID.value, PaymentStatus.CREDIT.value):
        raise ValidationError("Payment status must be Unpaid or Credit")
    # A fully-paid order cannot be walked back to Unpaid/Credit.
    if order.payment_status == PaymentStatus.PAID.value:
        raise ConflictError("This order is already fully paid")
    prev = order.payment_status
    order.payment_status = status
    await audit_service.record(
        db, actor, "Changed payment status", "order", order.id,
        franchise_id=order.franchise_id, status_from=prev, status_to=status,
    )
    await db.commit()
    await db.refresh(order)
    return order


async def _media_count(db: AsyncSession, order_id: uuid.UUID, kind: OrderMediaKind) -> int:
    return int(
        await db.scalar(
            select(func.count())
            .select_from(OrderMedia)
            .where(OrderMedia.order_id == order_id, OrderMedia.kind == kind.value)
        )
        or 0
    )


async def mark_dispatched(db: AsyncSession, actor: User, order_id: uuid.UUID) -> Order:
    """Mark goods dispatched. Requires a carrier delivery type, ≥2 cargo photos and
    an acknowledger signature (SOW §6). Self-pickup orders skip straight to delivered."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    _assert_can_deliver(order, actor)
    if not order.delivery_type:
        raise ConflictError("Set the delivery details before dispatching")
    if order.delivery_type == DeliveryType.SELF.value:
        raise ConflictError("Self-pickup orders are marked delivered, not dispatched")
    if order.dispatch_status in (DispatchStatus.DISPATCHED.value, DispatchStatus.DELIVERED.value):
        raise ConflictError("This order has already been dispatched")
    if await _media_count(db, order.id, OrderMediaKind.CARGO_PHOTO) < 2:
        raise ConflictError("At least 2 cargo photos are required to dispatch")
    if await _media_count(db, order.id, OrderMediaKind.ACK_SIGNATURE) < 1:
        raise ConflictError("An acknowledger signature is required to dispatch")
    order.dispatch_status = DispatchStatus.DISPATCHED.value
    order.dispatched_on = date.today()
    await audit_service.record(
        db, actor, "Marked dispatched", "order", order.id,
        franchise_id=order.franchise_id, status_to=DispatchStatus.DISPATCHED.value,
    )
    await db.commit()
    await db.refresh(order)
    await emit_safe(
        event=Event.ORDER_DISPATCH_UPDATED,
        context={
            "message": f"Order {order.order_number} has been dispatched.",
            "category": "order",
            "data": {"order_id": str(order.id), "order_number": order.order_number},
        },
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    return order


async def mark_delivered(db: AsyncSession, actor: User, order_id: uuid.UUID, data) -> Order:
    """Confirm delivery. Every delivery needs the receiver's name (received_by) and
    signature; carrier deliveries additionally need ≥2 proof-of-delivery photos (SOW §6)."""
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    _assert_can_deliver(order, actor)
    if not order.delivery_type:
        raise ConflictError("Set the delivery details before confirming delivery")
    if order.dispatch_status == DispatchStatus.DELIVERED.value:
        raise ConflictError("This order has already been delivered")
    is_carrier = order.delivery_type in (
        DeliveryType.THIRD_PARTY.value,
        DeliveryType.COMPANY_DISPATCHED.value,
    )
    if is_carrier and order.dispatch_status != DispatchStatus.DISPATCHED.value:
        raise ConflictError("Mark the order dispatched before confirming delivery")
    if is_carrier and await _media_count(db, order.id, OrderMediaKind.POD_PHOTO) < 2:
        raise ConflictError("At least 2 proof-of-delivery photos are required")
    if await _media_count(db, order.id, OrderMediaKind.RECEIVER_SIGNATURE) < 1:
        raise ConflictError("Capture the receiver's signature before marking delivered")
    order.dispatch_status = DispatchStatus.DELIVERED.value
    order.delivered_on = date.today()
    order.received_by = data.received_by
    order.damage_shortage_report = data.damage_shortage_report
    order.customer_remarks = data.customer_remarks
    # Delivery resolves any open escalation on the order.
    if order.escalated:
        order.escalated = False
        order.escalated_at = None
        order.escalation_note = None
        order.escalated_by_id = None
    await audit_service.record(
        db, actor, "Confirmed delivery", "order", order.id,
        franchise_id=order.franchise_id, status_to=DispatchStatus.DELIVERED.value,
        summary=f"Received by {order.received_by}",
    )
    await db.commit()
    await db.refresh(order)
    await emit_safe(
        event=Event.ORDER_DISPATCH_UPDATED,
        context={
            "message": f"Order {order.order_number} was delivered (received by {order.received_by}).",
            "category": "order",
            "data": {"order_id": str(order.id), "order_number": order.order_number},
        },
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    # Customer-facing delivery update (WhatsApp/email per the matrix).
    await emit_safe(
        event=Event.CONSUMER_DELIVERY_UPDATE,
        context={
            "category": "order",
            "data": {
                "customer_id": str(order.customer_id),
                "ref_id": str(order.id),
                "doc_number": order.order_number,
                "status": "delivered",
            },
        },
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    return order


# --- Delivery media (photos + signature), mirrors installation_media ------------
# Per-kind PHOTO caps — a field that requires N accepts exactly N. Signatures are
# single-capture on the client and are left uncapped so a redo can re-upload.
_MEDIA_CAPS: dict[str, int] = {"cargo_photo": 2, "pod_photo": 2}


async def add_media(db: AsyncSession, actor: User, order_id: uuid.UUID, data) -> OrderMedia:
    order = await get_order(db, actor, order_id)
    _assert_order_mutable(order, actor)
    _assert_can_deliver(order, actor)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Uploaded data is not a valid PNG/JPEG/WEBP image")
    kind = OrderMediaKind(data.kind)
    cap = _MEDIA_CAPS.get(kind.value)
    if cap is not None and await _media_count(db, order.id, kind) >= cap:
        raise ValidationError(f"At most {cap} {kind.value.replace('_', ' ')}(s) can be added")
    media = OrderMedia(
        order_id=order.id,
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


async def list_media(db: AsyncSession, actor: User, order_id: uuid.UUID) -> list[OrderMedia]:
    await get_order(db, actor, order_id)  # access check
    return list(
        await db.scalars(
            select(OrderMedia)
            .where(OrderMedia.order_id == order_id)
            .order_by(OrderMedia.created_at.asc())
        )
    )


async def get_media(
    db: AsyncSession, actor: User, order_id: uuid.UUID, media_id: uuid.UUID
) -> tuple[bytes, str]:
    await get_order(db, actor, order_id)  # scopes access to the parent order
    media = await db.get(OrderMedia, media_id)
    if not media or media.order_id != order_id:
        raise NotFoundError("Media not found")
    return media.data, media.content_type


async def render_delivery_receipt(
    db: AsyncSession, actor: User, order_id: uuid.UUID
) -> tuple[Order, bytes]:
    """Access-check + render an order's delivery receipt PDF."""
    from app.models.franchise import Franchise
    from app.services.delivery_pdf import render_delivery_receipt_pdf

    order = await get_order(db, actor, order_id)
    if not order.delivery_type:
        raise ConflictError("Set the delivery details before generating a receipt")
    seller = await db.get(Franchise, order.franchise_id)
    return order, render_delivery_receipt_pdf(order, seller)
