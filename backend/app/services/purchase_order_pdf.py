"""Purchase order PDF (SOW §12) — a vendor-facing document. Reuses the invoice
PDF font setup (₹ glyph) + the delivery receipt's visual language."""

from __future__ import annotations

from io import BytesIO

from app.models.franchise import Franchise
from app.models.purchase_order import PurchaseOrder
from app.services.invoice_service import _ensure_fonts, _inr


def render_purchase_order_pdf(po: PurchaseOrder, buyer: Franchise | None) -> bytes:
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

    p_norm = style("n", 9)
    p_r = style("r", 9, align="right")
    p_label = style("l", 8.5, color=colors.HexColor("#555555"))
    p_title = style("t", 16, bold=True, color=accent)
    p_h = style("h", 11, bold=True)
    p_th = style("th", 8.5, bold=True, color=colors.white)

    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=16 * mm, bottomMargin=16 * mm,
        leftMargin=16 * mm, rightMargin=16 * mm, title=po.po_number,
    )
    W = A4[0] - 32 * mm
    story: list = []

    buyer_name = buyer.name if buyer else "UPS4ME (Head Office)"
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        story += [_logo, Spacer(1, 6)]
    story += [
        Paragraph(buyer_name, p_title),
        Paragraph("Purchase Order", p_h),
        Spacer(1, 8),
    ]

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

    vendor = po.vendor
    meta_rows = [
        ("PO Number", po.po_number),
        ("Status", (po.status or "").replace("_", " ").title()),
        ("Vendor", vendor.name if vendor else None),
        ("Vendor Contact", getattr(vendor, "contact_person", None) if vendor else None),
        ("Source Address", po.source_address),
        ("Delivery Address", po.delivery_address),
        ("Expected Delivery",
         po.expected_delivery_on.strftime("%d %b %Y") if po.expected_delivery_on else None),
    ]
    story += [kv_table(meta_rows), Spacer(1, 10)]

    # Line items — unit cost is GST-EXCLUSIVE; GST shown separately.
    from decimal import ROUND_HALF_UP, Decimal
    story += [Paragraph("Items", p_h), Spacer(1, 4)]
    header = [Paragraph("#", p_th), Paragraph("Description", p_th),
              Paragraph("Qty", p_th), Paragraph("Rate", p_th), Paragraph("GST%", p_th),
              Paragraph("Taxable", p_th), Paragraph("Total", p_th)]
    rows = [header]
    subtotal = gst_total = Decimal("0")
    for i, ln in enumerate(po.lines, start=1):
        taxable = Decimal(ln.line_total)  # unit_cost * qty (excl GST)
        rate = Decimal(ln.gst_percent) if ln.gst_percent is not None else Decimal("0")
        line_gst = (taxable * rate / 100).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
        subtotal += taxable
        gst_total += line_gst
        rows.append([
            Paragraph(str(i), p_norm),
            Paragraph(ln.description, p_norm),
            Paragraph(str(ln.quantity), p_r),
            Paragraph(_inr(ln.unit_cost), p_r),
            Paragraph(f"{rate:g}%" if ln.gst_percent is not None else "—", p_r),
            Paragraph(_inr(taxable), p_r),
            Paragraph(_inr(taxable + line_gst), p_r),
        ])
    grand = subtotal + gst_total
    tb = lambda s: style("tb", 9, bold=True, align="right")  # noqa: E731
    tb2 = style("tb2", 9, bold=True, align="right")
    for label, val, strong in (("Subtotal (excl. GST)", subtotal, False), ("GST", gst_total, False), ("Grand Total", grand, True)):
        rows.append([
            Paragraph("", p_norm), Paragraph("", p_norm), Paragraph("", p_norm),
            Paragraph("", p_norm), Paragraph("", p_norm),
            Paragraph(label, tb2 if strong else tb(label)),
            Paragraph(_inr(val), tb2 if strong else style("tv", 9, align="right")),
        ])
    t = Table(rows, colWidths=[W * 0.05, W * 0.37, W * 0.08, W * 0.13, W * 0.09, W * 0.14, W * 0.14])
    ts = [
        ("BACKGROUND", (0, 0), (-1, 0), accent),
        ("GRID", (0, 0), (-1, len(po.lines)), 0.3, grid),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
        ("LINEABOVE", (0, len(po.lines) + 1), (-1, len(po.lines) + 1), 0.6, accent),
    ]
    for r in range(1, len(po.lines) + 1):
        if r % 2 == 0:
            ts.append(("BACKGROUND", (0, r), (-1, r), zebra))
    t.setStyle(TableStyle(ts))
    story += [t]

    if po.notes:
        story += [Spacer(1, 10), Paragraph("Notes", p_h), Spacer(1, 2), Paragraph(po.notes, p_norm)]

    doc.build(story)
    return buf.getvalue()
