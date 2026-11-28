"""Quotation PDF (SOW §7). Reuses the invoice PDF's font setup so the ₹ glyph
renders, and mirrors its visual language for a consistent customer-facing document."""

from __future__ import annotations

from decimal import Decimal
from io import BytesIO

from app.models.franchise import Franchise
from app.models.quotation import Quotation
from app.services.invoice_service import _ensure_fonts, _inr


def render_quotation_pdf(quote: Quotation, seller: Franchise | None) -> bytes:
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
    zebra = colors.HexColor("#F6F6FA")

    def style(name, size=9, bold=False, align="left", color=colors.black, leading=None):
        return ParagraphStyle(
            name, fontName=_FONT_B if bold else _FONT, fontSize=size,
            leading=leading or size + 2.5,
            alignment={"left": 0, "center": TA_CENTER, "right": TA_RIGHT}[align],
            textColor=color,
        )

    p_norm = style("n", 8.5)
    p_small = style("s", 7.8, color=colors.HexColor("#555555"))
    p_bold = style("b", 8.5, bold=True)
    p_title = style("t", 16, bold=True, color=accent)
    p_right = style("r", 8.5, align="right")

    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=14 * mm, bottomMargin=14 * mm,
        leftMargin=14 * mm, rightMargin=14 * mm, title=quote.quote_number,
    )
    W = A4[0] - 28 * mm
    story: list = []

    # --- Header: seller + document meta ---
    seller_name = seller.name if seller else "UPS4ME"
    left: list = []
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        left += [_logo, Spacer(1, 4)]
    left.append(Paragraph(seller_name, p_title))
    meta_rows = [
        ["Quotation", quote.quote_number],
        ["Revision", f"Rev {quote.revision_number}"],
        ["Status", quote.status.replace("_", " ").title()],
    ]
    if quote.delivery_within_days is not None:
        meta_rows.append(["Delivery", f"Within {quote.delivery_within_days} days"])
    meta = Table(
        [[Paragraph(k, p_small), Paragraph(str(v), p_right)] for k, v in meta_rows],
        colWidths=[W * 0.18, W * 0.22],
    )
    meta.setStyle(TableStyle([
        ("ALIGN", (1, 0), (1, -1), "RIGHT"),
        ("TOPPADDING", (0, 0), (-1, -1), 1),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 1),
    ]))
    header = Table([[left, meta]], colWidths=[W * 0.6, W * 0.4])
    header.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP")]))
    story += [header, Spacer(1, 8)]

    story += [Paragraph(f"Quotation for: <b>{quote.customer_name}</b>", p_norm), Spacer(1, 6)]

    # --- Line items ---
    head = ["#", "Description", "Qty", "Rate", "Disc%", "GST%", "Amount"]
    data = [[Paragraph(h, style("h", 8, bold=True, color=colors.white,
             align="right" if h in ("Qty", "Rate", "Disc%", "GST%", "Amount") else "left"))
             for h in head]]
    for i, ln in enumerate(quote.lines, 1):
        data.append([
            Paragraph(str(i), p_norm),
            Paragraph(ln.description or "", p_norm),
            Paragraph(str(ln.quantity), p_right),
            Paragraph(_inr(ln.unit_price), p_right),
            Paragraph(f"{Decimal(ln.discount_percent):g}", p_right),
            Paragraph(f"{Decimal(ln.gst_percent):g}", p_right),
            Paragraph(_inr(ln.line_total), p_right),
        ])
    col_w = [W * 0.05, W * 0.39, W * 0.08, W * 0.15, W * 0.09, W * 0.09, W * 0.15]
    tbl = Table(data, colWidths=col_w, repeatRows=1)
    ts = [
        ("BACKGROUND", (0, 0), (-1, 0), accent),
        ("GRID", (0, 0), (-1, -1), 0.4, grid),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("TOPPADDING", (0, 0), (-1, -1), 3),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ]
    for r in range(1, len(data)):
        if r % 2 == 0:
            ts.append(("BACKGROUND", (0, r), (-1, r), zebra))
    tbl.setStyle(TableStyle(ts))
    story += [tbl, Spacer(1, 8)]

    # --- Totals ---
    tot_rows = [
        ["Subtotal", _inr(quote.subtotal)],
        ["Discount", f"- {_inr(quote.discount_total)}"],
        ["GST", _inr(quote.gst_total)],
        ["Total", _inr(quote.total)],
    ]
    tot = Table(
        [[Paragraph(k, p_bold if k == "Total" else p_norm),
          Paragraph(v, style("tv", 8.5, bold=(k == "Total"), align="right"))]
         for k, v in tot_rows],
        colWidths=[W * 0.25, W * 0.25],
    )
    tot.setStyle(TableStyle([
        ("ALIGN", (1, 0), (1, -1), "RIGHT"),
        ("LINEABOVE", (0, -1), (-1, -1), 0.6, accent),
        ("TOPPADDING", (0, 0), (-1, -1), 2),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
    ]))
    holder = Table([[Paragraph("", p_norm), tot]], colWidths=[W * 0.5, W * 0.5])
    holder.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP")]))
    story += [holder]

    if quote.notes:
        story += [Spacer(1, 10), Paragraph("Notes", p_bold), Paragraph(quote.notes, p_small)]

    doc.build(story)
    return buf.getvalue()
