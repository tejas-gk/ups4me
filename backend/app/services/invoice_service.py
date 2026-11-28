"""Invoice logic (SOW §10/§11): generate a GST invoice from an order by
snapshotting the order's quotation lines, and render a GST-compliant tax-invoice PDF."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone
from decimal import ROUND_HALF_UP, Decimal
from io import BytesIO
from pathlib import Path

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError, ValidationError
from app.core.permissions import Role
from app.deps.scoping import (
    assert_can_access,
    attach_expected_delivery,
    attach_franchise_names,
    scope_query,
)
from app.models.customer import Customer
from app.models.franchise import Franchise
from app.models.invoice import Invoice, InvoiceKind, InvoiceLine, InvoiceStatus
from app.models.order import Order
from app.models.order_product_serial import OrderProductSerial
from app.models.product import Product
from app.models.quotation import Quotation
from app.models.user import User
from app.schemas.invoice import InvoiceCreate
from app.services import code_service, order_service
from app.services.notification.events import Audience, Event, emit_safe

_Q2 = Decimal("0.01")


def _money(v: Decimal) -> Decimal:
    return Decimal(v).quantize(_Q2, rounding=ROUND_HALF_UP)


def _now() -> datetime:
    return datetime.now(timezone.utc)


async def _next_invoice_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "invoice", franchise_id=franchise_id)


async def list_invoices(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    order_id: uuid.UUID | None = None,
    status: str | None = None,
    customer_id: uuid.UUID | None = None,
) -> tuple[list[Invoice], int]:
    stmt = scope_query(select(Invoice), Invoice, actor)
    if order_id:
        stmt = stmt.where(Invoice.order_id == order_id)
    if customer_id:
        stmt = stmt.where(Invoice.customer_id == customer_id)
    if status:
        stmt = stmt.where(Invoice.status == status)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Invoice.created_at.desc()).limit(page_size).offset((page - 1) * page_size)
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    await attach_expected_delivery(db, items, order_id_attr="order_id")
    return items, int(total or 0)


async def get_invoice(db: AsyncSession, actor: User, invoice_id: uuid.UUID) -> Invoice:
    inv = await db.get(Invoice, invoice_id)
    if not inv:
        raise NotFoundError("Invoice not found")
    assert_can_access(inv.franchise_id, actor)
    await attach_expected_delivery(db, [inv], order_id_attr="order_id")
    return inv


async def generate_from_order(
    db: AsyncSession, actor: User, data: InvoiceCreate
) -> Invoice:
    order = await db.get(Order, data.order_id)
    if not order:
        raise NotFoundError("Order not found")
    assert_can_access(order.franchise_id, actor)

    # One live invoice per order.
    existing = await db.scalar(
        select(Invoice).where(
            Invoice.order_id == order.id, Invoice.status != InvoiceStatus.CANCELLED.value
        )
    )
    if existing is not None:
        raise ConflictError(f"Invoice {existing.invoice_number} already exists for this order")

    if order.quotation_id is None:
        raise ValidationError("This order has no linked quotation to invoice")
    quote = await db.get(Quotation, order.quotation_id)
    if quote is None or not quote.lines:
        raise ValidationError("The order's quotation has no line items to invoice")

    # Serials must be captured on the order first: every own-brand unit needs a
    # UPS4ME serial before the invoice (which carries them) can be generated.
    serials = list(
        await db.scalars(
            select(OrderProductSerial).where(OrderProductSerial.order_id == order.id)
        )
    )
    serials_by_product: dict[uuid.UUID, list[str]] = {}
    for s in serials:
        if s.product_id and s.ups4me_serial:
            serials_by_product.setdefault(s.product_id, []).append(s.ups4me_serial)
    for ql in quote.lines:
        if ql.product_id is None:
            continue
        product = await db.get(Product, ql.product_id)
        if product is not None and product.is_own_brand:
            have = len(serials_by_product.get(ql.product_id, []))
            if have < ql.quantity:
                raise ValidationError(
                    "Define the UPS4ME serial numbers for all units before generating the invoice"
                )

    seller = await db.get(Franchise, order.franchise_id)
    buyer = await db.get(Customer, order.customer_id)

    # Place-of-supply → intra-state (CGST+SGST) vs inter-state (IGST). Default to
    # intra-state when the buyer's state is unknown (same as the seller).
    seller_code = (seller.state_code if seller else None) or None
    buyer_code = (buyer.state_code if buyer else None) or None
    intra_state = (buyer_code is None) or (seller_code is not None and seller_code == buyer_code)
    gst = Decimal(quote.gst_total)
    if intra_state:
        cgst = sgst = _money(gst / 2)
        igst = Decimal("0")
    else:
        igst = _money(gst)
        cgst = sgst = Decimal("0")

    invoice = Invoice(
        franchise_id=order.franchise_id,
        invoice_number=await _next_invoice_number(db, order.franchise_id),
        order_id=order.id,
        customer_id=order.customer_id,
        customer_name=order.customer_name,
        customer_gstin=data.customer_gstin or (buyer.gstin if buyer else None),
        customer_address=(buyer.billing_address or buyer.site_address) if buyer else None,
        ship_to_address=order.shipping_address or ((buyer.site_address if buyer else None)),
        customer_state=buyer.state if buyer else None,
        place_of_supply=(buyer.state if buyer and buyer.state else (seller.state if seller else None)),
        reverse_charge=False,
        status=InvoiceStatus.ISSUED.value,
        subtotal=quote.subtotal,
        discount_total=quote.discount_total,
        gst_total=quote.gst_total,
        cgst=cgst,
        sgst=sgst,
        igst=igst,
        total=quote.total,
        issued_at=_now(),
        created_by_id=actor.id,
        notes=data.notes,
    )
    for ql in quote.lines:
        hsn = None
        if ql.product_id:
            product = await db.get(Product, ql.product_id)
            hsn = product.hsn_code if product else None
        line_serials = list(serials_by_product.get(ql.product_id, [])) if ql.product_id else []
        invoice.lines.append(
            InvoiceLine(
                product_id=ql.product_id,
                description=ql.description,
                hsn_code=hsn,
                ups4me_serials=line_serials[: ql.quantity],
                unit_price=ql.unit_price,
                quantity=ql.quantity,
                discount_percent=ql.discount_percent,
                gst_percent=ql.gst_percent,
                line_total=ql.line_total,
            )
        )
    db.add(invoice)
    await db.commit()
    await db.refresh(invoice)

    ctx = {
        "message": (
            f"Invoice {invoice.invoice_number} ({invoice.customer_name}, "
            f"₹{invoice.total}) was generated."
        ),
        "category": "invoice",
        "data": {
            "invoice_id": str(invoice.id),
            "invoice_number": invoice.invoice_number,
            "order_id": str(order.id),
        },
    }
    await emit_safe(
        event=Event.INVOICE_GENERATED,
        context=ctx,
        audience=Audience(franchise_id=str(invoice.franchise_id)),
    )
    # Customer-facing: send the invoice to the customer (WhatsApp/email per the matrix).
    await emit_safe(
        event=Event.CONSUMER_INVOICE_SHARED,
        context={
            "category": "invoice",
            "data": {
                "customer_id": str(invoice.customer_id),
                "ref_id": str(invoice.id),
                "doc_number": invoice.invoice_number,
                "amount": f"{invoice.total}",
            },
        },
        audience=Audience(franchise_id=str(invoice.franchise_id)),
    )
    # Workflow transfer (Note 05 / #26): billing hands responsibility to Customer
    # Support. Surfaced as an in-app alert to the franchise's support team.
    await emit_safe(
        event=Event.ORDER_HANDOVER,
        context={
            "message": (
                f"Billing complete for {order.order_number} ({order.customer_name}). "
                "Begin customer handover — coordinate installation scheduling and support."
            ),
            "category": "order",
            "data": {"order_id": str(order.id), "order_number": order.order_number},
        },
        audience=Audience(franchise_id=str(order.franchise_id)),
    )
    return invoice


async def generate_manual(
    db: AsyncSession,
    actor: User,
    *,
    customer_id: uuid.UUID,
    kind: str,
    description: str,
    amount,
    gst_percent=Decimal("18"),
    order_id: uuid.UUID | None = None,
) -> Invoice:
    """A single-line, order-less GST invoice for a warranty extension or AMC. The
    entered ``amount`` is the taxable value; GST is added on top."""
    buyer = await db.get(Customer, customer_id)
    if buyer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(buyer.franchise_id, actor)
    seller = await db.get(Franchise, buyer.franchise_id)
    seller_code = (seller.state_code if seller else None) or None
    buyer_code = (buyer.state_code if buyer else None) or None
    intra_state = (buyer_code is None) or (seller_code is not None and seller_code == buyer_code)

    taxable = _money(Decimal(str(amount)))
    gst = _money(taxable * Decimal(str(gst_percent)) / 100)
    if intra_state:
        cgst = sgst = _money(gst / 2)
        igst = Decimal("0")
    else:
        igst = gst
        cgst = sgst = Decimal("0")
    total = _money(taxable + gst)

    invoice = Invoice(
        franchise_id=buyer.franchise_id,
        invoice_number=await _next_invoice_number(db, buyer.franchise_id),
        kind=kind,
        order_id=order_id,
        customer_id=buyer.id,
        customer_name=buyer.name,
        customer_gstin=buyer.gstin,
        customer_address=buyer.billing_address or buyer.site_address,
        customer_state=buyer.state,
        place_of_supply=buyer.state or (seller.state if seller else None),
        reverse_charge=False,
        status=InvoiceStatus.ISSUED.value,
        subtotal=taxable,
        discount_total=Decimal("0"),
        gst_total=gst,
        cgst=cgst,
        sgst=sgst,
        igst=igst,
        total=total,
        issued_at=_now(),
        created_by_id=actor.id,
    )
    invoice.lines.append(
        InvoiceLine(
            description=description,
            unit_price=taxable,
            quantity=1,
            gst_percent=Decimal(str(gst_percent)),
            line_total=total,
        )
    )
    db.add(invoice)
    await db.commit()
    await db.refresh(invoice)
    await emit_safe(
        event=Event.INVOICE_GENERATED,
        context={
            "message": f"Invoice {invoice.invoice_number} ({invoice.customer_name}, ₹{invoice.total}) was generated.",
            "category": "invoice",
            "data": {"invoice_id": str(invoice.id), "invoice_number": invoice.invoice_number, "kind": kind},
        },
        audience=Audience(),
    )
    return invoice


async def generate_service_invoice(
    db: AsyncSession,
    actor: User,
    *,
    customer_id: uuid.UUID,
    lines: list[tuple[str, object]],
    gst_percent=Decimal("18"),
    order_id: uuid.UUID | None = None,
) -> Invoice:
    """A multi-line service invoice (labour + spare parts). Each ``lines`` entry is
    (description, taxable_amount); GST is added on top per the place-of-supply split."""
    from app.models.invoice import InvoiceKind

    buyer = await db.get(Customer, customer_id)
    if buyer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(buyer.franchise_id, actor)
    seller = await db.get(Franchise, buyer.franchise_id)
    seller_code = (seller.state_code if seller else None) or None
    buyer_code = (buyer.state_code if buyer else None) or None
    intra_state = (buyer_code is None) or (seller_code is not None and seller_code == buyer_code)

    rate = Decimal(str(gst_percent))
    inv_lines: list[InvoiceLine] = []
    subtotal = Decimal("0")
    gst_total = Decimal("0")
    for desc, amount in lines:
        t = _money(Decimal(str(amount)))
        g = _money(t * rate / 100)
        inv_lines.append(
            InvoiceLine(description=desc, unit_price=t, quantity=1, gst_percent=rate, line_total=_money(t + g))
        )
        subtotal += t
        gst_total += g
    if intra_state:
        cgst = sgst = _money(gst_total / 2)
        igst = Decimal("0")
    else:
        igst = gst_total
        cgst = sgst = Decimal("0")
    total = _money(subtotal + gst_total)

    invoice = Invoice(
        franchise_id=buyer.franchise_id,
        invoice_number=await _next_invoice_number(db, buyer.franchise_id),
        kind=InvoiceKind.SERVICE.value,
        order_id=order_id,
        customer_id=buyer.id,
        customer_name=buyer.name,
        customer_gstin=buyer.gstin,
        customer_address=buyer.billing_address or buyer.site_address,
        customer_state=buyer.state,
        place_of_supply=buyer.state or (seller.state if seller else None),
        reverse_charge=False,
        status=InvoiceStatus.ISSUED.value,
        subtotal=_money(subtotal),
        discount_total=Decimal("0"),
        gst_total=_money(gst_total),
        cgst=cgst,
        sgst=sgst,
        igst=igst,
        total=total,
        issued_at=_now(),
        created_by_id=actor.id,
    )
    for ln in inv_lines:
        invoice.lines.append(ln)
    db.add(invoice)
    await db.commit()
    await db.refresh(invoice)
    await emit_safe(
        event=Event.INVOICE_GENERATED,
        context={
            "message": f"Service invoice {invoice.invoice_number} (₹{invoice.total}) was generated.",
            "category": "invoice",
            "data": {"invoice_id": str(invoice.id), "invoice_number": invoice.invoice_number, "kind": "service"},
        },
        audience=Audience(),
    )
    return invoice


async def update_status(
    db: AsyncSession, actor: User, invoice_id: uuid.UUID, status: InvoiceStatus
) -> Invoice:
    inv = await get_invoice(db, actor, invoice_id)
    inv.status = status.value
    await db.commit()
    await db.refresh(inv)
    # Marking the invoice paid settles the order's payment too: record a full payment
    # (which sets payment_status=paid, updates amount_paid, closes a paid+installed
    # order and writes the audit entry). Skip if the balance is already settled.
    if status == InvoiceStatus.PAID and inv.order_id is not None:
        from app.models.order_payment import PaymentType
        from app.schemas.order import OrderPaymentIn

        order = await db.get(Order, inv.order_id)
        if order is not None and Decimal(order.amount_paid or 0) < Decimal(order.total_amount):
            await order_service.record_payment(
                db, actor, inv.order_id, OrderPaymentIn(payment_type=PaymentType.FULL)
            )
    return inv


# ---------------------------------------------------------------------------
# Amount-in-words (Indian numbering)
# ---------------------------------------------------------------------------
_ONES = [
    "", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine",
    "Ten", "Eleven", "Twelve", "Thirteen", "Fourteen", "Fifteen", "Sixteen",
    "Seventeen", "Eighteen", "Nineteen",
]
_TENS = ["", "", "Twenty", "Thirty", "Forty", "Fifty", "Sixty", "Seventy", "Eighty", "Ninety"]


def _two(n: int) -> str:
    if n < 20:
        return _ONES[n]
    return (_TENS[n // 10] + (" " + _ONES[n % 10] if n % 10 else "")).strip()


def _three(n: int) -> str:
    h, r = divmod(n, 100)
    parts = []
    if h:
        parts.append(_ONES[h] + " Hundred")
    if r:
        parts.append(_two(r))
    return " ".join(parts)


def _amount_in_words(amount: Decimal) -> str:
    """Indian-numbering rupees in words (e.g. 1,23,456 -> 'One Lakh ...')."""
    rupees = int(amount)
    if rupees == 0:
        return "Zero Rupees Only"
    crore, rem = divmod(rupees, 10_000_000)
    lakh, rem = divmod(rem, 100_000)
    thousand, rem = divmod(rem, 1_000)
    out = []
    if crore:
        out.append(_three(crore) + " Crore")
    if lakh:
        out.append(_two(lakh) + " Lakh")
    if thousand:
        out.append(_two(thousand) + " Thousand")
    if rem:
        out.append(_three(rem))
    return " ".join(out).strip() + " Rupees Only"


# ---------------------------------------------------------------------------
# PDF rendering (reportlab, generated on demand — no storage)
# ---------------------------------------------------------------------------
# Register a Unicode TTF so the ₹ glyph renders; fall back to Helvetica + "Rs.".
_FONT = "Helvetica"
_FONT_B = "Helvetica-Bold"
_RUPEE = "Rs. "
_fonts_ready = False


def _ensure_fonts() -> None:
    global _FONT, _FONT_B, _RUPEE, _fonts_ready
    if _fonts_ready:
        return
    _fonts_ready = True
    try:
        from reportlab.pdfbase import pdfmetrics
        from reportlab.pdfbase.ttfonts import TTFont

        base = Path(__file__).resolve().parent.parent / "assets" / "fonts"
        pdfmetrics.registerFont(TTFont("DejaVuSans", str(base / "DejaVuSans.ttf")))
        pdfmetrics.registerFont(TTFont("DejaVuSans-Bold", str(base / "DejaVuSans-Bold.ttf")))
        _FONT, _FONT_B, _RUPEE = "DejaVuSans", "DejaVuSans-Bold", "₹ "
    except Exception:  # noqa: BLE001 — keep the Helvetica/"Rs." fallback
        pass


def _inr(v) -> str:
    return f"{_RUPEE}{Decimal(v):,.2f}"


def render_invoice_pdf(invoice: Invoice, seller: Franchise | None) -> bytes:
    """Render a GST-compliant tax invoice to PDF bytes."""
    _ensure_fonts()
    from reportlab.lib import colors
    from reportlab.lib.enums import TA_CENTER, TA_RIGHT
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.units import mm
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

    from app.services.pdf_assets import logo_flowable

    accent = colors.HexColor("#7A5AF8")
    grid = colors.HexColor("#D8D8E0")
    zebra = colors.HexColor("#F6F6FA")

    def style(name, size=9, bold=False, align="left", color=colors.black, leading=None):
        return ParagraphStyle(
            name, fontName=_FONT_B if bold else _FONT, fontSize=size,
            leading=leading or size + 2.5, alignment={"left": 0, "center": TA_CENTER, "right": TA_RIGHT}[align],
            textColor=color,
        )

    p_norm = style("n", 8.5)
    p_small = style("s", 7.8, color=colors.HexColor("#555555"))
    p_bold = style("b", 8.5, bold=True)

    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf, pagesize=A4, topMargin=14 * mm, bottomMargin=14 * mm,
        leftMargin=14 * mm, rightMargin=14 * mm, title=invoice.invoice_number,
    )
    W = A4[0] - 28 * mm  # usable width
    story: list = []

    # --- Brand logo ---
    _logo = logo_flowable(100)
    if _logo is not None:
        _logo.hAlign = "LEFT"
        story.append(_logo)
        story.append(Spacer(1, 6))

    # --- Title band ---
    story.append(Paragraph("TAX INVOICE", style("t", 15, bold=True, align="center", color=accent)))
    story.append(Paragraph("(ORIGINAL FOR RECIPIENT)", style("t2", 8, align="center", color=colors.HexColor("#777777"))))
    story.append(Spacer(1, 8))

    # --- Seller / invoice-meta box ---
    seller_name = seller.name if seller else "UPS4ME"
    seller_bits = [f"<b>{seller_name}</b>", "Powered by UPS4ME"]
    if seller and seller.address:
        seller_bits.append(seller.address)
    if seller and (seller.state or seller.state_code):
        seller_bits.append(f"State: {seller.state or ''} ({seller.state_code or '-'})")
    seller_bits.append(f"GSTIN: {seller.gstin if seller and seller.gstin else '—'}")
    if seller and seller.pan:
        seller_bits.append(f"PAN: {seller.pan}")

    issued = invoice.issued_at or invoice.created_at
    issued_str = issued.strftime("%d %b %Y") if issued else ""
    meta_bits = [
        f"<b>Invoice No:</b> {invoice.invoice_number}",
        f"<b>Date:</b> {issued_str}",
        f"<b>Place of Supply:</b> {invoice.place_of_supply or '—'}",
        f"<b>Reverse Charge:</b> {'Yes' if invoice.reverse_charge else 'No'}",
        f"<b>Status:</b> {invoice.status.title()}",
    ]
    head = Table(
        [[Paragraph("<br/>".join(seller_bits), p_norm), Paragraph("<br/>".join(meta_bits), p_norm)]],
        colWidths=[W * 0.58, W * 0.42],
    )
    head.setStyle(TableStyle([
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("BOX", (0, 0), (-1, -1), 0.6, grid),
        ("LINEAFTER", (0, 0), (0, 0), 0.6, grid),
        ("LEFTPADDING", (0, 0), (-1, -1), 8), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
        ("TOPPADDING", (0, 0), (-1, -1), 7), ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
    ]))
    story.append(head)

    # --- Buyer box ---
    buyer_bits = [f"<b>Bill To:</b> {invoice.customer_name}"]
    if invoice.customer_address:
        buyer_bits.append(invoice.customer_address)
    if invoice.customer_state:
        buyer_bits.append(f"State: {invoice.customer_state}")
    buyer_bits.append(f"GSTIN: {invoice.customer_gstin or '—'}")
    # Ship-To (delivery) address; fall back to the billing address when not captured.
    ship_addr = invoice.ship_to_address or invoice.customer_address
    ship_bits = [f"<b>Ship To:</b> {invoice.customer_name}"]
    if ship_addr:
        ship_bits.append(ship_addr)
    buyer = Table(
        [[
            Paragraph("<br/>".join(buyer_bits), p_norm),
            Paragraph("<br/>".join(ship_bits), p_norm),
        ]],
        colWidths=[W / 2, W / 2],
    )
    buyer.setStyle(TableStyle([
        ("BOX", (0, 0), (-1, -1), 0.6, grid),
        ("LINEAFTER", (0, 0), (0, 0), 0.6, grid),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 8), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
        ("TOPPADDING", (0, 0), (-1, -1), 6), ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
    ]))
    story.append(buyer)
    story.append(Spacer(1, 8))

    # --- Line items ---
    header = ["#", "Description", "HSN", "Qty", "Rate", "Disc%", "Taxable", "GST%", "Amount"]
    rows = [[Paragraph(f"<b>{h}</b>", style("h", 8, bold=True, align="center", color=colors.white)) for h in header]]
    hsn_summary: dict[str, list[Decimal]] = {}
    for i, ln in enumerate(invoice.lines, 1):
        gross = Decimal(ln.unit_price) * Decimal(ln.quantity)
        disc_amt = gross * Decimal(ln.discount_percent) / 100
        taxable = _money(gross - disc_amt)
        tax = _money(taxable * Decimal(ln.gst_percent) / 100)
        key = ln.hsn_code or "-"
        agg = hsn_summary.setdefault(key, [Decimal("0"), Decimal("0")])
        agg[0] += taxable
        agg[1] += tax
        desc = ln.description
        serials = [s for s in (ln.ups4me_serials or []) if s]
        if serials:
            desc = f"{desc}<br/><font size='6.5' color='#666666'>S/N: {', '.join(serials)}</font>"
        rows.append([
            str(i),
            Paragraph(desc, p_norm),
            key,
            str(ln.quantity),
            f"{Decimal(ln.unit_price):,.2f}",
            f"{Decimal(ln.discount_percent):g}",
            f"{taxable:,.2f}",
            f"{Decimal(ln.gst_percent):g}",
            f"{Decimal(ln.line_total):,.2f}",
        ])
    col = [8, 58, 16, 12, 22, 14, 24, 14, 26]
    scale = W / (sum(col) * mm)
    line_tbl = Table(rows, colWidths=[c * mm * scale for c in col], repeatRows=1)
    line_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), accent),
        ("FONTNAME", (0, 0), (-1, -1), _FONT),
        ("FONTSIZE", (0, 1), (-1, -1), 8),
        ("GRID", (0, 0), (-1, -1), 0.4, grid),
        ("ALIGN", (3, 1), (-1, -1), "RIGHT"),
        ("ALIGN", (0, 0), (0, -1), "CENTER"), ("ALIGN", (2, 0), (2, -1), "CENTER"),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, zebra]),
        ("TOPPADDING", (0, 0), (-1, -1), 4), ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    story.append(line_tbl)
    story.append(Spacer(1, 8))

    # --- HSN summary + tax totals side by side ---
    hsn_rows = [[Paragraph("<b>HSN/SAC</b>", p_bold), Paragraph("<b>Taxable</b>", p_bold), Paragraph("<b>Tax</b>", p_bold)]]
    for k, (txbl, tx) in hsn_summary.items():
        hsn_rows.append([k, f"{_money(txbl):,.2f}", f"{_money(tx):,.2f}"])
    hsn_tbl = Table(hsn_rows, colWidths=[W * 0.22, W * 0.16, W * 0.14])
    hsn_tbl.setStyle(TableStyle([
        ("FONTNAME", (0, 0), (-1, -1), _FONT), ("FONTSIZE", (0, 0), (-1, -1), 7.8),
        ("GRID", (0, 0), (-1, -1), 0.4, grid),
        ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
        ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ]))

    taxable_total = _money(Decimal(invoice.subtotal) - Decimal(invoice.discount_total))
    tot_lines = [["Taxable Value", f"{taxable_total:,.2f}"]]
    if Decimal(invoice.igst) > 0:
        tot_lines.append(["IGST", f"{Decimal(invoice.igst):,.2f}"])
    else:
        tot_lines.append(["CGST", f"{Decimal(invoice.cgst):,.2f}"])
        tot_lines.append(["SGST", f"{Decimal(invoice.sgst):,.2f}"])
    round_off = _money(Decimal(invoice.total) - (taxable_total + Decimal(invoice.cgst) + Decimal(invoice.sgst) + Decimal(invoice.igst)))
    if round_off != 0:
        tot_lines.append(["Round Off", f"{round_off:,.2f}"])
    tot_lines.append(["Grand Total", _inr(invoice.total)])
    tot_tbl = Table(tot_lines, colWidths=[W * 0.24, W * 0.24])
    tot_tbl.setStyle(TableStyle([
        ("FONTNAME", (0, 0), (-1, -2), _FONT), ("FONTNAME", (0, -1), (-1, -1), _FONT_B),
        ("FONTSIZE", (0, 0), (-1, -1), 9),
        ("ALIGN", (1, 0), (1, -1), "RIGHT"),
        ("LINEABOVE", (0, -1), (-1, -1), 0.8, colors.black),
        ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ]))
    summary = Table([[hsn_tbl, tot_tbl]], colWidths=[W * 0.52, W * 0.48])
    summary.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP")]))
    story.append(summary)
    story.append(Spacer(1, 8))

    story.append(Paragraph(f"<b>Amount in words:</b> {_amount_in_words(Decimal(invoice.total))}", p_norm))
    story.append(Spacer(1, 10))

    # --- Bank + declaration + signatory ---
    bank_bits = []
    if seller and seller.bank_name:
        bank_bits.append(f"<b>Bank:</b> {seller.bank_name}")
    if seller and seller.bank_account:
        bank_bits.append(f"<b>A/C:</b> {seller.bank_account}")
    if seller and seller.bank_ifsc:
        bank_bits.append(f"<b>IFSC:</b> {seller.bank_ifsc}")
    left = Paragraph(
        ("<br/>".join(bank_bits) + "<br/><br/>" if bank_bits else "")
        + "<i>Declaration:</i> We declare that this invoice shows the actual price of the "
        "goods described and that all particulars are true and correct.",
        p_small,
    )
    right = Paragraph(
        f"For <b>{seller_name}</b><br/><br/><br/>Authorised Signatory", style("sig", 8.5, align="right")
    )
    foot = Table([[left, right]], colWidths=[W * 0.62, W * 0.38])
    foot.setStyle(TableStyle([
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("BOX", (0, 0), (-1, -1), 0.6, grid),
        ("LEFTPADDING", (0, 0), (-1, -1), 8), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
        ("TOPPADDING", (0, 0), (-1, -1), 7), ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
    ]))
    story.append(foot)
    story.append(Spacer(1, 6))
    story.append(Paragraph("This is a computer-generated invoice and does not require a physical signature.", style("f", 7, align="center", color=colors.HexColor("#999999"))))

    doc.build(story)
    return buf.getvalue()


async def render_pdf(db: AsyncSession, actor: User, invoice_id: uuid.UUID) -> tuple[bytes, str]:
    inv = await get_invoice(db, actor, invoice_id)
    seller = await db.get(Franchise, inv.franchise_id)
    return render_invoice_pdf(inv, seller), inv.invoice_number
