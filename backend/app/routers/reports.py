from __future__ import annotations

import uuid
from datetime import date

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.reports import ReportOverviewOut
from app.services import report_service

router = APIRouter(prefix="/reports", tags=["reports"])


@router.get("/overview", response_model=ReportOverviewOut)
async def report_overview(
    franchise_id: uuid.UUID | None = None,
    start: date | None = None,
    end: date | None = None,
    actor: User = Depends(require_perm(Perm.REPORT_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await report_service.overview(db, actor, franchise_id=franchise_id, start=start, end=end)
