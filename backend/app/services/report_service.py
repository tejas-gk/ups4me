"""Reporting/analytics (SOW §20): franchise-scoped aggregates across the CRM.

HO roles (admin/ho_executive/finance) see across all franchises and may pass a
``franchise_id`` drill-down; franchise roles are auto-scoped by ``scope_query``.
"""

from __future__ import annotations

import uuid
from datetime import date

from sqlalchemy import case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import is_ho_role
from app.deps.scoping import scope_query
from app.models.franchise import Franchise
from app.models.installation import InstallationJob
from app.models.invoice import Invoice
from app.models.lead import Lead
from app.models.order import Order
from app.models.quotation import Quotation
from app.models.service_request import ServiceRequest
from app.models.user import User
from app.models.warranty import Warranty
from app.schemas.reports import (
    ExecPerfRow,
    FranchisePerfRow,
    ReportKpis,
    ReportOverviewOut,
    SeriesPoint,
)


def _labelize(v: str | None) -> str:
    if not v:
        return "Unknown"
    return v.replace("_", " ").capitalize()


def _scoped(stmt, model, actor: User, fid, start: date | None, end: date | None, date_col=None):
    """Scope by franchise + window on a date column. ``date_col`` defaults to the
    row's ``created_at`` but callers pass a business date (e.g. Invoice.issued_at)
    so money windows key on when the invoice was actually issued."""
    stmt = scope_query(stmt, model, actor, franchise_filter=fid)
    col = date_col if date_col is not None else model.created_at
    if start is not None:
        stmt = stmt.where(col >= start)
    if end is not None:
        stmt = stmt.where(col < end)
    return stmt


async def _count(db, model, actor, fid, start, end, *conds, date_col=None) -> int:
    stmt = _scoped(select(func.count()).select_from(model), model, actor, fid, start, end, date_col)
    for c in conds:
        stmt = stmt.where(c)
    return int(await db.scalar(stmt) or 0)


async def _sum(db, model, col, actor, fid, start, end, *conds, date_col=None) -> float:
    stmt = _scoped(
        select(func.coalesce(func.sum(col), 0)).select_from(model),
        model, actor, fid, start, end, date_col,
    )
    for c in conds:
        stmt = stmt.where(c)
    return float(await db.scalar(stmt) or 0)


async def _group(db, model, col, actor, fid, start, end, *conds, date_col=None) -> list[SeriesPoint]:
    stmt = _scoped(select(col, func.count()), model, actor, fid, start, end, date_col)
    for c in conds:
        stmt = stmt.where(c)
    rows = (await db.execute(stmt.group_by(col))).all()
    return [SeriesPoint(label=_labelize(v), value=float(n)) for v, n in rows]


async def _group_sum(db, model, col, value, actor, fid, start, end, *conds, date_col=None) -> list[SeriesPoint]:
    """Group by ``col``, summing ``value`` (money) instead of counting rows."""
    stmt = _scoped(select(col, func.coalesce(func.sum(value), 0)), model, actor, fid, start, end, date_col)
    for c in conds:
        stmt = stmt.where(c)
    rows = (await db.execute(stmt.group_by(col))).all()
    return [SeriesPoint(label=_labelize(v), value=float(n)) for v, n in rows]


async def overview(
    db: AsyncSession,
    actor: User,
    *,
    franchise_id: uuid.UUID | None = None,
    start: date | None = None,
    end: date | None = None,
) -> ReportOverviewOut:
    fid = franchise_id
    not_cancelled = Invoice.status != "cancelled"
    inv_date = Invoice.issued_at  # business date for money windows
    net_col = Invoice.subtotal - Invoice.discount_total  # taxable value

    # Money KPIs (issued_at window, non-cancelled). "Revenue" = net (taxable);
    # GST and the tax-inclusive gross are reported separately so nothing overlaps.
    net_revenue = await _sum(db, Invoice, net_col, actor, fid, start, end, not_cancelled, date_col=inv_date)
    gross_billed = await _sum(db, Invoice, Invoice.total, actor, fid, start, end, not_cancelled, date_col=inv_date)
    gst_billed = await _sum(db, Invoice, Invoice.gst_total, actor, fid, start, end, not_cancelled, date_col=inv_date)
    sales_net_revenue = await _sum(
        db, Invoice, net_col, actor, fid, start, end, not_cancelled, Invoice.kind == "sale", date_col=inv_date
    )
    # Receivables from the order ledger (total billed vs paid).
    collected = await _sum(db, Order, Order.amount_paid, actor, fid, start, end)
    order_billed = await _sum(db, Order, Order.total_amount, actor, fid, start, end)
    outstanding = max(0.0, order_billed - collected)

    total_revenue = net_revenue  # legacy field name, now the correct (net) figure
    gst_collected = gst_billed   # legacy alias
    orders = await _count(db, Order, actor, fid, start, end)
    invoices = await _count(db, Invoice, actor, fid, start, end, not_cancelled)
    leads = await _count(db, Lead, actor, fid, start, end)
    won = await _count(db, Lead, actor, fid, start, end, Lead.status == "won")
    open_service = await _count(
        db, ServiceRequest, actor, fid, start, end,
        ServiceRequest.status.notin_(["closed", "cancelled"]),
    )
    pending_installs = await _count(
        db, InstallationJob, actor, fid, start, end,
        InstallationJob.status.notin_(["completed", "cancelled"]),
    )
    active_warranties = await _count(db, Warranty, actor, fid, start, end, Warranty.status == "active")
    pending_quotations = await _count(
        db, Quotation, actor, fid, start, end,
        Quotation.status.in_(["draft", "submitted"]),
    )
    rating_stmt = _scoped(
        select(func.coalesce(func.avg(ServiceRequest.rating), 0.0)).select_from(ServiceRequest),
        ServiceRequest, actor, fid, start, end,
    ).where(ServiceRequest.rating.is_not(None))
    avg_service_rating = float(await db.scalar(rating_stmt) or 0.0)

    kpis = ReportKpis(
        total_revenue=total_revenue,
        net_revenue=net_revenue,
        gross_billed=gross_billed,
        gst_billed=gst_billed,
        gst_collected=gst_collected,
        sales_net_revenue=sales_net_revenue,
        collected=collected,
        outstanding=outstanding,
        orders=orders,
        invoices=invoices,
        leads=leads,
        conversion_rate=(won / leads) if leads else 0.0,
        open_service=open_service,
        pending_installs=pending_installs,
        active_warranties=active_warranties,
        pending_quotations=pending_quotations,
        avg_service_rating=avg_service_rating,
    )

    # Net revenue by month (windowed on issued_at, the business date).
    month = func.to_char(func.date_trunc("month", inv_date), "YYYY-MM")
    rev_stmt = _scoped(
        select(month, func.coalesce(func.sum(net_col), 0)), Invoice, actor, fid, start, end, inv_date
    ).where(not_cancelled).group_by(month).order_by(month)
    revenue_by_month = [
        SeriesPoint(label=lbl, value=float(v)) for lbl, v in (await db.execute(rev_stmt)).all()
    ]

    # Net revenue split by invoice kind (sale / warranty / amc / service).
    revenue_by_kind = await _group_sum(
        db, Invoice, Invoice.kind, net_col, actor, fid, start, end, not_cancelled, date_col=inv_date
    )

    lead_funnel = await _group(db, Lead, Lead.status, actor, fid, start, end)
    lead_sources = await _group(db, Lead, Lead.source, actor, fid, start, end)
    payment_mix = await _group(db, Order, Order.payment_status, actor, fid, start, end)
    payment_amount_mix = await _group_sum(
        db, Order, Order.payment_status, Order.total_amount, actor, fid, start, end
    )
    service_by_status = await _group(db, ServiceRequest, ServiceRequest.status, actor, fid, start, end)
    installs_by_status = await _group(db, InstallationJob, InstallationJob.status, actor, fid, start, end)
    quotations_by_status = await _group(db, Quotation, Quotation.status, actor, fid, start, end)
    invoice_status_mix = await _group(db, Invoice, Invoice.status, actor, fid, start, end)

    # Warranty registrations by month (SOW §17 warranty registration report, #83).
    w_month = func.to_char(func.date_trunc("month", Warranty.registered_at), "YYYY-MM")
    w_stmt = _scoped(
        select(w_month, func.count()), Warranty, actor, fid, start, end
    ).group_by(w_month).order_by(w_month)
    warranty_registrations = [
        SeriesPoint(label=lbl, value=float(v)) for lbl, v in (await db.execute(w_stmt)).all()
    ]

    # Executive-wise inquiry monitoring (#7/#86): leads + wins per assignee.
    # Group on the bare column (unassigned leads → NULL → one group) and map the
    # NULL label in Python — coalesce() in GROUP BY renders a distinct bind param
    # from the SELECT and Postgres then rejects it as an ungrouped column.
    won_expr = func.sum(case((Lead.status == "won", 1), else_=0))
    exec_stmt = _scoped(
        select(User.full_name, func.count(Lead.id), won_expr),
        Lead, actor, fid, start, end,
    ).outerjoin(User, User.id == Lead.assigned_to_id).group_by(
        User.full_name
    ).order_by(func.count(Lead.id).desc())
    executive_performance = [
        ExecPerfRow(
            name=name or "Unassigned", leads=int(lc), won=int(wc or 0),
            conversion=(float(wc or 0) / int(lc)) if lc else 0.0,
        )
        for name, lc, wc in (await db.execute(exec_stmt)).all()
    ]

    # Revenue by franchise — HO only (cross-franchise comparison).
    revenue_by_franchise: list[SeriesPoint] = []
    if is_ho_role(actor.role):
        fstmt = (
            select(Franchise.name, func.coalesce(func.sum(net_col), 0))
            .join(Franchise, Franchise.id == Invoice.franchise_id)
            .where(not_cancelled)
        )
        if fid is not None:
            fstmt = fstmt.where(Invoice.franchise_id == fid)
        if start is not None:
            fstmt = fstmt.where(inv_date >= start)
        if end is not None:
            fstmt = fstmt.where(inv_date < end)
        fstmt = fstmt.group_by(Franchise.name).order_by(func.coalesce(func.sum(net_col), 0).desc())
        revenue_by_franchise = [
            SeriesPoint(label=name, value=float(v)) for name, v in (await db.execute(fstmt)).all()
        ]

    # Franchise performance (#74) — HO only: leads + orders + revenue per franchise,
    # merged by franchise from three independent scoped aggregates.
    franchise_performance: list[FranchisePerfRow] = []
    if is_ho_role(actor.role):
        perf: dict[uuid.UUID, dict] = {}
        names: dict[uuid.UUID, str] = {}
        for fr_id, name in (await db.execute(select(Franchise.id, Franchise.name))).all():
            names[fr_id] = name
            perf[fr_id] = {"leads": 0, "orders": 0, "revenue": 0.0}

        lead_rows = _scoped(
            select(Lead.franchise_id, func.count(Lead.id)), Lead, actor, fid, start, end
        ).group_by(Lead.franchise_id)
        for fr_id, n in (await db.execute(lead_rows)).all():
            perf.setdefault(fr_id, {"leads": 0, "orders": 0, "revenue": 0.0})["leads"] = int(n)

        order_rows = _scoped(
            select(Order.franchise_id, func.count(Order.id)), Order, actor, fid, start, end
        ).group_by(Order.franchise_id)
        for fr_id, n in (await db.execute(order_rows)).all():
            perf.setdefault(fr_id, {"leads": 0, "orders": 0, "revenue": 0.0})["orders"] = int(n)

        rev_rows = _scoped(
            select(Invoice.franchise_id, func.coalesce(func.sum(net_col), 0)),
            Invoice, actor, fid, start, end, inv_date,
        ).where(not_cancelled).group_by(Invoice.franchise_id)
        for fr_id, v in (await db.execute(rev_rows)).all():
            perf.setdefault(fr_id, {"leads": 0, "orders": 0, "revenue": 0.0})["revenue"] = float(v)

        franchise_performance = sorted(
            (
                FranchisePerfRow(
                    name=names.get(fr_id, "Unknown"),
                    leads=v["leads"], orders=v["orders"], revenue=v["revenue"],
                )
                for fr_id, v in perf.items()
                if v["leads"] or v["orders"] or v["revenue"]
            ),
            key=lambda r: r.revenue, reverse=True,
        )

    return ReportOverviewOut(
        kpis=kpis,
        revenue_by_month=revenue_by_month,
        revenue_by_kind=revenue_by_kind,
        lead_funnel=lead_funnel,
        lead_sources=lead_sources,
        payment_mix=payment_mix,
        payment_amount_mix=payment_amount_mix,
        service_by_status=service_by_status,
        installs_by_status=installs_by_status,
        quotations_by_status=quotations_by_status,
        warranty_registrations=warranty_registrations,
        invoice_status_mix=invoice_status_mix,
        revenue_by_franchise=revenue_by_franchise,
        executive_performance=executive_performance,
        franchise_performance=franchise_performance,
    )
