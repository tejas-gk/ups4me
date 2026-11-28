"""Installation-job logic: franchise scoping + technician-owns-their-jobs + a
status state machine mirroring the SOW on-site flow."""

from __future__ import annotations

import calendar
import uuid
from datetime import date, datetime, timezone

from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Role
from app.deps.scoping import assert_can_access, scope_query
from app.models.checklist import JobChecklistItem
from app.models.customer import Customer
from app.models.installation import (
    InstallationJob,
    InstallationJobItem,
    InstallationReport,
    InstallationReportItem,
    JobStatus,
)
from app.models.installation_media import InstallationMedia, MediaKind
from app.models.product import Product
from app.models.product_type import ProductType
from app.models.user import User
from app.models.warranty import Warranty
from app.schemas.checklist import ChecklistItemUpdate
from app.schemas.installation import InstallationJobCreate
from app.schemas.report import ReportIn
from app.services import audit_service
from app.services.notification.events import Audience, Event, emit_safe

# Default site-readiness checklist (snapshotted onto a job on first access).
DEFAULT_CHECKLIST = [
    "Stable mains power available at site",
    "Proper earthing / grounding verified",
    "Adequate ventilation & clearance around the unit",
    "Mounting surface / rack ready and level",
    "Input & output cabling in place and correctly rated",
    "Site clean, dry and accessible",
]


def _add_months(d: date, months: int) -> date:
    total = d.month - 1 + months
    year = d.year + total // 12
    month = total % 12 + 1
    day = min(d.day, calendar.monthrange(year, month)[1])
    return date(year, month, day)

# Allowed status transitions (see JobStatus docstring for the flow order).
_TRANSITIONS: dict[JobStatus, set[JobStatus]] = {
    JobStatus.ASSIGNED: {
        JobStatus.SITE_VERIFIED,
        JobStatus.IN_PROGRESS,
        JobStatus.ON_HOLD,
        JobStatus.CANCELLED,
    },
    JobStatus.SITE_VERIFIED: {JobStatus.IN_PROGRESS, JobStatus.ON_HOLD, JobStatus.CANCELLED},
    JobStatus.IN_PROGRESS: {JobStatus.REPORT_SUBMITTED, JobStatus.ON_HOLD, JobStatus.CANCELLED},
    JobStatus.REPORT_SUBMITTED: {JobStatus.COMPLETED, JobStatus.IN_PROGRESS, JobStatus.ON_HOLD},
    JobStatus.ON_HOLD: {JobStatus.ASSIGNED, JobStatus.IN_PROGRESS, JobStatus.CANCELLED},
    JobStatus.COMPLETED: set(),
    JobStatus.CANCELLED: set(),
}


def _is_technician(actor: User) -> bool:
    return Role(actor.role) == Role.TECHNICIAN


def _now() -> datetime:
    return datetime.now(timezone.utc)


async def list_jobs(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    status: str | None = None,
    customer_id: uuid.UUID | None = None,
) -> tuple[list[InstallationJob], int]:
    stmt = scope_query(select(InstallationJob), InstallationJob, actor)
    if _is_technician(actor):
        # A technician sees only jobs assigned to them, not the whole franchise.
        stmt = stmt.where(InstallationJob.technician_id == actor.id)
    if status:
        stmt = stmt.where(InstallationJob.status == status)
    if customer_id:
        stmt = stmt.where(InstallationJob.customer_id == customer_id)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = (
        stmt.order_by(
            InstallationJob.slot_start.asc().nulls_last(),
            InstallationJob.created_at.desc(),
        )
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    return list(await db.scalars(stmt)), int(total or 0)


async def list_technicians(db: AsyncSession, actor: User) -> list[User]:
    """Active technicians the actor may assign — scoped to their franchise."""
    stmt = (
        scope_query(select(User), User, actor)
        .where(User.role == Role.TECHNICIAN.value, User.is_active.is_(True))
        .order_by(User.full_name)
    )
    return list(await db.scalars(stmt))


async def get_job(db: AsyncSession, actor: User, job_id: uuid.UUID) -> InstallationJob:
    job = await db.get(InstallationJob, job_id)
    if not job:
        raise NotFoundError("Installation job not found")
    assert_can_access(job.franchise_id, actor)
    if _is_technician(actor) and job.technician_id != actor.id:
        # Don't leak existence of another technician's job.
        raise NotFoundError("Installation job not found")
    return job


async def create_job(
    db: AsyncSession, actor: User, data: InstallationJobCreate
) -> InstallationJob:
    customer = await db.get(Customer, data.customer_id)
    if not customer:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)

    technician_id = data.technician_id
    if technician_id is not None:
        await _validate_technician(db, actor, technician_id, customer.franchise_id)

    # Build the job items (from the invoice lines) + a human product summary for
    # warranty registration + notifications (which read job.product_name).
    item_rows: list[InstallationJobItem] = []
    summary_parts: list[str] = []
    for it in data.items:
        desc = it.description
        if not desc:
            product = await db.get(Product, it.product_id)
            desc = product.name if product else None
        item_rows.append(
            InstallationJobItem(
                product_id=it.product_id, description=desc, quantity=it.quantity
            )
        )
        if desc:
            summary_parts.append(f"{desc} x{it.quantity}" if it.quantity > 1 else desc)
    product_name = "; ".join(summary_parts) if summary_parts else None

    job = InstallationJob(
        franchise_id=customer.franchise_id,
        customer_id=customer.id,
        technician_id=technician_id,
        order_id=data.order_id,
        invoice_id=data.invoice_id,
        invoice_number=data.invoice_number,
        product_name=product_name,
        site_address=data.site_address or customer.site_address,
        slot_start=data.slot_start,
        slot_end=data.slot_end,
        status=JobStatus.ASSIGNED.value,
        assigned_by_id=actor.id if technician_id else None,
        assigned_at=_now() if technician_id else None,
    )
    job.items = item_rows
    db.add(job)
    await db.commit()
    await db.refresh(job)
    # The single owner of "installation assigned" — order.schedule_installation routes
    # here too, so it deliberately does not emit its own assigned event (no double-ping).
    if job.technician_id is not None:
        await _emit_install_assigned(job)
    return job


async def assign_job(
    db: AsyncSession, actor: User, job_id: uuid.UUID, technician_id: uuid.UUID
) -> InstallationJob:
    job = await get_job(db, actor, job_id)
    await _validate_technician(db, actor, technician_id, job.franchise_id)
    job.technician_id = technician_id
    job.assigned_by_id = actor.id
    job.assigned_at = _now()
    await db.commit()
    await db.refresh(job)
    await _emit_install_assigned(job)
    return job


async def reschedule_job(db: AsyncSession, actor: User, job_id: uuid.UUID, data):
    """Edit a not-yet-started installation job: reassign the technician, change the
    date/site, and/or re-pick the products (each validated against the order's invoice).
    Allowed only while the job is still ASSIGNED or ON_HOLD (before real on-site work)."""
    job = await get_job(db, actor, job_id)
    if JobStatus(job.status) not in (JobStatus.ASSIGNED, JobStatus.ON_HOLD):
        raise ConflictError("This installation has already started and can no longer be rescheduled")
    tech_changed = False
    if data.technician_id is not None and data.technician_id != job.technician_id:
        await _validate_technician(db, actor, data.technician_id, job.franchise_id)
        job.technician_id = data.technician_id
        job.assigned_by_id = actor.id
        job.assigned_at = _now()
        tech_changed = True
    if data.site_address is not None:
        job.site_address = data.site_address.strip() or None
    if data.slot_start is not None:
        job.slot_start = data.slot_start
    if data.slot_end is not None:
        job.slot_end = data.slot_end
    if data.items is not None:
        if not data.items:
            raise ValidationError("Select at least one product to install")
        # Products must still come from the order's invoice (the source of truth).
        from app.models.invoice import Invoice

        allowed: set = set()
        if job.invoice_id is not None:
            invoice = await db.get(Invoice, job.invoice_id)
            if invoice is not None:
                allowed = {ln.product_id for ln in invoice.lines if ln.product_id is not None}
        summary_parts: list[str] = []
        new_items: list[InstallationJobItem] = []
        for it in data.items:
            if allowed and it.product_id not in allowed:
                raise ValidationError("Installation products must come from the order's invoice")
            product = await db.get(Product, it.product_id)
            desc = product.name if product else it.description
            new_items.append(
                InstallationJobItem(product_id=it.product_id, description=desc, quantity=it.quantity)
            )
            if desc:
                summary_parts.append(f"{desc} x{it.quantity}" if it.quantity > 1 else desc)
        for old in list(job.items):
            await db.delete(old)
        await db.flush()
        job.items = new_items
        job.product_name = "; ".join(summary_parts) if summary_parts else job.product_name
    await audit_service.record(
        db, actor, "Rescheduled installation", "installation", job.id,
        franchise_id=job.franchise_id,
        summary="reassigned technician" if tech_changed else "updated schedule/details",
    )
    await db.commit()
    await db.refresh(job)
    if tech_changed:
        await _emit_install_assigned(job)
    return job


async def _emit_install_assigned(job: InstallationJob) -> None:
    await emit_safe(
        event=Event.INSTALL_ASSIGNED,
        context={
            "message": f"Installation for {job.product_name or 'a unit'} was assigned to you.",
            "category": "installation",
            "data": {"job_id": str(job.id)},
        },
        audience=Audience(user_ids=[str(job.technician_id)]),
    )


async def transition(
    db: AsyncSession, actor: User, job_id: uuid.UUID, to: JobStatus
) -> InstallationJob:
    job = await get_job(db, actor, job_id)
    current = JobStatus(job.status)
    if to not in _TRANSITIONS.get(current, set()):
        raise ConflictError(f"Cannot move job from '{current.value}' to '{to.value}'")
    job.status = to.value
    await db.commit()
    await db.refresh(job)
    return job


async def _validate_technician(
    db: AsyncSession, actor: User, technician_id: uuid.UUID, franchise_id: uuid.UUID
) -> None:
    tech = await db.get(User, technician_id)
    if not tech or Role(tech.role) != Role.TECHNICIAN:
        raise ValidationError("Assignee must be a technician")
    if tech.franchise_id != franchise_id:
        raise ValidationError("Technician must belong to the job's franchise")


async def begin_install(db: AsyncSession, actor: User, job_id: uuid.UUID) -> InstallationJob:
    return await transition(db, actor, job_id, JobStatus.IN_PROGRESS)


# ---------------------------------------------------------------------------
# Site-readiness checklist (assigned -> site_verified)
# ---------------------------------------------------------------------------
async def _checklist_rows(db: AsyncSession, job_id: uuid.UUID) -> list[JobChecklistItem]:
    rows = await db.scalars(
        select(JobChecklistItem)
        .where(JobChecklistItem.installation_job_id == job_id)
        .order_by(JobChecklistItem.order)
    )
    return list(rows)


async def get_checklist(
    db: AsyncSession, actor: User, job_id: uuid.UUID
) -> list[JobChecklistItem]:
    job = await get_job(db, actor, job_id)
    if not job.checklist_items:
        for i, label in enumerate(DEFAULT_CHECKLIST):
            db.add(
                JobChecklistItem(
                    installation_job_id=job.id, order=i, label=label, required=True
                )
            )
        await db.commit()
    return await _checklist_rows(db, job_id)


async def save_checklist(
    db: AsyncSession, actor: User, job_id: uuid.UUID, updates: list[ChecklistItemUpdate]
) -> list[JobChecklistItem]:
    job = await get_job(db, actor, job_id)
    items = {i.id: i for i in await _checklist_rows(db, job_id)}
    for u in updates:
        item = items.get(u.id)
        if item is not None:
            item.checked = u.checked
            item.note = u.note
    all_items = list(items.values())
    all_required_done = bool(all_items) and all(i.checked for i in all_items if i.required)
    if all_required_done and JobStatus(job.status) == JobStatus.ASSIGNED:
        job.status = JobStatus.SITE_VERIFIED.value
    await db.commit()
    return await _checklist_rows(db, job_id)


# ---------------------------------------------------------------------------
# Commissioning report (in_progress -> report_submitted)
# ---------------------------------------------------------------------------
async def get_report(db: AsyncSession, actor: User, job_id: uuid.UUID) -> InstallationReport | None:
    job = await get_job(db, actor, job_id)
    return job.report


async def _required_reading_fields(db: AsyncSession, product_id: uuid.UUID | None) -> list[str]:
    """Required reading-field names for a product (via its product type), or []."""
    if product_id is None:
        return []
    product = await db.get(Product, product_id)
    if product is None or product.product_type_id is None:
        return []
    pt = await db.get(ProductType, product.product_type_id)
    if pt is None:
        return []
    return [f.name for f in pt.fields if f.group == "reading" and f.required]


async def _photo_count(db: AsyncSession, job_id: uuid.UUID) -> int:
    return int(
        await db.scalar(
            select(func.count()).select_from(InstallationMedia).where(
                InstallationMedia.installation_job_id == job_id,
                InstallationMedia.kind == MediaKind.PHOTO.value,
            )
        )
        or 0
    )


MIN_SITE_PHOTOS = 4


async def _validate_report_finalize(
    db: AsyncSession, job: InstallationJob, items: list
) -> None:
    installed = [i for i in items if i.installed]
    if not installed:
        raise ValidationError("Mark at least one product as installed")
    for i in items:
        if not i.installed and not (i.not_installed_reason or "").strip():
            raise ValidationError("A reason is required for every product marked not installed")
    for i in installed:
        required = await _required_reading_fields(db, i.product_id)
        missing = [
            name for name in required
            if str((i.readings or {}).get(name, "")).strip() == ""
        ]
        if missing:
            raise ValidationError(f"Missing readings: {', '.join(missing)}")
    if await _photo_count(db, job.id) < MIN_SITE_PHOTOS:
        raise ValidationError(f"At least {MIN_SITE_PHOTOS} site photos are required")


async def save_report(
    db: AsyncSession, actor: User, job_id: uuid.UUID, data: ReportIn
) -> InstallationReport:
    """Save the commissioning report (draft). When ``finalize`` is set, validate the
    finalize requirements (≥1 installed, required readings, ≥4 photos) and advance the
    job to report_submitted. Editable at any time."""
    job = await get_job(db, actor, job_id)
    report = job.report
    if report is None:
        report = InstallationReport(installation_job_id=job.id)
        db.add(report)
        await db.flush()
    report.remarks = data.remarks
    if report.commissioned_at is None:
        report.commissioned_at = _now()
    # Replace items via explicit delete + insert — assigning report.items would
    # trigger a synchronous lazy-load of the collection (MissingGreenlet in async).
    await db.execute(
        delete(InstallationReportItem).where(
            InstallationReportItem.installation_report_id == report.id
        )
    )
    new_items: list[InstallationReportItem] = []
    for it in data.items:
        item = InstallationReportItem(
            installation_report_id=report.id,
            product_id=it.product_id,
            description=await _item_description(db, it.product_id),
            installed=it.installed,
            installed_qty=it.installed_qty,
            not_installed_reason=it.not_installed_reason,
            readings=dict(it.readings or {}),
        )
        db.add(item)
        new_items.append(item)
    if data.finalize:
        await db.flush()
        await _validate_report_finalize(db, job, new_items)
        if JobStatus(job.status) == JobStatus.IN_PROGRESS:
            job.status = JobStatus.REPORT_SUBMITTED.value
    await db.commit()
    await db.refresh(report, attribute_names=["items"])
    return report


async def _item_description(db: AsyncSession, product_id: uuid.UUID | None) -> str | None:
    if product_id is None:
        return None
    product = await db.get(Product, product_id)
    return product.name if product else None


# ---------------------------------------------------------------------------
# Warranty section (post-report): register a base warranty per installed product
# ---------------------------------------------------------------------------
async def register_warranties(db: AsyncSession, actor: User, job_id: uuid.UUID):
    """Register a base warranty per installed product (from Product.warranty_months),
    pulling the UPS4ME serials captured on the order. Idempotent per job."""
    job = await get_job(db, actor, job_id)
    if JobStatus(job.status) not in (JobStatus.REPORT_SUBMITTED, JobStatus.COMPLETED):
        raise ConflictError("Submit the commissioning report before registering warranties")
    if job.report is None:
        raise ValidationError("A commissioning report is required")
    if job.warranties:
        return job.warranties  # already registered

    from app.models.order_product_serial import OrderProductSerial

    serials_by_product: dict[uuid.UUID, list[str]] = {}
    if job.order_id:
        for s in await db.scalars(
            select(OrderProductSerial).where(OrderProductSerial.order_id == job.order_id)
        ):
            if s.product_id and s.ups4me_serial:
                serials_by_product.setdefault(s.product_id, []).append(s.ups4me_serial)

    start = date.today()
    for it in job.report.items:
        if not it.installed:
            continue
        product = await db.get(Product, it.product_id) if it.product_id else None
        months = product.warranty_months if product else 24
        vendor_months = product.vendor_warranty_months if product else None
        # Onsite/offsite rule comes from the product master (default onsite).
        coverage = (product.warranty_coverage if product else None) or "onsite"
        serial = ", ".join(serials_by_product.get(it.product_id, [])) or None
        db.add(
            Warranty(
                franchise_id=job.franchise_id,
                installation_job_id=job.id,
                customer_id=job.customer_id,
                product_id=it.product_id,
                ups4me_serial=serial,
                product_name=it.description,
                months=months,
                vendor_warranty_months=vendor_months,
                coverage_type=coverage,
                start_date=start,
                end_date=_add_months(start, months),
                registered_at=_now(),
                status="active",
            )
        )
    await db.commit()
    await db.refresh(job, attribute_names=["warranties"])
    await emit_safe(
        event=Event.WARRANTY_REGISTERED,
        context={
            "message": f"Warranties registered for {job.product_name or 'a job'}.",
            "category": "warranty",
            "data": {"job_id": str(job.id), "customer_id": str(job.customer_id)},
        },
        audience=Audience(),
    )
    # Customer-facing: send warranty details + certificate (WhatsApp/email per matrix).
    if job.warranties:
        await emit_safe(
            event=Event.CONSUMER_WARRANTY_REGISTERED,
            context={
                "category": "warranty",
                "data": {
                    "customer_id": str(job.customer_id),
                    "ref_id": str(job.warranties[0].id),
                    "doc_number": job.product_name or "warranty",
                    "product_name": job.product_name or "your product",
                },
            },
            audience=Audience(franchise_id=str(job.franchise_id)),
        )
    return job.warranties


# ---------------------------------------------------------------------------
# Complete -> finalize
# ---------------------------------------------------------------------------
async def complete(db: AsyncSession, actor: User, job_id: uuid.UUID) -> InstallationJob:
    job = await get_job(db, actor, job_id)
    if JobStatus(job.status) != JobStatus.REPORT_SUBMITTED:
        raise ConflictError("Submit the commissioning report before completing the job")
    if job.report is None:
        raise ValidationError("A commissioning report is required")
    # Site checklist is advisory (proceed-with-warning) — it does NOT block completion.
    # Re-validate the commissioning report's finalize requirements defensively.
    await _validate_report_finalize(db, job, job.report.items)
    # Base warranties are registered per installed product in the warranty section.
    if not job.warranties:
        raise ValidationError("Register the product warranties before completing the job")

    job.status = JobStatus.COMPLETED.value
    job.completed_at = _now()
    # The order is "fully closed" only once it is both installed AND fully paid. Mark
    # the order completed here only if payment is already settled; otherwise the order
    # stays open until the balance is paid (record_payment closes it then).
    if job.order_id is not None:
        from app.models.order import InstallStatus, Order, PaymentStatus

        order = await db.get(Order, job.order_id)
        if order is not None and order.payment_status == PaymentStatus.PAID.value:
            order.installation_status = InstallStatus.COMPLETED.value
    await audit_service.record(
        db, actor, "Completed installation", "installation", job.id,
        franchise_id=job.franchise_id,
        status_to=JobStatus.COMPLETED.value,
        summary=job.product_name,
    )
    await db.commit()
    await db.refresh(job, attribute_names=["status", "completed_at"])

    assigned = [str(job.assigned_by_id)] if job.assigned_by_id else []
    await emit_safe(
        event=Event.INSTALL_COMPLETED,
        context={
            "message": f"Installation for {job.product_name or 'a unit'} was completed.",
            "category": "installation",
            "data": {"job_id": str(job.id)},
        },
        audience=Audience(
            user_ids=assigned,
            franchise_id=str(job.franchise_id),
        ),
    )
    # Customer-facing: installation complete (WhatsApp/email per the matrix).
    await emit_safe(
        event=Event.CONSUMER_INSTALLATION_DONE,
        context={
            "category": "installation",
            "data": {
                "customer_id": str(job.customer_id),
                "ref_id": str(job.id),
                "product_name": job.product_name or "your product",
            },
        },
        audience=Audience(franchise_id=str(job.franchise_id)),
    )
    # Post-install follow-up (SOW §10, #55/#56): prompt Customer Support to run the
    # courtesy calls (a first call in a few days, a health-check ~40 days out).
    # Surfaced as an in-app alert to the franchise's support team.
    from app.models.customer import Customer

    customer = await db.get(Customer, job.customer_id)
    who = customer.name if customer else "the customer"
    await emit_safe(
        event=Event.INSTALL_FOLLOWUP,
        context={
            "message": (
                f"Installation completed for {who}. Schedule the courtesy calls: a "
                "first call in ~3 days and a health-check follow-up ~40 days out."
            ),
            "category": "installation",
            "data": {"customer_id": str(job.customer_id), "job_id": str(job.id)},
        },
        audience=Audience(franchise_id=str(job.franchise_id)),
    )
    return job


# ---------------------------------------------------------------------------
# Site photos + customer signature (SOW §7/§19) — stored inline (no object store)
# ---------------------------------------------------------------------------
_MAX_MEDIA_BYTES = 6 * 1024 * 1024  # 6 MB per item
# Raster images only. Excludes text/html and image/svg+xml (both can carry script)
# so a stored blob served inline can never execute in a viewer's browser.
_ALLOWED_MEDIA_TYPES = {"image/png", "image/jpeg", "image/jpg", "image/webp"}


def _sniff_image(raw: bytes) -> bool:
    """Cheap magic-byte check that the bytes really are a raster image."""
    return (
        raw[:8] == b"\x89PNG\r\n\x1a\n"  # PNG
        or raw[:3] == b"\xff\xd8\xff"  # JPEG
        or (raw[:4] == b"RIFF" and raw[8:12] == b"WEBP")  # WEBP
    )


async def add_media(
    db: AsyncSession, actor: User, job_id: uuid.UUID, data
) -> InstallationMedia:
    """Attach a site photo or customer signature to a job. Access + technician-owns
    is enforced by ``get_job``."""
    job = await get_job(db, actor, job_id)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Uploaded data is not a valid PNG/JPEG/WEBP image")
    media = InstallationMedia(
        installation_job_id=job.id,
        kind=MediaKind(data.kind).value,
        content_type=ctype,
        caption=data.caption,
        data=raw,
        created_by_id=actor.id,
    )
    db.add(media)
    await db.commit()
    await db.refresh(media)
    return media


async def list_media(
    db: AsyncSession, actor: User, job_id: uuid.UUID
) -> list[InstallationMedia]:
    await get_job(db, actor, job_id)  # access check
    stmt = (
        select(InstallationMedia)
        .where(InstallationMedia.installation_job_id == job_id)
        .order_by(InstallationMedia.created_at.asc())
    )
    return list(await db.scalars(stmt))


async def get_media(
    db: AsyncSession, actor: User, job_id: uuid.UUID, media_id: uuid.UUID
) -> tuple[bytes, str]:
    await get_job(db, actor, job_id)  # scopes access to the parent job
    media = await db.get(InstallationMedia, media_id)
    if not media or media.installation_job_id != job_id:
        raise NotFoundError("Media not found")
    return media.data, media.content_type
