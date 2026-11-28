from __future__ import annotations

from pydantic import BaseModel

from app.schemas.reports import SeriesPoint


class FinanceKpis(BaseModel):
    net_revenue: float        # Σ (subtotal − discount), taxable
    gross_billed: float       # Σ invoice.total (GST-inclusive)
    gst_billed: float         # Σ gst_total
    collected: float          # Σ order.amount_paid
    outstanding: float        # Σ (order.total_amount − amount_paid)
    discount_given: float     # Σ invoice.discount_total
    invoices: int
    orders: int
    avg_invoice_value: float  # net_revenue / invoices


class NamedMoneyRow(BaseModel):
    name: str
    revenue: float = 0.0
    outstanding: float = 0.0
    units: int = 0
    orders: int = 0


class FinanceAnalyticsOut(BaseModel):
    kpis: FinanceKpis
    revenue_by_month: list[SeriesPoint]      # net
    gst_by_month: list[SeriesPoint]
    revenue_by_kind: list[SeriesPoint]       # net, by invoice kind
    receivables_aging: list[SeriesPoint]     # 0-30 / 31-60 / 61-90 / 90+ (₹)
    payment_amount_mix: list[SeriesPoint]    # order value by payment mode (order_type)
    top_customers: list[NamedMoneyRow]
    top_products: list[NamedMoneyRow]
    top_sales_execs: list[NamedMoneyRow]
    by_franchise: list[NamedMoneyRow]        # HO only (net revenue + outstanding)
