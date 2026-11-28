"""Excel (.xlsx) exports for finance/HO (spec 8.2).

A small generic workbook builder plus scoped exporters that respect the caller's
franchise scope and the same filters as the on-screen tables. PDFs continue to be
produced per-document by the ``*_pdf`` services; this module owns the tabular
data exports finance needs for reconciliation.
"""

from __future__ import annotations

import io
import uuid
from datetime import date

from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.deps.scoping import scope_query
from app.models.customer import Customer
from app.models.invoice import Invoice
from app.models.order import Order
from app.models.user import User
from app.schemas.finance import FinanceAnalyticsOut

_HEADER_FILL = PatternFill("solid", fgColor="4B3FA7")
_HEADER_FONT = Font(bold=True, color="FFFFFF")


def build_workbook(sheets: list[tuple[str, list[str], list[list]]]) -> bytes:
    """Build an .xlsx from ``(sheet_title, headers, rows)`` tuples → bytes."""
    wb = Workbook()
    wb.remove(wb.active)
    for title, headers, rows in sheets:
        ws = wb.create_sheet(title[:31] or "Sheet")
        ws.append(headers)
        for cell in ws[1]:
            cell.fill = _HEADER_FILL
            cell.font = _HEADER_FONT
            cell.alignment = Alignment(horizontal="center")
        for r in rows:
            ws.append(r)
        # Auto-ish column widths from the longest cell in each column.
        for i, _ in enumerate(headers, 1):
            longest = max(
                [len(str(headers[i - 1]))] + [len(str(r[i - 1])) for r in rows if i - 1 < len(r)],
                default=10,
            )
            ws.column_dimensions[get_column_letter(i)].width = min(48, max(10, longest + 2))
        ws.freeze_panes = "A2"
    buf = io.BytesIO()
    wb.save(buf)
    return buf.getvalue()


def _d(v) -> str:
    return v.strftime("%Y-%m-%d") if v else ""


async def export_invoices_xlsx(
    db: AsyncSession, actor: User, *, status: str | None = None, kind: str | None = None,
    franchise_id: uuid.UUID | None = None,
) -> bytes:
    stmt = scope_query(select(Invoice), Invoice, actor, franchise_filter=franchise_id)
    if status:
        stmt = stmt.where(Invoice.status == status)
    if kind:
        stmt = stmt.where(Invoice.kind == kind)
    stmt = stmt.order_by(Invoice.created_at.desc())
    rows = []
    for inv in await db.scalars(stmt):
        rows.append([
            inv.invoice_number, _d(inv.issued_at), inv.customer_name, inv.kind, inv.status,
            float(inv.subtotal), float(inv.discount_total), float(inv.gst_total),
            float(inv.cgst), float(inv.sgst), float(inv.igst), float(inv.total),
        ])
    headers = ["Invoice #", "Issued", "Customer", "Kind", "Status", "Subtotal",
               "Discount", "GST", "CGST", "SGST", "IGST", "Total"]
    return build_workbook([("Invoices", headers, rows)])


async def export_orders_xlsx(
    db: AsyncSession, actor: User, *, franchise_id: uuid.UUID | None = None,
) -> bytes:
    stmt = scope_query(select(Order), Order, actor, franchise_filter=franchise_id).order_by(Order.created_at.desc())
    rows = []
    for o in await db.scalars(stmt):
        outstanding = float(o.total_amount) - float(o.amount_paid)
        rows.append([
            o.order_number, _d(o.created_at), o.customer_name, o.order_type,
            float(o.total_amount), float(o.amount_paid), outstanding,
            o.payment_status, o.dispatch_status, o.installation_status,
        ])
    headers = ["Order #", "Created", "Customer", "Type", "Total", "Paid", "Outstanding",
               "Payment", "Dispatch", "Install"]
    return build_workbook([("Orders", headers, rows)])


async def export_customers_xlsx(
    db: AsyncSession, actor: User, *, franchise_id: uuid.UUID | None = None,
) -> bytes:
    # Per-customer lifetime net revenue + outstanding, merged onto the customer list.
    net_col = Invoice.subtotal - Invoice.discount_total
    rev = {cid: float(v) for cid, v in (await db.execute(
        scope_query(select(Invoice.customer_id, func.coalesce(func.sum(net_col), 0)), Invoice, actor, franchise_filter=franchise_id)
        .where(Invoice.status != "cancelled").group_by(Invoice.customer_id)
    )).all()}
    out_expr = Order.total_amount - Order.amount_paid
    out = {cid: float(v) for cid, v in (await db.execute(
        scope_query(select(Order.customer_id, func.coalesce(func.sum(out_expr), 0)), Order, actor, franchise_filter=franchise_id)
        .group_by(Order.customer_id)
    )).all()}
    stmt = scope_query(select(Customer), Customer, actor, franchise_filter=franchise_id).order_by(Customer.created_at.desc())
    rows = []
    for c in await db.scalars(stmt):
        rows.append([
            c.code or "", c.name, c.phone or "", c.email or "", c.gstin or "", c.state or "",
            _d(c.created_at), rev.get(c.id, 0.0), max(0.0, out.get(c.id, 0.0)),
        ])
    headers = ["Code", "Name", "Phone", "Email", "GSTIN", "State", "Since",
               "Lifetime revenue", "Outstanding"]
    return build_workbook([("Customers", headers, rows)])


def finance_analytics_xlsx(a: FinanceAnalyticsOut) -> bytes:
    """Multi-sheet workbook from a computed finance analytics payload."""
    k = a.kpis
    sheets: list[tuple[str, list[str], list[list]]] = [
        ("Summary", ["Metric", "Value"], [
            ["Net revenue", k.net_revenue], ["Gross billed (incl GST)", k.gross_billed],
            ["GST billed", k.gst_billed], ["Collected", k.collected],
            ["Outstanding", k.outstanding], ["Discount given", k.discount_given],
            ["Invoices", k.invoices], ["Orders", k.orders],
            ["Avg invoice value", k.avg_invoice_value],
        ]),
        ("Revenue by month", ["Month", "Net revenue"], [[p.label, p.value] for p in a.revenue_by_month]),
        ("GST by month", ["Month", "GST"], [[p.label, p.value] for p in a.gst_by_month]),
        ("Revenue by kind", ["Kind", "Net revenue"], [[p.label, p.value] for p in a.revenue_by_kind]),
        ("Receivables aging", ["Bucket", "Amount"], [[p.label, p.value] for p in a.receivables_aging]),
        ("Payment mode", ["Mode", "Value"], [[p.label, p.value] for p in a.payment_amount_mix]),
        ("Top customers", ["Customer", "Revenue", "Outstanding"], [[r.name, r.revenue, r.outstanding] for r in a.top_customers]),
        ("Top products", ["Product", "Units", "Revenue"], [[r.name, r.units, r.revenue] for r in a.top_products]),
        ("Top sales execs", ["Executive", "Orders", "Revenue"], [[r.name, r.orders, r.revenue] for r in a.top_sales_execs]),
    ]
    if a.by_franchise:
        sheets.append(("By franchise", ["Franchise", "Revenue", "Outstanding"], [[r.name, r.revenue, r.outstanding] for r in a.by_franchise]))
    return build_workbook(sheets)
