"""Delivery receipt PDF (SOW §6). Reuses the invoice PDF's font setup so the ₹ glyph
renders and mirrors its visual language across the customer-facing documents."""

from __future__ import annotations

from io import BytesIO

from app.models.franchise import Franchise
from app.models.order import DeliveryType, Order
from app.services.invoice_service import _ensure_fonts

_DELIVERY_LABELS = {
    DeliveryType.SELF.value: "Self pickup (customer collected)",
    DeliveryType.THIRD_PARTY.value: "Third-party courier",
    DeliveryType.COMPANY_DISPATCHED.value: "Company dispatched",
}


def render_delivery_receipt_pdf(order: Order, seller: Franchise | None) -> bytes:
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
    p_label = style("l", 8.5, color=colors.HexColor("#555555"))
    p_title = style("t", 16, bold=True, color=accent)
    p_h = style("h", 11, bold=True)

    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=16 * mm, bottomMargin=16 * mm,
        leftMargin=16 * mm, rightMargin=16 * mm, title=f"{order.order_number}-delivery",
    )
    W = A4[0] - 32 * mm
    story: list = []

    seller_name = seller.name if seller else "UPS4ME"
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        story += [_logo, Spacer(1, 6)]
    story += [
        Paragraph(seller_name, p_title),
        Paragraph("Delivery Receipt", p_h),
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

    dtype = order.delivery_type or ""
    meta_rows = [
        ("Order Number", order.order_number),
        ("Customer", order.customer_name),
        ("Delivery Type", _DELIVERY_LABELS.get(dtype, dtype or "—")),
    ]
    if dtype == DeliveryType.THIRD_PARTY.value:
        meta_rows += [
            ("Courier", order.courier_name),
            ("Transport Number", order.transport_number),
        ]
    elif dtype == DeliveryType.COMPANY_DISPATCHED.value:
        meta_rows += [
            ("Transporter", order.transporter_name),
            ("Transport Number", order.transport_number),
        ]
    if dtype != DeliveryType.SELF.value:
        meta_rows.append((
            "Shipping Address",
            order.shipping_address,
        ))
        meta_rows.append((
            "Expected Delivery",
            order.expected_delivery_on.isoformat() if order.expected_delivery_on else None,
        ))
    story += [kv_table(meta_rows), Spacer(1, 10)]

    story += [Paragraph("Dispatch &amp; Delivery", p_h), Spacer(1, 4)]
    status_rows = [
        ("Dispatch Status", (order.dispatch_status or "").replace("_", " ").title()),
        ("Dispatched On", order.dispatched_on.isoformat() if order.dispatched_on else None),
        ("Delivered On", order.delivered_on.isoformat() if order.delivered_on else None),
        ("Received By", order.received_by),
    ]
    if order.damage_shortage_report:
        status_rows.append(("Damage / Shortage", order.damage_shortage_report))
    if order.customer_remarks:
        status_rows.append(("Customer Remarks", order.customer_remarks))
    story += [kv_table(status_rows)]

    doc.build(story)
    return buf.getvalue()
