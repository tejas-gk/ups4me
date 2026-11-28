"""Warranty registry + certificate PDF, on-site/off-site classification, and
paid extended-cover management (SOW §8). Franchise-scoped; technician-owns-their-own
(same visibility rule as installation jobs)."""

from __future__ import annotations

import calendar
import uuid
from datetime import date, datetime, timezone
from decimal import ROUND_HALF_UP, Decimal
from io import BytesIO

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError, ValidationError
from app.core.permissions import Role
from app.deps.scoping import assert_can_access, scope_query
from app.models.customer import Customer
from app.models.franchise import Franchise
from app.models.installation import InstallationJob
from app.models.user import User
from app.models.warranty import Warranty, WarrantyCoverage
from app.models.warranty_extension import ExtensionStatus, WarrantyExtensionRequest
from app.services.notification.events import Audience, Event, emit_safe


def _is_technician(actor: User) -> bool:
    return Role(actor.role) == Role.TECHNICIAN


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _money(v: Decimal) -> Decimal:
    return v.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


async def _job_for_actor(db: AsyncSession, actor: User, job_id: uuid.UUID) -> InstallationJob:
    job = await db.get(InstallationJob, job_id)
    if job is None:
        raise NotFoundError("Installation job not found")
    assert_can_access(job.franchise_id, actor)
    if _is_technician(actor) and job.technician_id != actor.id:
        raise NotFoundError("Installation job not found")
    return job


def _add_months(start: date, months: int) -> date:
    month_index = start.month - 1 + months
    year = start.year + month_index // 12
    month = month_index % 12 + 1
    day = min(start.day, calendar.monthrange(year, month)[1])
    return date(year, month, day)


async def list_warranties(
    db: AsyncSession, actor: User, *, page: int = 1, page_size: int = 50,
    customer_id: uuid.UUID | None = None,
) -> tuple[list[Warranty], int]:
    stmt = scope_query(select(Warranty), Warranty, actor)
    if customer_id is not None:
        stmt = stmt.where(Warranty.customer_id == customer_id)
    if _is_technician(actor):
        # A technician sees only warranties from jobs they installed.
        stmt = stmt.join(
            InstallationJob, Warranty.installation_job_id == InstallationJob.id
        ).where(InstallationJob.technician_id == actor.id)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = (
        stmt.order_by(Warranty.registered_at.desc())
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    return list(await db.scalars(stmt)), int(total or 0)


async def active_warranty(
    db: AsyncSession, customer_id: uuid.UUID, product_id: uuid.UUID
) -> Warranty | None:
    """The active warranty covering (customer, product) today, if any (SOW §8/§22)."""
    return await db.scalar(
        select(Warranty)
        .where(
            Warranty.customer_id == customer_id,
            Warranty.product_id == product_id,
            Warranty.status == "active",
            Warranty.end_date >= date.today(),
        )
        .order_by(Warranty.end_date.desc())
        .limit(1)
    )


async def get_warranty(db: AsyncSession, actor: User, warranty_id: uuid.UUID) -> Warranty:
    w = await db.get(Warranty, warranty_id)
    if not w:
        raise NotFoundError("Warranty not found")
    assert_can_access(w.franchise_id, actor)
    if _is_technician(actor):
        job = await db.get(InstallationJob, w.installation_job_id)
        if job is None or job.technician_id != actor.id:
            raise NotFoundError("Warranty not found")
    return w


async def set_coverage(
    db: AsyncSession, actor: User, warranty_id: uuid.UUID, coverage: WarrantyCoverage
) -> Warranty:
    w = await get_warranty(db, actor, warranty_id)
    w.coverage_type = coverage.value
    await db.commit()
    await db.refresh(w)
    return w


async def extend_warranty(
    db: AsyncSession, actor: User, warranty_id: uuid.UUID, additional_months: int
) -> Warranty:
    w = await get_warranty(db, actor, warranty_id)
    w.extended_months = (w.extended_months or 0) + additional_months
    w.end_date = _add_months(w.start_date, w.months + w.extended_months)
    # Extending revives an already-expired cover if the new end date is in the future.
    if w.end_date >= date.today():
        w.status = "active"
    await db.commit()
    await db.refresh(w)
    await emit_safe(
        event=Event.WARRANTY_EXTENDED,
        context={
            "message": (
                f"Warranty for {w.customer_name or 'customer'} extended by "
                f"{additional_months} months (now covers {w.total_months} months, "
                f"valid to {w.end_date.isoformat()})."
            ),
            "category": "warranty",
            "data": {"warranty_id": str(w.id), "end_date": w.end_date.isoformat()},
        },
        audience=Audience(franchise_id=str(w.franchise_id)),
    )
    return w


# ---------------------------------------------------------------------------
# Extended-warranty requests (technician → finance/HO approval + invoice)
# ---------------------------------------------------------------------------
async def create_extension_request(
    db: AsyncSession,
    actor: User,
    job_id: uuid.UUID,
    *,
    warranty_ids: list[uuid.UUID],
    total_months: int,
    note: str | None = None,
) -> WarrantyExtensionRequest:
    job = await _job_for_actor(db, actor, job_id)
    req = WarrantyExtensionRequest(
        franchise_id=job.franchise_id,
        installation_job_id=job.id,
        customer_id=job.customer_id,
        warranty_ids=[str(w) for w in warranty_ids],
        total_months=total_months,
        note=note,
        status=ExtensionStatus.PENDING.value,
        requested_by_id=actor.id,
    )
    db.add(req)
    await db.commit()
    await db.refresh(req)
    await emit_safe(
        event=Event.WARRANTY_EXTENSION_REQUESTED,
        context={
            "message": (
                f"Extended-warranty approval requested ({total_months} months total) "
                "for a customer — needs finance/HO approval."
            ),
            "category": "warranty",
            "data": {"request_id": str(req.id), "job_id": str(job.id)},
        },
        audience=Audience(),
    )
    return req


async def create_customer_extension_request(
    db: AsyncSession,
    actor: User,
    *,
    customer_id: uuid.UUID,
    lines: list,
    note: str | None = None,
) -> WarrantyExtensionRequest:
    """Customer-scoped extended-warranty sale by customer support / sales: a multiselect
    of the customer's warranties, each with extra months + a proposed cost. Routed to
    finance for cost approval, then invoiced (no installation job)."""
    customer = await db.get(Customer, customer_id)
    if customer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)

    norm_lines: list[dict] = []
    warranty_ids: list[str] = []
    total_cost = Decimal("0")
    for ln in lines:
        w = await db.get(Warranty, ln.warranty_id)
        if w is None:
            raise NotFoundError("A selected warranty was not found")
        assert_can_access(w.franchise_id, actor)
        if w.customer_id != customer_id:
            raise ValidationError("A selected warranty does not belong to this customer")
        cost = _money(Decimal(str(ln.cost)))
        norm_lines.append(
            {"warranty_id": str(w.id), "extra_months": int(ln.extra_months), "cost": float(cost)}
        )
        warranty_ids.append(str(w.id))
        total_cost += cost

    req = WarrantyExtensionRequest(
        franchise_id=customer.franchise_id,
        installation_job_id=None,
        customer_id=customer_id,
        warranty_ids=warranty_ids,
        total_months=None,
        lines=norm_lines,
        proposed_amount=_money(total_cost),
        note=note,
        status=ExtensionStatus.PENDING.value,
        requested_by_id=actor.id,
    )
    db.add(req)
    await db.commit()
    await db.refresh(req)
    await emit_safe(
        event=Event.WARRANTY_EXTENSION_REQUESTED,
        context={
            "message": (
                f"Extended-warranty sale (₹{total_cost}) proposed for a customer — "
                "needs finance approval."
            ),
            "category": "warranty",
            "data": {"request_id": str(req.id)},
        },
        audience=Audience(),
    )
    return req


async def enrich_extensions(
    db: AsyncSession, reqs: list[WarrantyExtensionRequest]
) -> list[WarrantyExtensionRequest]:
    """Attach transient customer/product labels in two queries, not one per row."""
    if not reqs:
        return []
    customer_ids = {r.customer_id for r in reqs if r.customer_id is not None}
    customer_names: dict = {}
    if customer_ids:
        customer_names = {
            c.id: c.name
            for c in await db.scalars(select(Customer).where(Customer.id.in_(customer_ids)))
        }
    warranty_ids: set[uuid.UUID] = set()
    for req in reqs:
        for wid in req.warranty_ids or []:
            try:
                warranty_ids.add(uuid.UUID(wid))
            except (ValueError, TypeError):
                continue
    product_names: dict = {}
    if warranty_ids:
        product_names = {
            w.id: w.product_name
            for w in await db.scalars(select(Warranty).where(Warranty.id.in_(warranty_ids)))
        }
    for req in reqs:
        req.customer_name = customer_names.get(req.customer_id)
        names: list[str] = []
        for wid in req.warranty_ids or []:
            try:
                uid = uuid.UUID(wid)
            except (ValueError, TypeError):
                continue
            name = product_names.get(uid)
            if name and name not in names:
                names.append(name)
        req.product_names = names
    return reqs


async def list_extension_requests(
    db: AsyncSession,
    actor: User,
    *,
    status: str | None = None,
    limit: int = 200,
) -> list[WarrantyExtensionRequest]:
    stmt = scope_query(select(WarrantyExtensionRequest), WarrantyExtensionRequest, actor)
    if status:
        stmt = stmt.where(WarrantyExtensionRequest.status == status)
    stmt = stmt.order_by(WarrantyExtensionRequest.created_at.desc()).limit(limit)
    return await enrich_extensions(db, list(await db.scalars(stmt)))


async def list_job_extension_requests(
    db: AsyncSession, actor: User, job_id: uuid.UUID
) -> list[WarrantyExtensionRequest]:
    await _job_for_actor(db, actor, job_id)
    rows = await db.scalars(
        select(WarrantyExtensionRequest)
        .where(WarrantyExtensionRequest.installation_job_id == job_id)
        .order_by(WarrantyExtensionRequest.created_at.desc())
    )
    return await enrich_extensions(db, list(rows))


async def decide_extension_request(
    db: AsyncSession,
    actor: User,
    request_id: uuid.UUID,
    *,
    approve: bool,
    amount=None,
    note: str | None = None,
) -> WarrantyExtensionRequest:
    from app.models.invoice import InvoiceKind
    from app.services import invoice_service

    req = await db.get(WarrantyExtensionRequest, request_id)
    if req is None:
        raise NotFoundError("Warranty extension request not found")
    assert_can_access(req.franchise_id, actor)
    if req.status != ExtensionStatus.PENDING.value:
        raise ConflictError("This request has already been decided")

    req.decided_by_id = actor.id
    req.decided_at = _now()
    req.decision_note = note

    if not approve:
        req.status = ExtensionStatus.REJECTED.value
        await db.commit()
        await db.refresh(req)
        await _notify_requester(req, "Your extended-warranty request was declined.")
        return req

    req.status = ExtensionStatus.APPROVED.value

    if req.lines:
        # Customer path: add each line's extra months on top of current cover.
        for ln in req.lines:
            try:
                w = await db.get(Warranty, uuid.UUID(str(ln["warranty_id"])))
            except (ValueError, TypeError, KeyError):
                w = None
            if w is None:
                continue
            w.extended_months = (w.extended_months or 0) + int(ln.get("extra_months", 0))
            w.end_date = _add_months(w.start_date, w.months + w.extended_months)
            if w.end_date >= date.today():
                w.status = "active"
        # Final amount: finance's chosen amount, else the proposed total.
        final_amount = (
            Decimal(str(amount)) if amount is not None
            else (req.proposed_amount or Decimal("0"))
        )
        description = "Extended warranty (customer support / sales)"
    else:
        # Technician path: bring each covered warranty up to the requested total.
        for wid in req.warranty_ids:
            w = await db.get(Warranty, uuid.UUID(wid))
            if w is None:
                continue
            w.extended_months = max(0, (req.total_months or 0) - w.months)
            w.end_date = _add_months(w.start_date, w.months + w.extended_months)
            if w.end_date >= date.today():
                w.status = "active"
        final_amount = Decimal(str(amount)) if amount is not None else None
        description = f"Extended warranty — {req.total_months} months total"

    # A positive amount raises a warranty invoice; approving with no amount grants
    # the extension free of charge.
    invoice = None
    if final_amount is not None and final_amount > 0:
        req.amount = _money(final_amount)
        invoice = await invoice_service.generate_manual(
            db,
            actor,
            customer_id=req.customer_id,
            kind=InvoiceKind.WARRANTY.value,
            description=description,
            amount=req.amount,
        )
        req.invoice_id = invoice.id
    await db.commit()
    await db.refresh(req)
    msg = "Your extended-warranty request was approved."
    if invoice is not None:
        msg += f" Invoice {invoice.invoice_number} generated."
    await _notify_requester(req, msg)
    return req


async def _notify_requester(req: WarrantyExtensionRequest, message: str) -> None:
    if req.requested_by_id is None:
        return
    await emit_safe(
        event=Event.WARRANTY_EXTENSION_DECIDED,
        context={
            "message": message,
            "category": "warranty",
            "data": {"request_id": str(req.id), "invoice_id": str(req.invoice_id) if req.invoice_id else None},
        },
        audience=Audience(user_ids=[str(req.requested_by_id)]),
    )


# ---------------------------------------------------------------------------
# Warranty certificate PDF (reportlab, on demand — reuses the invoice fonts)
# ---------------------------------------------------------------------------
def render_warranty_pdf(
    warranty: Warranty, seller: Franchise | None, customer: Customer | None
) -> bytes:
    """Render a one-page warranty certificate to PDF bytes."""
    from app.services import invoice_service as _inv

    _inv._ensure_fonts()
    font, font_b = _inv._FONT, _inv._FONT_B

    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.units import mm
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

    from app.services.pdf_assets import logo_flowable

    accent = colors.HexColor("#7A5AF8")
    grid = colors.HexColor("#D8D8E0")
    ink = colors.HexColor("#222222")
    muted = colors.HexColor("#666666")

    def style(name, size=9, bold=False, align="left", color=ink, leading=None):
        return ParagraphStyle(
            name, fontName=font_b if bold else font, fontSize=size,
            leading=leading or size + 3,
            alignment={"left": 0, "center": 1, "right": 2}[align], textColor=color,
        )

    df = "%d %b %Y"
    number = warranty.ups4me_serial or str(warranty.id)[:8].upper()
    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=20 * mm, bottomMargin=18 * mm,
        leftMargin=18 * mm, rightMargin=18 * mm, title=f"Warranty {number}",
    )
    W = A4[0] - 36 * mm
    story: list = []

    seller_name = seller.name if seller else "UPS4ME"
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        story.append(_logo)
        story.append(Spacer(1, 6))
    story.append(Paragraph("UPS4ME", style("brand", 13, bold=True, align="center", color=accent)))
    story.append(Spacer(1, 2))
    story.append(Paragraph("WARRANTY CERTIFICATE", style("t", 20, bold=True, align="center", color=ink)))
    story.append(Spacer(1, 2))
    story.append(Paragraph(
        f"Certificate No: {number}", style("cn", 9, align="center", color=muted)))
    story.append(Spacer(1, 16))

    story.append(Paragraph(
        "This certificate confirms that the product described below is covered under "
        "the UPS4ME manufacturer warranty for the period stated, subject to the terms "
        "and conditions overleaf.", style("intro", 10, color=ink, leading=15)))
    story.append(Spacer(1, 14))

    coverage_label = (
        "On-site (service at customer premises)"
        if warranty.coverage_type == WarrantyCoverage.ONSITE.value
        else "Off-site (carry-in service)"
    )
    ext = (
        f"{warranty.months} + {warranty.extended_months} (extended)"
        if warranty.extended_months
        else str(warranty.months)
    )
    rows = [
        ("Customer", (customer.name if customer else warranty.customer_name) or "—"),
        ("Product", warranty.product_name or "—"),
        ("Serial No.", warranty.ups4me_serial or "—"),
        ("Coverage", f"{warranty.total_months} months  ({ext})"),
        ("Warranty type", coverage_label),
        ("Valid from", warranty.start_date.strftime(df)),
        ("Valid until", warranty.end_date.strftime(df)),
        ("Status", warranty.status.title()),
        ("Issued by", seller_name),
    ]
    tbl = Table(
        [[Paragraph(f"<b>{k}</b>", style("k", 9.5, bold=True)), Paragraph(v, style("v", 9.5))]
         for k, v in rows],
        colWidths=[W * 0.32, W * 0.68],
    )
    tbl.setStyle(TableStyle([
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("BOX", (0, 0), (-1, -1), 0.7, grid),
        ("INNERGRID", (0, 0), (-1, -1), 0.5, grid),
        ("ROWBACKGROUNDS", (0, 0), (-1, -1), [colors.white, colors.HexColor("#F6F6FA")]),
        ("LEFTPADDING", (0, 0), (-1, -1), 10), ("RIGHTPADDING", (0, 0), (-1, -1), 10),
        ("TOPPADDING", (0, 0), (-1, -1), 8), ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
    ]))
    story.append(tbl)
    story.append(Spacer(1, 18))

    story.append(Paragraph("Terms & Conditions", style("tc", 10.5, bold=True, color=accent)))
    story.append(Spacer(1, 4))
    terms = [
        "Warranty covers manufacturing defects in materials and workmanship under normal use.",
        "Damage from misuse, unauthorised repair, power surges beyond rated limits, or physical "
        "damage is not covered.",
        "The serial number above must match the installed unit for any claim to be honoured.",
        "This certificate is computer-generated and valid without a physical signature.",
    ]
    for t in terms:
        story.append(Paragraph(f"•&nbsp;&nbsp;{t}", style("li", 8.5, color=muted, leading=13)))
        story.append(Spacer(1, 2))

    story.append(Spacer(1, 22))
    sign = Table(
        [[Paragraph("", style("x")), Paragraph(
            f"For <b>{seller_name}</b><br/><br/><br/>_____________________<br/>Authorised Signatory",
            style("sig", 9, align="right"))]],
        colWidths=[W * 0.5, W * 0.5],
    )
    sign.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "BOTTOM")]))
    story.append(sign)

    doc.build(story)
    return buf.getvalue()


async def render_certificate(
    db: AsyncSession, actor: User, warranty_id: uuid.UUID
) -> tuple[bytes, str]:
    w = await get_warranty(db, actor, warranty_id)
    seller = await db.get(Franchise, w.franchise_id)
    customer = await db.get(Customer, w.customer_id)
    number = w.ups4me_serial or str(w.id)[:8].upper()
    return render_warranty_pdf(w, seller, customer), number
