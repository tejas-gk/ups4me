from __future__ import annotations

import uuid
from datetime import date

from fastapi import APIRouter, Depends
from fastapi.responses import Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.finance import FinanceAnalyticsOut
from app.services import export_service, finance_service

router = APIRouter(prefix="/finance", tags=["finance"])

_XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def _xlsx(data: bytes, filename: str) -> Response:
    return Response(
        content=data,
        media_type=_XLSX,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@router.get("/analytics", response_model=FinanceAnalyticsOut)
async def finance_analytics(
    franchise_id: uuid.UUID | None = None,
    start: date | None = None,
    end: date | None = None,
    source: str | None = None,  # invoice kind filter
    actor: User = Depends(require_perm(Perm.REPORT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await finance_service.analytics(
        db, actor, franchise_id=franchise_id, start=start, end=end, source=source
    )


@router.get("/analytics/export.xlsx")
async def export_analytics(
    franchise_id: uuid.UUID | None = None,
    start: date | None = None,
    end: date | None = None,
    source: str | None = None,
    actor: User = Depends(require_perm(Perm.REPORT_READ)),
    db: AsyncSession = Depends(get_db),
):
    data = await finance_service.analytics(
        db, actor, franchise_id=franchise_id, start=start, end=end, source=source
    )
    return _xlsx(export_service.finance_analytics_xlsx(data), "finance-analytics.xlsx")


@router.get("/invoices/export.xlsx")
async def export_invoices(
    status: str | None = None,
    kind: str | None = None,
    franchise_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.INVOICE_READ)),
    db: AsyncSession = Depends(get_db),
):
    data = await export_service.export_invoices_xlsx(
        db, actor, status=status, kind=kind, franchise_id=franchise_id
    )
    return _xlsx(data, "invoices.xlsx")


@router.get("/orders/export.xlsx")
async def export_orders(
    franchise_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.ORDER_READ)),
    db: AsyncSession = Depends(get_db),
):
    data = await export_service.export_orders_xlsx(db, actor, franchise_id=franchise_id)
    return _xlsx(data, "orders.xlsx")


@router.get("/customers/export.xlsx")
async def export_customers(
    franchise_id: uuid.UUID | None = None,
    actor: User = Depends(require_perm(Perm.CUSTOMER_READ)),
    db: AsyncSession = Depends(get_db),
):
    data = await export_service.export_customers_xlsx(db, actor, franchise_id=franchise_id)
    return _xlsx(data, "customers.xlsx")
