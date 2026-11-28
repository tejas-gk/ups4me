"""Service-request logic (SOW §22): franchise scoping, technician-owns-their-
visits, and a status state machine for the post-sale service loop."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone

from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from decimal import Decimal

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Role
from app.deps.scoping import assert_can_access, attach_franchise_names, scope_query
from app.models.customer import Customer
from app.models.order import Order
from app.models.product import Product
from app.models.service_report import (
    ServiceChecklistItem,
    ServiceMedia,
    ServiceMediaKind,
    ServiceReport,
    ServiceReportItem,
)
from app.models.service_request import (
    ServiceRequest,
    ServiceRequestItem,
    ServiceStatus,
)
from app.models.user import User
from app.models.warranty import Warranty
from app.schemas.service_report import (
    ServiceChecklistItemUpdate,
    ServiceReportIn,
)
from app.schemas.service_request import ServiceRequestCreate, ServiceStageUpdate
from app.services import amc_service, audit_service, code_service, settings_service, warranty_service
from app.services.installation_service import (
    _ALLOWED_MEDIA_TYPES,
    _MAX_MEDIA_BYTES,
    _required_reading_fields,
    _sniff_image,
)
from app.services.notification.events import Audience, Event, emit_safe

DEFAULT_SERVICE_CHECKLIST = [
    "Confirmed the reported issue on site",
    "Customer/site details verified",
    "Required tools & spares available",
    "Safety precautions taken",
]
MIN_SERVICE_PHOTOS = 2

# Allowed status transitions (see ServiceStatus docstring for the flow order).
_SERVICE_TRANSITIONS: dict[ServiceStatus, set[ServiceStatus]] = {
    ServiceStatus.OPEN: {ServiceStatus.ASSIGNED, ServiceStatus.CANCELLED},
    ServiceStatus.ASSIGNED: {
        ServiceStatus.INSPECTION_PENDING,
        ServiceStatus.IN_PROGRESS,
        ServiceStatus.CANCELLED,
    },
    ServiceStatus.INSPECTION_PENDING: {
        ServiceStatus.WAITING_APPROVAL,
        ServiceStatus.PARTS_PENDING,
        ServiceStatus.IN_PROGRESS,
        ServiceStatus.CANCELLED,
    },
    ServiceStatus.WAITING_APPROVAL: {
        ServiceStatus.IN_PROGRESS,
        ServiceStatus.PARTS_PENDING,
        ServiceStatus.CANCELLED,
    },
    ServiceStatus.PARTS_PENDING: {ServiceStatus.IN_PROGRESS, ServiceStatus.CANCELLED},
    ServiceStatus.IN_PROGRESS: {
        ServiceStatus.COMPLETED,
        ServiceStatus.PARTS_PENDING,
        ServiceStatus.CANCELLED,
    },
    ServiceStatus.COMPLETED: {ServiceStatus.CLOSED},
    ServiceStatus.CLOSED: set(),
    ServiceStatus.CANCELLED: set(),
}


def _is_technician(actor: User) -> bool:
    return Role(actor.role) == Role.TECHNICIAN


def _now() -> datetime:
    return datetime.now(timezone.utc)


async def _next_service_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "service", franchise_id=franchise_id)


async def list_service_requests(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    status: str | None = None,
    priority: str | None = None,
    customer_id: uuid.UUID | None = None,
    override_status: str | None = None,
) -> tuple[list[ServiceRequest], int]:
    stmt = scope_query(select(ServiceRequest), ServiceRequest, actor)
    if _is_technician(actor):
        # A technician sees only requests assigned to them.
        stmt = stmt.where(ServiceRequest.technician_id == actor.id)
    if customer_id is not None:
        stmt = stmt.where(ServiceRequest.customer_id == customer_id)
    if override_status:
        stmt = stmt.where(ServiceRequest.override_status == override_status)
    if status:
        stmt = stmt.where(ServiceRequest.status == status)
    if priority:
        stmt = stmt.where(ServiceRequest.priority == priority)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = (
        stmt.order_by(
            ServiceRequest.scheduled_at.asc().nulls_last(),
            ServiceRequest.created_at.desc(),
        )
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    return items, int(total or 0)


async def list_technicians(db: AsyncSession, actor: User) -> list[User]:
    """Active technicians the actor may assign — scoped to their franchise."""
    stmt = (
        scope_query(select(User), User, actor)
        .where(User.role == Role.TECHNICIAN.value, User.is_active.is_(True))
        .order_by(User.full_name)
    )
    return list(await db.scalars(stmt))


async def get_request(
    db: AsyncSession, actor: User, request_id: uuid.UUID
) -> ServiceRequest:
    req = await db.get(ServiceRequest, request_id)
    if not req:
        raise NotFoundError("Service request not found")
    assert_can_access(req.franchise_id, actor)
    if _is_technician(actor) and req.technician_id != actor.id:
        # Don't leak existence of another technician's visit.
        raise NotFoundError("Service request not found")
    return req


async def _resolve_coverage(
    db: AsyncSession, customer_id: uuid.UUID, product_ids: list[uuid.UUID]
) -> tuple[str, uuid.UUID | None, uuid.UUID | None, Decimal]:
    """Best-coverage rule across the selected products: any active warranty →
    (warranty, ₹0); else any active AMC → (amc, ₹0 + a visit at completion); else
    (none, the configurable normal service charge)."""
    for pid in product_ids:
        w = await warranty_service.active_warranty(db, customer_id, pid)
        if w is not None:
            return "warranty", w.id, None, Decimal("0")
    for pid in product_ids:
        c = await amc_service.active_contract(db, customer_id, pid)
        if c is not None:
            return "amc", None, c.id, Decimal("0")
    return "none", None, None, await settings_service.get_service_charge(db)


async def preview_coverage(
    db: AsyncSession, actor: User, customer_id: uuid.UUID, product_ids: list[uuid.UUID]
) -> dict:
    """Read-only coverage resolution for the create screen — tells support whether a
    warranty is onsite (send a technician) or offsite (unit is brought in)."""
    customer = await db.get(Customer, customer_id)
    if not customer:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)
    coverage_type, warranty_id, _amc_id, service_charge = await _resolve_coverage(
        db, customer.id, product_ids
    )
    warranty_coverage = None
    if warranty_id is not None:
        w = await db.get(Warranty, warranty_id)
        warranty_coverage = w.coverage_type if w else None
    return {
        "coverage_type": coverage_type,
        "warranty_coverage": warranty_coverage,
        "service_charge": service_charge,
    }


async def create_request(
    db: AsyncSession, actor: User, data: ServiceRequestCreate
) -> ServiceRequest:
    customer = await db.get(Customer, data.customer_id)
    if not customer:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)

    # The order (if any) must belong to this customer.
    if data.order_id is not None:
        order = await db.get(Order, data.order_id)
        if order is None or order.customer_id != customer.id:
            raise ValidationError("That order does not belong to this customer")

    # Build the product items + resolve coverage/charge across them.
    items: list[ServiceRequestItem] = []
    product_ids: list[uuid.UUID] = []
    for it in data.items:
        product = await db.get(Product, it.product_id)
        items.append(
            ServiceRequestItem(
                product_id=it.product_id,
                description=product.name if product else "Product",
                quantity=it.quantity,
            )
        )
        product_ids.append(it.product_id)
    coverage_type, warranty_id, amc_id, service_charge = await _resolve_coverage(
        db, customer.id, product_ids
    )

    req = ServiceRequest(
        franchise_id=customer.franchise_id,
        service_number=await _next_service_number(db, customer.franchise_id),
        customer_id=customer.id,
        product_id=product_ids[0] if product_ids else None,
        order_id=data.order_id,
        warranty_id=warranty_id,
        amc_id=amc_id,
        coverage_type=coverage_type,
        serial_number=data.serial_number,
        service_type=data.service_type.value,
        service_category=data.service_category,
        request_source=data.request_source.value,
        priority=data.priority.value,
        complaint=data.complaint,
        warranty_status="in_warranty" if coverage_type == "warranty" else None,
        amc_status="under_amc" if coverage_type == "amc" else None,
        service_charge=service_charge,
        service_address=data.service_address or customer.site_address or customer.billing_address,
        contact_name=data.contact_name or customer.name,
        contact_phone=data.contact_phone or customer.phone,
        scheduled_at=data.scheduled_at,
        # Goes to the service manager for review + technician assignment (no auto-assign).
        status=ServiceStatus.OPEN.value,
        created_by_id=actor.id,
        items=items,
    )
    db.add(req)
    await db.flush()
    await audit_service.record(
        db,
        actor,
        "Created service request",
        "service",
        req.id,
        franchise_id=req.franchise_id,
        summary=req.service_number,
    )
    await db.commit()
    await db.refresh(req)
    await emit_safe(
        event=Event.SERVICE_CREATED,
        context={
            "message": (
                f"Service request {req.service_number} logged: "
                f"{req.complaint or '(no detail)'} [{req.priority}]."
            ),
            "category": "service",
            "data": {"service_id": str(req.id), "service_number": req.service_number},
        },
        audience=Audience(franchise_id=str(req.franchise_id)),
    )
    return req


async def assign_request(
    db: AsyncSession,
    actor: User,
    request_id: uuid.UUID,
    technician_id: uuid.UUID,
    scheduled_at: datetime | None = None,
) -> ServiceRequest:
    # Franchise Manager -> Service Manager -> Technician (UAT E4): the branch
    # manager raises/oversees, but only the service team picks the technician.
    if actor.role == Role.FRANCHISE_MANAGER.value:
        raise ForbiddenError("Technicians are assigned by the service manager")
    req = await get_request(db, actor, request_id)
    await _validate_technician(db, actor, technician_id, req.franchise_id)
    req.technician_id = technician_id
    req.assigned_by_id = actor.id
    req.assigned_at = _now()
    if scheduled_at is not None:
        req.scheduled_at = scheduled_at
    if ServiceStatus(req.status) == ServiceStatus.OPEN:
        req.status = ServiceStatus.ASSIGNED.value
    await audit_service.record(
        db,
        actor,
        "Assigned service",
        "service",
        req.id,
        franchise_id=req.franchise_id,
        summary=req.service_number,
    )
    await db.commit()
    await db.refresh(req)
    await _emit_service_assigned(req)
    return req


async def _emit_service_assigned(req: ServiceRequest) -> None:
    await emit_safe(
        event=Event.SERVICE_ASSIGNED,
        context={
            "message": f"Service request {req.service_number} was assigned to you.",
            "category": "service",
            "data": {"service_id": str(req.id), "service_number": req.service_number},
        },
        audience=Audience(user_ids=[str(req.technician_id)]),
    )


async def transition(
    db: AsyncSession, actor: User, request_id: uuid.UUID, to: ServiceStatus
) -> ServiceRequest:
    req = await get_request(db, actor, request_id)
    current = ServiceStatus(req.status)
    if to not in _SERVICE_TRANSITIONS.get(current, set()):
        raise ConflictError(
            f"Cannot move service request from '{current.value}' to '{to.value}'"
        )
    req.status = to.value
    if to == ServiceStatus.COMPLETED:
        req.completed_at = _now()
    await audit_service.record(
        db,
        actor,
        "Changed service status",
        "service",
        req.id,
        franchise_id=req.franchise_id,
        status_from=current.value,
        status_to=to.value,
    )
    await db.commit()
    await db.refresh(req)
    if to == ServiceStatus.COMPLETED:
        creator = [str(req.created_by_id)] if req.created_by_id else []
        await emit_safe(
            event=Event.SERVICE_COMPLETED,
            context={
                "message": f"Service request {req.service_number} was completed.",
                "category": "service",
                "data": {"service_id": str(req.id), "service_number": req.service_number},
            },
            audience=Audience(
                user_ids=creator,
                franchise_id=str(req.franchise_id),
            ),
        )
    return req


async def update_stage(
    db: AsyncSession, actor: User, request_id: uuid.UUID, data: ServiceStageUpdate
) -> ServiceRequest:
    req = await get_request(db, actor, request_id)
    fields = data.model_dump(exclude_unset=True)
    for field, value in fields.items():
        setattr(req, field, value)
    if fields:
        await audit_service.record(
            db, actor, "Updated service request", "service", req.id,
            franchise_id=req.franchise_id, summary=", ".join(sorted(fields.keys())),
        )
    await db.commit()
    await db.refresh(req)
    return req


async def _validate_technician(
    db: AsyncSession, actor: User, technician_id: uuid.UUID, franchise_id: uuid.UUID
) -> None:
    tech = await db.get(User, technician_id)
    if not tech or Role(tech.role) != Role.TECHNICIAN:
        raise ValidationError("Assignee must be a technician")
    if tech.franchise_id != franchise_id:
        raise ValidationError("Technician must belong to the request's franchise")


# ---------------------------------------------------------------------------
# Service checklist (pre-service readiness — mirrors the install site checklist)
# ---------------------------------------------------------------------------
async def _checklist_rows(db: AsyncSession, service_id: uuid.UUID) -> list[ServiceChecklistItem]:
    return list(
        await db.scalars(
            select(ServiceChecklistItem)
            .where(ServiceChecklistItem.service_request_id == service_id)
            .order_by(ServiceChecklistItem.order)
        )
    )


async def get_checklist(
    db: AsyncSession, actor: User, service_id: uuid.UUID
) -> list[ServiceChecklistItem]:
    req = await get_request(db, actor, service_id)
    rows = await _checklist_rows(db, req.id)
    if not rows:
        for i, label in enumerate(DEFAULT_SERVICE_CHECKLIST):
            db.add(
                ServiceChecklistItem(
                    service_request_id=req.id, order=i, label=label, required=True
                )
            )
        await db.commit()
        rows = await _checklist_rows(db, req.id)
    return rows


async def save_checklist(
    db: AsyncSession, actor: User, service_id: uuid.UUID,
    updates: list[ServiceChecklistItemUpdate],
) -> list[ServiceChecklistItem]:
    req = await get_request(db, actor, service_id)
    items = {i.id: i for i in await _checklist_rows(db, req.id)}
    for u in updates:
        item = items.get(u.id)
        if item is not None:
            item.checked = u.checked
            item.note = u.note
    all_items = list(items.values())
    all_required_done = bool(all_items) and all(i.checked for i in all_items if i.required)
    # A verified checklist moves an assigned request into active work (non-blocking).
    if all_required_done and ServiceStatus(req.status) == ServiceStatus.ASSIGNED:
        req.status = ServiceStatus.IN_PROGRESS.value
    await db.commit()
    return await _checklist_rows(db, req.id)


# ---------------------------------------------------------------------------
# Service commissioning report (issue/fix + per-product readings)
# ---------------------------------------------------------------------------
async def get_report(db: AsyncSession, actor: User, service_id: uuid.UUID) -> ServiceReport | None:
    req = await get_request(db, actor, service_id)
    return await db.scalar(
        select(ServiceReport).where(ServiceReport.service_request_id == req.id)
    )


async def _service_photo_count(db: AsyncSession, service_id: uuid.UUID) -> int:
    return int(
        await db.scalar(
            select(func.count()).select_from(ServiceMedia).where(
                ServiceMedia.service_request_id == service_id,
                ServiceMedia.kind == ServiceMediaKind.PHOTO.value,
            )
        )
        or 0
    )


async def _validate_service_report(
    db: AsyncSession, service_id: uuid.UUID, data: ServiceReportIn, items: list
) -> None:
    if not (data.issue_summary or "").strip():
        raise ValidationError("An issue summary is required")
    if not (data.fix_summary or "").strip():
        raise ValidationError("A fix summary is required")
    for it in items:
        required = await _required_reading_fields(db, it.product_id)
        missing = [n for n in required if str((it.readings or {}).get(n, "")).strip() == ""]
        if missing:
            raise ValidationError(f"Missing readings for {it.description}: {', '.join(missing)}")
    if await _service_photo_count(db, service_id) < MIN_SERVICE_PHOTOS:
        raise ValidationError(f"At least {MIN_SERVICE_PHOTOS} service photos are required")


async def save_report(
    db: AsyncSession, actor: User, service_id: uuid.UUID, data: ServiceReportIn
) -> ServiceReport:
    """Save the service report (draft). When ``finalize`` is set, validate (issue+fix,
    required readings, ≥2 photos) and stamp commissioned_at. Editable any time."""
    req = await get_request(db, actor, service_id)
    report = await db.scalar(
        select(ServiceReport).where(ServiceReport.service_request_id == req.id)
    )
    if report is None:
        report = ServiceReport(service_request_id=req.id)
        db.add(report)
        await db.flush()
    report.issue_summary = data.issue_summary
    report.fix_summary = data.fix_summary
    report.remarks = data.remarks
    # delete+insert (assigning report.items triggers a sync lazy-load in async).
    await db.execute(
        delete(ServiceReportItem).where(ServiceReportItem.service_report_id == report.id)
    )
    new_items: list[ServiceReportItem] = []
    for it in data.items:
        product = await db.get(Product, it.product_id) if it.product_id else None
        item = ServiceReportItem(
            service_report_id=report.id,
            product_id=it.product_id,
            description=product.name if product else "Product",
            note=it.note,
            readings=dict(it.readings or {}),
        )
        db.add(item)
        new_items.append(item)
    if data.finalize:
        await db.flush()
        await _validate_service_report(db, req.id, data, new_items)
        report.commissioned_at = _now()
        if ServiceStatus(req.status) in (ServiceStatus.ASSIGNED,):
            req.status = ServiceStatus.IN_PROGRESS.value
    await audit_service.record(
        db,
        actor,
        "Submitted service report",
        "service",
        req.id,
        franchise_id=req.franchise_id,
        summary=req.service_number,
    )
    await db.commit()
    await db.refresh(report, attribute_names=["items"])
    return report


# ---------------------------------------------------------------------------
# Service media (photos + customer signature)
# ---------------------------------------------------------------------------
async def add_media(db: AsyncSession, actor: User, service_id: uuid.UUID, data) -> ServiceMedia:
    req = await get_request(db, actor, service_id)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Uploaded data is not a valid PNG/JPEG/WEBP image")
    media = ServiceMedia(
        service_request_id=req.id,
        kind=ServiceMediaKind(data.kind).value,
        content_type=ctype,
        caption=data.caption,
        data=raw,
        created_by_id=actor.id,
    )
    db.add(media)
    await db.commit()
    await db.refresh(media)
    return media


async def list_media(db: AsyncSession, actor: User, service_id: uuid.UUID) -> list[ServiceMedia]:
    req = await get_request(db, actor, service_id)
    return list(
        await db.scalars(
            select(ServiceMedia)
            .where(ServiceMedia.service_request_id == req.id)
            .order_by(ServiceMedia.created_at.asc())
        )
    )


async def get_media(
    db: AsyncSession, actor: User, service_id: uuid.UUID, media_id: uuid.UUID
) -> tuple[bytes, str]:
    req = await get_request(db, actor, service_id)
    media = await db.get(ServiceMedia, media_id)
    if not media or media.service_request_id != req.id:
        raise NotFoundError("Media not found")
    return media.data, media.content_type


# ---------------------------------------------------------------------------
# Service invoice + summary + cost-override approval (SOW §22)
# ---------------------------------------------------------------------------
async def _service_invoice_lines(db: AsyncSession, sr: ServiceRequest) -> list[tuple[str, Decimal]]:
    """Auto-computed invoice lines: labour (coverage-adjusted) + discounted parts."""
    from app.models.spare_part import SparePartRequest, SparePartRequestStatus
    from app.services import spare_part_service

    lines: list[tuple[str, Decimal]] = []
    labour = Decimal(str(sr.service_charge or 0))
    if labour > 0:
        lines.append(("Service labour", labour))
    reqs = list(
        await db.scalars(
            select(SparePartRequest).where(
                SparePartRequest.service_request_id == sr.id,
                SparePartRequest.status == SparePartRequestStatus.FULFILLED.value,
            )
        )
    )
    for req in reqs:
        for it in req.items:
            product = await db.get(Product, it.product_id) if it.product_id else None
            if product is None:
                continue
            charge = spare_part_service.part_charge(
                product, it.quantity, Decimal(str(it.unit_price)), sr.coverage_type
            )
            if charge > 0:
                lines.append((f"{it.product_name} × {it.quantity}", charge))
    return lines


async def preview_invoice(db: AsyncSession, actor: User, service_id: uuid.UUID) -> dict:
    sr = await get_request(db, actor, service_id)
    lines = await _service_invoice_lines(db, sr)
    subtotal = sum((amt for _, amt in lines), Decimal("0"))
    return {
        "coverage_type": sr.coverage_type,
        "service_charge": Decimal(str(sr.service_charge or 0)),
        "parts_cost": Decimal(str(sr.parts_cost or 0)),
        "lines": [{"description": d, "amount": a} for d, a in lines],
        "subtotal": subtotal,
        "override_amount": sr.override_amount,
        "override_status": sr.override_status,
        "invoice_id": sr.invoice_id,
    }


async def request_override(
    db: AsyncSession, actor: User, service_id: uuid.UUID, *, amount, note: str | None
) -> ServiceRequest:
    """Technician challenges the auto total → a pending cost approval for the SM."""
    sr = await get_request(db, actor, service_id)
    if sr.invoice_id is not None:
        raise ConflictError("The invoice is already generated")
    sr.override_amount = Decimal(str(amount))
    sr.override_status = "pending"
    sr.override_by_id = actor.id
    sr.override_note = note
    await db.commit()
    await db.refresh(sr)
    await emit_safe(
        event=Event.SERVICE_OVERRIDE_REQUESTED,
        context={
            "message": f"Cost override on {sr.service_number} (₹{sr.override_amount}) awaiting approval.",
            "category": "service",
            "data": {"service_id": str(sr.id)},
        },
        audience=Audience(franchise_id=str(sr.franchise_id)),
    )
    return sr


async def decide_override(
    db: AsyncSession, actor: User, service_id: uuid.UUID, *, approve: bool, note: str | None
) -> ServiceRequest:
    sr = await get_request(db, actor, service_id)
    if sr.override_status != "pending":
        raise ConflictError("No pending cost override to decide")
    sr.override_status = "approved" if approve else "rejected"
    if note:
        sr.override_note = note
    await db.commit()
    await db.refresh(sr)
    return sr


async def list_override_queue(db: AsyncSession, actor: User) -> list[ServiceRequest]:
    stmt = scope_query(select(ServiceRequest), ServiceRequest, actor).where(
        ServiceRequest.override_status == "pending"
    ).order_by(ServiceRequest.created_at.desc())
    return list(await db.scalars(stmt))


async def finalize_service(db: AsyncSession, actor: User, service_id: uuid.UUID) -> ServiceRequest:
    """Generate the service invoice + summary and complete the service. Requires a
    finalized report; a pending cost override blocks until the SM decides."""
    from app.models.amc import AMCContract
    from app.services import invoice_service

    sr = await get_request(db, actor, service_id)
    if sr.invoice_id is not None:
        return sr
    report = await db.scalar(
        select(ServiceReport).where(ServiceReport.service_request_id == sr.id)
    )
    if report is None or report.commissioned_at is None:
        raise ConflictError("Finalize the commissioning report before invoicing")
    if sr.override_status == "pending":
        raise ConflictError("A cost override is awaiting service-manager approval")

    if sr.override_status == "approved" and sr.override_amount is not None:
        lines: list[tuple[str, Decimal]] = [("Service charge (adjusted)", Decimal(str(sr.override_amount)))]
    else:
        lines = await _service_invoice_lines(db, sr)
    if not lines:
        lines = [("Service charge", Decimal("0"))]

    gst = await settings_service.get_gst_rate(db)
    invoice = await invoice_service.generate_service_invoice(
        db, actor, customer_id=sr.customer_id, lines=lines, gst_percent=gst, order_id=sr.order_id
    )
    sr.invoice_id = invoice.id
    sr.invoice_number = invoice.invoice_number
    # An AMC-covered service consumes one preventive visit.
    if sr.coverage_type == "amc" and sr.amc_id is not None:
        amc = await db.get(AMCContract, sr.amc_id)
        if amc is not None:
            amc.visits_used = (amc.visits_used or 0) + 1
    sr.status = ServiceStatus.COMPLETED.value
    sr.completed_at = _now()
    await audit_service.record(
        db,
        actor,
        "Completed service",
        "service",
        sr.id,
        franchise_id=sr.franchise_id,
        summary=sr.service_number,
    )
    await db.commit()
    await db.refresh(sr)
    await emit_safe(
        event=Event.SERVICE_COMPLETED,
        context={
            "message": f"Service {sr.service_number} completed — invoice {sr.invoice_number}.",
            "category": "service",
            "data": {"service_id": str(sr.id), "invoice_id": str(invoice.id)},
        },
        audience=Audience(franchise_id=str(sr.franchise_id)),
    )
    return sr
