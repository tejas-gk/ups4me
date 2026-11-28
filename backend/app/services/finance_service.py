"""Comprehensive finance analytics (spec 8.1).

Everything a finance role needs: net vs gross vs GST, collections vs receivables
(with aging), and top customers / products / sales execs — all franchise-scoped
(a franchise-bound finance user sees only their franchise) with an optional HO
drill-down and an optional invoice-kind (``source``) filter.
"""

from __future__ import annotations

import uuid
from datetime import date

from sqlalchemy import case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.deps.scoping import _sees_all_franchises, scope_query
from app.models.customer import Customer
from app.models.franchise import Franchise
from app.models.invoice import Invoice, InvoiceLine
from app.models.lead import Lead
from app.models.order import Order
from app.models.product import Product
from app.models.quotation import Quotation
from app.models.user import User
from app.schemas.finance import FinanceAnalyticsOut, FinanceKpis, NamedMoneyRow
from app.schemas.reports import SeriesPoint
from app.services.report_service import _group_sum, _scoped, _sum


async def analytics(
    db: AsyncSession,
    actor: User,
    *,
    franchise_id: uuid.UUID | None = None,
    start: date | None = None,
    end: date | None = None,
    source: str | None = None,  # invoice kind filter: sale|warranty|amc|service
) -> FinanceAnalyticsOut:
    fid = franchise_id
    inv_date = Invoice.issued_at
    net_col = Invoice.subtotal - Invoice.discount_total
    not_cancelled = Invoice.status != "cancelled"
    kind_conds = [Invoice.kind == source] if source else []

    # --- KPIs ---
    net_revenue = await _sum(db, Invoice, net_col, actor, fid, start, end, not_cancelled, *kind_conds, date_col=inv_date)
    gross_billed = await _sum(db, Invoice, Invoice.total, actor, fid, start, end, not_cancelled, *kind_conds, date_col=inv_date)
    gst_billed = await _sum(db, Invoice, Invoice.gst_total, actor, fid, start, end, not_cancelled, *kind_conds, date_col=inv_date)
    discount_given = await _sum(db, Invoice, Invoice.discount_total, actor, fid, start, end, not_cancelled, *kind_conds, date_col=inv_date)
    collected = await _sum(db, Order, Order.amount_paid, actor, fid, start, end)
    order_billed = await _sum(db, Order, Order.total_amount, actor, fid, start, end)
    outstanding = max(0.0, order_billed - collected)

    inv_count_stmt = _scoped(
        select(func.count()).select_from(Invoice), Invoice, actor, fid, start, end, inv_date
    ).where(not_cancelled)
    for c in kind_conds:
        inv_count_stmt = inv_count_stmt.where(c)
    invoices = int(await db.scalar(inv_count_stmt) or 0)
    orders = int(await db.scalar(
        _scoped(select(func.count()).select_from(Order), Order, actor, fid, start, end)
    ) or 0)

    kpis = FinanceKpis(
        net_revenue=net_revenue, gross_billed=gross_billed, gst_billed=gst_billed,
        collected=collected, outstanding=outstanding, discount_given=discount_given,
        invoices=invoices, orders=orders,
        avg_invoice_value=(net_revenue / invoices) if invoices else 0.0,
    )

    # --- Time series (issued_at) ---
    month = func.to_char(func.date_trunc("month", inv_date), "YYYY-MM")
    rev_stmt = _scoped(select(month, func.coalesce(func.sum(net_col), 0)), Invoice, actor, fid, start, end, inv_date).where(not_cancelled)
    gst_stmt = _scoped(select(month, func.coalesce(func.sum(Invoice.gst_total), 0)), Invoice, actor, fid, start, end, inv_date).where(not_cancelled)
    for c in kind_conds:
        rev_stmt = rev_stmt.where(c)
        gst_stmt = gst_stmt.where(c)
    revenue_by_month = [SeriesPoint(label=l, value=float(v)) for l, v in (await db.execute(rev_stmt.group_by(month).order_by(month))).all()]
    gst_by_month = [SeriesPoint(label=l, value=float(v)) for l, v in (await db.execute(gst_stmt.group_by(month).order_by(month))).all()]
    revenue_by_kind = await _group_sum(db, Invoice, Invoice.kind, net_col, actor, fid, start, end, not_cancelled, date_col=inv_date)

    # --- Receivables aging (as-of-now snapshot; not date-windowed) ---
    outstanding_expr = Order.total_amount - Order.amount_paid
    age_days = func.extract("day", func.now() - Order.created_at)
    bucket = case(
        (age_days <= 30, "0-30 days"),
        (age_days <= 60, "31-60 days"),
        (age_days <= 90, "61-90 days"),
        else_="90+ days",
    )
    aging_stmt = scope_query(
        select(bucket, func.coalesce(func.sum(outstanding_expr), 0)), Order, actor, franchise_filter=fid
    ).where(outstanding_expr > 0).group_by(bucket)
    aging_raw = {b: float(v) for b, v in (await db.execute(aging_stmt)).all()}
    receivables_aging = [
        SeriesPoint(label=b, value=aging_raw.get(b, 0.0))
        for b in ("0-30 days", "31-60 days", "61-90 days", "90+ days")
    ]

    # --- Payment mode (order_type) by value ---
    payment_amount_mix = await _group_sum(db, Order, Order.order_type, Order.total_amount, actor, fid, start, end)

    # --- Top customers (net revenue + outstanding) ---
    cust_rev_stmt = _scoped(
        select(Invoice.customer_id, func.coalesce(func.sum(net_col), 0)), Invoice, actor, fid, start, end, inv_date
    ).where(not_cancelled)
    for c in kind_conds:
        cust_rev_stmt = cust_rev_stmt.where(c)
    cust_rev = {cid: float(v) for cid, v in (await db.execute(cust_rev_stmt.group_by(Invoice.customer_id))).all()}
    cust_out_stmt = scope_query(
        select(Order.customer_id, func.coalesce(func.sum(outstanding_expr), 0)), Order, actor, franchise_filter=fid
    ).where(outstanding_expr > 0).group_by(Order.customer_id)
    cust_out = {cid: float(v) for cid, v in (await db.execute(cust_out_stmt)).all()}
    cust_ids = [cid for cid in set(cust_rev) | set(cust_out) if cid is not None]
    names = {}
    if cust_ids:
        names = {c.id: (c.name, c.code) for c in await db.scalars(select(Customer).where(Customer.id.in_(cust_ids)))}
    top_customers = sorted(
        (
            NamedMoneyRow(
                name=names.get(cid, ("Unknown", None))[0] or "Unknown",
                revenue=cust_rev.get(cid, 0.0), outstanding=cust_out.get(cid, 0.0),
            )
            for cid in cust_ids
        ),
        key=lambda r: r.revenue, reverse=True,
    )[:10]

    # --- Top products (units sold + net revenue), sale invoices only ---
    line_net = InvoiceLine.unit_price * InvoiceLine.quantity * (1 - InvoiceLine.discount_percent / 100)
    prod_stmt = (
        scope_query(
            select(Product.name, func.coalesce(func.sum(InvoiceLine.quantity), 0), func.coalesce(func.sum(line_net), 0)),
            Invoice, actor, franchise_filter=fid,
        )
        .select_from(InvoiceLine)
        .join(Invoice, Invoice.id == InvoiceLine.invoice_id)
        .join(Product, Product.id == InvoiceLine.product_id)
        .where(not_cancelled, Invoice.kind == "sale")
    )
    if start is not None:
        prod_stmt = prod_stmt.where(inv_date >= start)
    if end is not None:
        prod_stmt = prod_stmt.where(inv_date < end)
    prod_stmt = prod_stmt.group_by(Product.name).order_by(func.coalesce(func.sum(line_net), 0).desc()).limit(10)
    top_products = [
        NamedMoneyRow(name=n, units=int(u), revenue=float(r))
        for n, u, r in (await db.execute(prod_stmt)).all()
    ]

    # --- Top sales execs (net revenue attributed via invoice→order→quote→lead) ---
    exec_stmt = (
        scope_query(
            select(User.full_name, func.coalesce(func.sum(net_col), 0), func.count(func.distinct(Order.id))),
            Invoice, actor, franchise_filter=fid,
        )
        .select_from(Invoice)
        .join(Order, Order.id == Invoice.order_id)
        .join(Quotation, Quotation.id == Order.quotation_id)
        .join(Lead, Lead.id == Quotation.lead_id)
        .join(User, User.id == Lead.assigned_to_id)
        .where(not_cancelled)
    )
    if start is not None:
        exec_stmt = exec_stmt.where(inv_date >= start)
    if end is not None:
        exec_stmt = exec_stmt.where(inv_date < end)
    exec_stmt = exec_stmt.group_by(User.full_name).order_by(func.coalesce(func.sum(net_col), 0).desc()).limit(10)
    top_sales_execs = [
        NamedMoneyRow(name=n or "Unassigned", revenue=float(r), orders=int(o))
        for n, r, o in (await db.execute(exec_stmt)).all()
    ]

    # --- By franchise (HO only) ---
    by_franchise: list[NamedMoneyRow] = []
    if _sees_all_franchises(actor):
        rev_by_fr = {fr: float(v) for fr, v in (await db.execute(
            _scoped(select(Invoice.franchise_id, func.coalesce(func.sum(net_col), 0)), Invoice, actor, fid, start, end, inv_date)
            .where(not_cancelled).group_by(Invoice.franchise_id)
        )).all()}
        out_by_fr = {fr: float(v) for fr, v in (await db.execute(
            scope_query(select(Order.franchise_id, func.coalesce(func.sum(outstanding_expr), 0)), Order, actor, franchise_filter=fid)
            .where(outstanding_expr > 0).group_by(Order.franchise_id)
        )).all()}
        fr_ids = [f for f in set(rev_by_fr) | set(out_by_fr) if f is not None]
        fr_names = {}
        if fr_ids:
            fr_names = {f.id: f.name for f in await db.scalars(select(Franchise).where(Franchise.id.in_(fr_ids)))}
        by_franchise = sorted(
            (
                NamedMoneyRow(name=fr_names.get(f, "Unknown"), revenue=rev_by_fr.get(f, 0.0), outstanding=out_by_fr.get(f, 0.0))
                for f in fr_ids
            ),
            key=lambda r: r.revenue, reverse=True,
        )

    return FinanceAnalyticsOut(
        kpis=kpis,
        revenue_by_month=revenue_by_month,
        gst_by_month=gst_by_month,
        revenue_by_kind=revenue_by_kind,
        receivables_aging=receivables_aging,
        payment_amount_mix=payment_amount_mix,
        top_customers=top_customers,
        top_products=top_products,
        top_sales_execs=top_sales_execs,
        by_franchise=by_franchise,
    )
