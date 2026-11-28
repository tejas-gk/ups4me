from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.amc import (
    AMCCancelIn,
    AMCContractCreate,
    AMCContractOut,
    AMCRenew,
    AMCSummaryOut,
    AMCVisitCreate,
)
from app.schemas.amc_plan import AMCPurchaseIn
from app.schemas.common import Page
from app.services import amc_service

router = APIRouter(prefix="/amc", tags=["amc"])


# --- Technician sale from a configured plan (no approval) ---
# Declared before /{contract_id} so "purchase" isn't parsed as a contract id.
@router.post("/purchase", response_model=AMCContractOut, status_code=201)
async def purchase_amc(
    body: AMCPurchaseIn,
    actor: User = Depends(require_perm(Perm.AMC_SELL)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.purchase(db, actor, body)


@router.get("", response_model=Page[AMCContractOut])
async def list_contracts(
    page: int = Query(1, ge=1),
    page_size: int = Query(50, ge=1, le=100),
    status: str | None = None,
    customer_id: uuid.UUID | None = None,
    expiring_soon: bool = False,
    actor: User = Depends(require_perm(Perm.AMC_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await amc_service.list_contracts(
        db, actor, status=status, customer_id=customer_id,
        expiring_soon=expiring_soon, page=page, page_size=page_size,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


# Declared before /{contract_id} so "summary" is not parsed as a contract id.
@router.get("/summary", response_model=AMCSummaryOut)
async def amc_summary(
    actor: User = Depends(require_perm(Perm.AMC_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.summary(db, actor)


@router.post("", response_model=AMCContractOut, status_code=201)
async def create_contract(
    body: AMCContractCreate,
    actor: User = Depends(require_perm(Perm.AMC_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.create_contract(db, actor, body)


@router.get("/{contract_id}", response_model=AMCContractOut)
async def get_contract(
    contract_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.AMC_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.get_contract(db, actor, contract_id)


@router.post("/{contract_id}/renew", response_model=AMCContractOut, status_code=201)
async def renew_contract(
    contract_id: uuid.UUID,
    body: AMCRenew,
    actor: User = Depends(require_perm(Perm.AMC_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.renew_contract(db, actor, contract_id, body)


@router.post("/{contract_id}/cancel", response_model=AMCContractOut)
async def cancel_contract(
    contract_id: uuid.UUID,
    body: AMCCancelIn | None = None,
    # AMC_READ here; the service decides: unpaid -> amc:manage holders, paid ->
    # HO / Finance only (Finance has no amc:manage but owns refunds).
    actor: User = Depends(require_perm(Perm.AMC_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.cancel_contract(db, actor, contract_id, body or AMCCancelIn())


@router.post("/{contract_id}/mark-paid", response_model=AMCContractOut)
async def mark_amc_paid(
    contract_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.AMC_SELL)),
    db: AsyncSession = Depends(get_db),
):
    """Mark the customer's AMC payment complete → generates the AMC invoice."""
    return await amc_service.mark_paid(db, actor, contract_id)


@router.post("/{contract_id}/visits", response_model=AMCContractOut, status_code=201)
async def log_visit(
    contract_id: uuid.UUID,
    body: AMCVisitCreate,
    actor: User = Depends(require_perm(Perm.AMC_MANAGE)),
    db: AsyncSession = Depends(get_db),
):
    return await amc_service.log_visit(db, actor, contract_id, body)
