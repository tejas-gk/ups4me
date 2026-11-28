"""Service summary document (SOW §22) — the customer-facing record of the visit:
checklist, per-product readings, issue/fix, and parts used. Reuses the invoice fonts."""

from __future__ import annotations

from io import BytesIO

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.franchise import Franchise
from app.models.service_report import (
    ServiceChecklistItem,
    ServiceReport,
    ServiceReportItem,
)
from app.models.service_request import ServiceRequest
from app.models.spare_part import SparePartRequest, SparePartRequestStatus
from app.services.invoice_service import _ensure_fonts


async def render_service_summary_pdf(
    db: AsyncSession, sr: ServiceRequest, franchise: Franchise | None
) -> bytes:
    report = await db.scalar(
        select(ServiceReport).where(ServiceReport.service_request_id == sr.id)
    )
    report_items: list[ServiceReportItem] = []
    if report is not None:
        report_items = list(
            await db.scalars(
                select(ServiceReportItem).where(ServiceReportItem.service_report_id == report.id)
            )
        )
    checklist = list(
        await db.scalars(
            select(ServiceChecklistItem)
            .where(ServiceChecklistItem.service_request_id == sr.id)
            .order_by(ServiceChecklistItem.order)
        )
    )
    part_reqs = list(
        await db.scalars(
            select(SparePartRequest).where(
                SparePartRequest.service_request_id == sr.id,
                SparePartRequest.status == SparePartRequestStatus.FULFILLED.value,
            )
        )
    )

    _ensure_fonts()
    from reportlab.lib import colors
    from reportlab.lib.enums import TA_CENTER
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.units import mm
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

    from app.services.invoice_service import _FONT, _FONT_B
    from app.services.pdf_assets import logo_flowable

    accent = colors.HexColor("#7A5AF8")
    grid = colors.HexColor("#D8D8E0")

    def style(name, size=9, bold=False, align="left", color=colors.black):
        return ParagraphStyle(
            name, fontName=_FONT_B if bold else _FONT, fontSize=size, leading=size + 3,
            alignment={"left": 0, "center": TA_CENTER}[align], textColor=color,
        )

    p = style("n", 9)
    p_label = style("l", 8.5, color=colors.HexColor("#555555"))
    p_title = style("t", 16, bold=True, color=accent)
    p_h = style("h", 11, bold=True)

    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=16 * mm, bottomMargin=16 * mm,
        leftMargin=16 * mm, rightMargin=16 * mm, title=f"{sr.service_number}-summary",
    )
    W = A4[0] - 32 * mm
    story: list = []
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        story += [_logo, Spacer(1, 6)]
    story += [
        Paragraph(franchise.name if franchise else "UPS4ME", p_title),
        Paragraph("Service Summary", p_h),
        Spacer(1, 8),
    ]

    def kv(rows):
        data = [[Paragraph(k, p_label), Paragraph(v if v not in (None, "") else "—", p)] for k, v in rows]
        t = Table(data, colWidths=[W * 0.3, W * 0.7])
        t.setStyle(TableStyle([
            ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ("TOPPADDING", (0, 0), (-1, -1), 2.5), ("BOTTOMPADDING", (0, 0), (-1, -1), 2.5),
            ("LINEBELOW", (0, 0), (-1, -1), 0.3, grid),
        ]))
        return t

    story += [kv([
        ("Service Number", sr.service_number),
        ("Customer", sr.contact_name or (sr.customer.name if sr.customer else None)),
        ("Contact", sr.contact_phone),
        ("Address", sr.service_address),
        ("Coverage", (sr.coverage_type or "none").title()),
        ("Complaint", sr.complaint),
    ]), Spacer(1, 10)]

    if report is not None:
        story += [Paragraph("Diagnosis & Fix", p_h), Spacer(1, 4)]
        story += [kv([("Issue", report.issue_summary), ("Fix", report.fix_summary), ("Remarks", report.remarks)]), Spacer(1, 10)]

    if report_items:
        story += [Paragraph("Readings", p_h), Spacer(1, 4)]
        for it in report_items:
            rd = ", ".join(f"{k}: {v}" for k, v in (it.readings or {}).items()) or "—"
            story += [kv([(it.description, rd)])]
        story += [Spacer(1, 10)]

    if checklist:
        story += [Paragraph("Checklist", p_h), Spacer(1, 4)]
        rows = [[Paragraph("✓" if c.checked else "—", p), Paragraph(c.label, p)] for c in checklist]
        t = Table(rows, colWidths=[W * 0.08, W * 0.92])
        t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("BOTTOMPADDING", (0, 0), (-1, -1), 2)]))
        story += [t, Spacer(1, 10)]

    parts = [(it.product_name, it.quantity) for req in part_reqs for it in req.items]
    if parts:
        story += [Paragraph("Parts Used", p_h), Spacer(1, 4)]
        rows = [[Paragraph("Part", style("th", 8.5, bold=True)), Paragraph("Qty", style("th", 8.5, bold=True))]]
        rows += [[Paragraph(n, p), Paragraph(str(q), p)] for n, q in parts]
        t = Table(rows, colWidths=[W * 0.8, W * 0.2])
        t.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, 0), accent), ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
            ("GRID", (0, 0), (-1, -1), 0.3, grid), ("TOPPADDING", (0, 0), (-1, -1), 4), ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
        ]))
        story += [t]

    doc.build(story)
    return buf.getvalue()
