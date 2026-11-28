"""Dispatch note PDF (SOW §13) — HO warehouse → franchisee transfer document.
Reuses the invoice PDF font setup + the delivery receipt visual language."""

from __future__ import annotations

from io import BytesIO

from app.models.dispatch_order import DispatchOrder
from app.models.franchise import Franchise
from app.services.invoice_service import _ensure_fonts


def render_dispatch_note_pdf(do: DispatchOrder, franchise: Franchise | None) -> bytes:
    _ensure_fonts()
    from reportlab.lib import colors
    from reportlab.lib.enums import TA_CENTER, TA_RIGHT
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.units import mm
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

    from app.services.invoice_service import _FONT, _FONT_B
    from app.services.pdf_assets import logo_flowable

    accent = colors.HexColor("#7A5AF8")
    grid = colors.HexColor("#D8D8E0")

    def style(name, size=9, bold=False, align="left", color=colors.black, leading=None):
        return ParagraphStyle(
            name, fontName=_FONT_B if bold else _FONT, fontSize=size,
            leading=leading or size + 2.5,
            alignment={"left": 0, "center": TA_CENTER, "right": TA_RIGHT}[align],
            textColor=color,
        )

    p_norm = style("n", 9)
    p_r = style("r", 9, align="right")
    p_label = style("l", 8.5, color=colors.HexColor("#555555"))
    p_title = style("t", 16, bold=True, color=accent)
    p_h = style("h", 11, bold=True)
    p_th = style("th", 8.5, bold=True, color=colors.white)

    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=16 * mm, bottomMargin=16 * mm,
        leftMargin=16 * mm, rightMargin=16 * mm, title=do.dispatch_number,
    )
    W = A4[0] - 32 * mm
    story: list = []
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        story += [_logo, Spacer(1, 6)]
    story += [Paragraph("UPS4ME Warehouse", p_title), Paragraph("Dispatch Note", p_h), Spacer(1, 8)]

    def kv_table(rows):
        data = [[Paragraph(k, p_label), Paragraph(v if v not in (None, "") else "—", p_norm)]
                for k, v in rows]
        t = Table(data, colWidths=[W * 0.32, W * 0.68])
        t.setStyle(TableStyle([
            ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ("TOPPADDING", (0, 0), (-1, -1), 2.5),
            ("BOTTOMPADDING", (0, 0), (-1, -1), 2.5),
            ("LINEBELOW", (0, 0), (-1, -1), 0.3, grid),
        ]))
        return t

    meta = [
        ("Dispatch Number", do.dispatch_number),
        ("Destination", franchise.name if franchise else None),
        ("Status", (do.status or "").replace("_", " ").title()),
        ("Courier", do.courier_name),
        ("Transporter", do.transporter_name),
        ("Transport Number", do.transport_number),
        ("Expected Delivery", do.expected_delivery.isoformat() if do.expected_delivery else None),
        ("Received By", do.received_by),
    ]
    story += [kv_table(meta), Spacer(1, 10)]

    story += [Paragraph("Items", p_h), Spacer(1, 4)]
    rows = [[Paragraph("#", p_th), Paragraph("Product", p_th),
             Paragraph("Requested", p_th), Paragraph("Fulfilled", p_th)]]
    for i, ln in enumerate(do.lines, start=1):
        rows.append([
            Paragraph(str(i), p_norm),
            Paragraph(ln.product_name, p_norm),
            Paragraph(str(ln.requested_qty), p_r),
            Paragraph(str(ln.fulfilled_qty), p_r),
        ])
    t = Table(rows, colWidths=[W * 0.08, W * 0.62, W * 0.15, W * 0.15])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), accent),
        ("GRID", (0, 0), (-1, -1), 0.3, grid),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    story += [t]
    doc.build(story)
    return buf.getvalue()
