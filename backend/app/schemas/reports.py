from __future__ import annotations

from pydantic import BaseModel


class SeriesPoint(BaseModel):
    label: str
    value: float


class ExecPerfRow(BaseModel):
    """Executive-wise inquiry monitoring (#7/#86)."""
    name: str
    leads: int
    won: int
    conversion: float  # won / leads, 0..1


class FranchisePerfRow(BaseModel):
    """Franchise performance tracking (#74) — HO only."""
    name: str
    leads: int
    orders: int
    revenue: float


class ReportKpis(BaseModel):
    # Money — all invoice-based figures window on issued_at and exclude cancelled.
    total_revenue: float       # = net_revenue; kept for web continuity (now correct)
    net_revenue: float         # Σ (subtotal − discount), taxable — the real revenue
    gross_billed: float        # Σ invoice.total (GST-inclusive) — total billed
    gst_billed: float          # Σ gst_total (GST charged on invoices)
    gst_collected: float       # alias of gst_billed (legacy field name)
    sales_net_revenue: float   # net_revenue restricted to kind == 'sale'
    collected: float           # Σ order.amount_paid (money actually received)
    outstanding: float         # Σ (order.total_amount − amount_paid) — receivables
    orders: int
    invoices: int
    leads: int
    conversion_rate: float  # won / total leads, 0..1
    open_service: int
    pending_installs: int
    active_warranties: int
    pending_quotations: int
    avg_service_rating: float


class ReportOverviewOut(BaseModel):
    kpis: ReportKpis
    revenue_by_month: list[SeriesPoint]      # net revenue per month (issued_at)
    revenue_by_kind: list[SeriesPoint]       # net revenue split by invoice kind
    lead_funnel: list[SeriesPoint]
    lead_sources: list[SeriesPoint]
    payment_mix: list[SeriesPoint]           # order COUNTS by payment status
    payment_amount_mix: list[SeriesPoint]    # order VALUE (₹) by payment status
    service_by_status: list[SeriesPoint]
    installs_by_status: list[SeriesPoint]
    quotations_by_status: list[SeriesPoint]
    warranty_registrations: list[SeriesPoint]
    invoice_status_mix: list[SeriesPoint]
    revenue_by_franchise: list[SeriesPoint]  # empty for franchise-scoped roles
    executive_performance: list[ExecPerfRow]
    franchise_performance: list[FranchisePerfRow]  # empty for franchise-scoped roles
