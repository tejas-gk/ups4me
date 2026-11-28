"""AMC logic (SOW §9): paid contract registration, 3-year plans, renewals, and
per-contract preventive-maintenance service history."""

from __future__ import annotations

import calendar
import uuid
from datetime import date, datetime, timezone
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.permissions import Perm, Role, has_permission
from app.deps.scoping import assert_can_access, resolve_franchise_for_create, scope_query
from app.models.amc import (
    DEFAULT_MONTHS,
    DEFAULT_VISITS,
    AMCContract,
    AMCPlanType,
    AMCStatus,
    AMCVisit,
)
from app.models.customer import Customer
from app.models.user import User
from app.schemas.amc import AMCCancelIn, AMCContractCreate, AMCRenew, AMCVisitCreate
from app.services import code_service
from app.services.notification.events import Audience, Event, emit_safe

# A contract counts as "expiring soon" (and triggers a renewal reminder) once its
# end date is within this many days.
RENEWAL_WINDOW_DAYS = 30


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _add_months(start: date, months: int) -> date:
    """Return ``start`` shifted by ``months`` calendar months (clamped day-of-month)."""
    month_index = start.month - 1 + months
    year = start.year + month_index // 12
    month = month_index % 12 + 1
    day = min(start.day, calendar.monthrange(year, month)[1])
    return date(year, month, day)


async def _next_contract_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "amc", franchise_id=franchise_id)


# --- Technician sale: purchase from an admin-configured plan (no approval) ------
async def purchase(db: AsyncSession, actor: User, data) -> AMCContract:
    """Sell an AMC to a customer from a configured plan. Payment is marked complete
    separately; the AMC invoice is generated then."""
    from decimal import Decimal

    from app.models.amc_plan import AMCPlan

    customer = await db.get(Customer, data.customer_id)
    if customer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)
    plan = await db.get(AMCPlan, data.amc_plan_id)
    if plan is None or not plan.is_active:
        raise ValidationError("AMC plan not found or inactive")
    amount = Decimal(str(data.amount)) if data.amount is not None else Decimal(plan.cost)
    start = date.today()
    contract = AMCContract(
        franchise_id=customer.franchise_id,
        contract_number=await _next_contract_number(db, customer.franchise_id),
        customer_id=customer.id,
        amc_plan_id=plan.id,
        plan_type=AMCPlanType.STANDARD.value,
        product_name=plan.name,
        months=plan.months,
        start_date=start,
        end_date=_add_months(start, plan.months),
        amount=amount,
        visits_included=plan.visits_included,
        payment_completed=False,
        status=AMCStatus.ACTIVE.value,
        registered_at=_now(),
        created_by_id=actor.id,
        notes=data.note,
    )
    db.add(contract)
    await db.commit()
    await db.refresh(contract)
    return contract


async def mark_paid(db: AsyncSession, actor: User, contract_id: uuid.UUID) -> AMCContract:
    """Mark the customer's AMC payment complete and generate the AMC invoice."""
    contract = await get_contract(db, actor, contract_id)
    contract.payment_completed = True
    if contract.invoice_id is None:
        from app.models.invoice import InvoiceKind
        from app.services import invoice_service

        invoice = await invoice_service.generate_manual(
            db, actor,
            customer_id=contract.customer_id,
            kind=InvoiceKind.AMC.value,
            description=f"AMC — {contract.product_name or contract.contract_number}",
            amount=contract.amount,
        )
        contract.invoice_id = invoice.id
    await db.commit()
    await db.refresh(contract)
    return contract


async def list_contracts(
    db: AsyncSession,
    actor: User,
    *,
    status: str | None = None,
    customer_id: uuid.UUID | None = None,
    expiring_soon: bool = False,
    page: int = 1,
    page_size: int = 50,
) -> tuple[list[AMCContract], int]:
    stmt = scope_query(select(AMCContract), AMCContract, actor)
    if status:
        stmt = stmt.where(AMCContract.status == status)
    if customer_id:
        stmt = stmt.where(AMCContract.customer_id == customer_id)
    if expiring_soon:
        from datetime import timedelta

        cutoff = date.today() + timedelta(days=RENEWAL_WINDOW_DAYS)
        stmt = stmt.where(
            AMCContract.status == AMCStatus.ACTIVE.value,
            AMCContract.end_date <= cutoff,
        )
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = (
        stmt.order_by(AMCContract.end_date.asc(), AMCContract.created_at.desc())
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    return list(await db.scalars(stmt)), int(total or 0)


async def active_contract(
    db: AsyncSession, customer_id: uuid.UUID, product_id: uuid.UUID
) -> AMCContract | None:
    """The active AMC covering (customer, product) today, if any (SOW §9/§22)."""
    return await db.scalar(
        select(AMCContract)
        .where(
            AMCContract.customer_id == customer_id,
            AMCContract.product_id == product_id,
            AMCContract.status == AMCStatus.ACTIVE.value,
            AMCContract.end_date >= date.today(),
        )
        .order_by(AMCContract.end_date.desc())
        .limit(1)
    )


async def get_contract(db: AsyncSession, actor: User, contract_id: uuid.UUID) -> AMCContract:
    contract = await db.get(AMCContract, contract_id)
    if not contract:
        raise NotFoundError("AMC contract not found")
    assert_can_access(contract.franchise_id, actor)
    return contract


async def create_contract(
    db: AsyncSession, actor: User, data: AMCContractCreate
) -> AMCContract:
    from decimal import Decimal

    from app.models.amc_plan import AMCPlan

    customer = await db.get(Customer, data.customer_id)
    if not customer:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)
    franchise_id = resolve_franchise_for_create(actor.role, customer.franchise_id, actor)

    # Coverage terms come from the admin-configured plan (the authoritative source).
    plan = await db.get(AMCPlan, data.amc_plan_id)
    if plan is None or not plan.is_active:
        raise ValidationError("AMC plan not found or inactive")
    months = plan.months
    visits = plan.visits_included
    amount = Decimal(str(data.amount)) if data.amount is not None else Decimal(plan.cost)
    start = data.start_date or date.today()

    # Contract display name: the covered catalog product if given, else the plan name.
    product_name = data.product_name or plan.name
    if data.product_id is not None:
        from app.models.product import Product

        product = await db.get(Product, data.product_id)
        if product is None:
            raise NotFoundError("Product not found")
        product_name = product.name

    contract = AMCContract(
        franchise_id=franchise_id,
        contract_number=await _next_contract_number(db, franchise_id),
        customer_id=customer.id,
        warranty_id=data.warranty_id,
        product_id=data.product_id,
        product_name=product_name,
        ups4me_serial=data.ups4me_serial,
        amc_plan_id=plan.id,
        plan_type=AMCPlanType.STANDARD.value,  # vestigial legacy column; `plan` is authoritative
        status=AMCStatus.ACTIVE.value,
        months=months,
        start_date=start,
        end_date=_add_months(start, months),
        amount=amount,
        visits_included=visits,
        notes=data.notes,
        registered_at=_now(),
        created_by_id=actor.id,
    )
    db.add(contract)
    await db.commit()
    await db.refresh(contract)
    await _emit_registered(contract)
    return contract


async def renew_contract(
    db: AsyncSession, actor: User, contract_id: uuid.UUID, data: AMCRenew
) -> AMCContract:
    previous = await get_contract(db, actor, contract_id)
    if previous.status == AMCStatus.RENEWED.value:
        raise ConflictError("This contract has already been renewed")
    # A cancelled contract must not be resurrected via renewal.
    if previous.status == AMCStatus.CANCELLED.value:
        raise ConflictError("Cannot renew a cancelled contract")

    from decimal import Decimal

    from app.models.amc_plan import AMCPlan

    # Renew into the chosen plan, or carry the previous contract's plan forward.
    plan_id = data.amc_plan_id or previous.amc_plan_id
    if plan_id is None:
        raise ValidationError("Select an AMC plan to renew into")
    plan = await db.get(AMCPlan, plan_id)
    if plan is None or not plan.is_active:
        raise ValidationError("AMC plan not found or inactive")
    months = plan.months
    amount = Decimal(str(data.amount)) if data.amount is not None else Decimal(plan.cost)
    # A renewal continues from the later of today and the current end date, so
    # renewing early does not waste remaining coverage.
    start = data.start_date or max(date.today(), previous.end_date)

    renewal = AMCContract(
        franchise_id=previous.franchise_id,
        contract_number=await _next_contract_number(db, previous.franchise_id),
        customer_id=previous.customer_id,
        warranty_id=previous.warranty_id,
        product_id=previous.product_id,
        product_name=previous.product_name or plan.name,
        ups4me_serial=previous.ups4me_serial,
        amc_plan_id=plan.id,
        plan_type=AMCPlanType.STANDARD.value,  # vestigial legacy column; `plan` is authoritative
        status=AMCStatus.ACTIVE.value,
        months=months,
        start_date=start,
        end_date=_add_months(start, months),
        amount=amount,
        visits_included=plan.visits_included,
        notes=data.notes,
        previous_contract_id=previous.id,
        registered_at=_now(),
        created_by_id=actor.id,
    )
    previous.status = AMCStatus.RENEWED.value
    db.add(renewal)
    await db.commit()
    await db.refresh(renewal)
    await _emit_registered(renewal, renewed=True)
    return renewal


# Who may cancel a contract the customer has already paid for (owns the refund).
_PAID_CANCEL_ROLES = {Role.ADMIN.value, Role.HO_EXECUTIVE.value, Role.FINANCE.value}


async def cancel_contract(
    db: AsyncSession, actor: User, contract_id: uuid.UUID, data: AMCCancelIn | None = None
) -> AMCContract:
    """Cancel an AMC (UAT E2). Unpaid: any amc:manage holder, reason optional.
    Paid: HO / Finance only, with a reason and a refund decision (full / partial /
    none) recorded on the contract + audit log; a full refund voids its invoice."""
    from app.models.invoice import Invoice, InvoiceStatus
    from app.services import audit_service

    data = data or AMCCancelIn()
    contract = await get_contract(db, actor, contract_id)
    if contract.status in (AMCStatus.CANCELLED.value, AMCStatus.RENEWED.value):
        raise ConflictError(f"Cannot cancel a {contract.status} contract")
    reason = (data.reason or "").strip() or None
    refund, refund_amount = None, None
    if contract.payment_completed:
        if actor.role not in _PAID_CANCEL_ROLES:
            raise ForbiddenError(
                "This AMC is already paid — only HO or Finance can cancel it (with the refund decision)"
            )
        if not reason:
            raise ValidationError("Give a reason for cancelling a paid AMC")
        if data.refund is None:
            raise ValidationError("Choose the refund: full, partial or none")
        refund = data.refund
        total = Decimal(str(contract.amount or 0))
        if refund == "full":
            refund_amount = total
        elif refund == "partial":
            refund_amount = Decimal(str(data.refund_amount))
            if refund_amount <= 0 or refund_amount >= total:
                raise ValidationError("A partial refund must be more than 0 and less than the AMC amount")
        else:
            refund_amount = Decimal("0")
    elif not has_permission(actor.role, Perm.AMC_MANAGE):
        raise ForbiddenError("You do not have permission to cancel this AMC")

    previous = contract.status
    contract.status = AMCStatus.CANCELLED.value
    contract.data = {
        **(contract.data or {}),
        "cancellation": {
            "reason": reason,
            "refund": refund,
            "refund_amount": str(refund_amount) if refund_amount is not None else None,
            "cancelled_by": actor.full_name,
            "cancelled_at": datetime.now(timezone.utc).isoformat(),
        },
    }
    # Full refund = the sale is reversed: void the AMC's invoice too.
    if refund == "full" and contract.invoice_id:
        inv = await db.get(Invoice, contract.invoice_id)
        if inv is not None and inv.status != InvoiceStatus.CANCELLED.value:
            inv.status = InvoiceStatus.CANCELLED.value
    await audit_service.record(
        db, actor, "Cancelled AMC", "amc", contract.id,
        franchise_id=contract.franchise_id, status_from=previous, status_to=contract.status,
        summary=reason,
        meta={"refund": refund, "refund_amount": str(refund_amount) if refund_amount is not None else None},
    )
    await db.commit()
    await db.refresh(contract)
    return contract


async def log_visit(
    db: AsyncSession, actor: User, contract_id: uuid.UUID, data: AMCVisitCreate
) -> AMCContract:
    contract = await get_contract(db, actor, contract_id)
    if contract.status != AMCStatus.ACTIVE.value:
        raise ValidationError("Visits can only be logged against an active contract")
    visit = AMCVisit(
        amc_contract_id=contract.id,
        visited_on=data.visited_on or date.today(),
        summary=data.summary,
        service_request_id=data.service_request_id,
        technician_id=data.technician_id,
        created_by_id=actor.id,
    )
    db.add(visit)
    contract.visits_used += 1
    await db.commit()
    await db.refresh(contract)
    return contract


async def summary(db: AsyncSession, actor: User):
    from datetime import timedelta

    from app.schemas.amc import AMCStatusCount, AMCSummaryOut

    base = scope_query(select(AMCContract), AMCContract, actor).subquery()
    rows = await db.execute(
        select(base.c.status, func.count()).group_by(base.c.status)
    )
    by_status = [AMCStatusCount(status=s, count=int(c)) for s, c in rows.all()]
    counts = {r.status: r.count for r in by_status}
    cutoff = date.today() + timedelta(days=RENEWAL_WINDOW_DAYS)
    expiring = int(
        await db.scalar(
            scope_query(select(func.count()).select_from(AMCContract), AMCContract, actor).where(
                AMCContract.status == AMCStatus.ACTIVE.value,
                AMCContract.end_date <= cutoff,
            )
        )
        or 0
    )
    return AMCSummaryOut(
        by_status=by_status,
        active=counts.get(AMCStatus.ACTIVE.value, 0),
        expiring_soon=expiring,
        expired=counts.get(AMCStatus.EXPIRED.value, 0),
        total=sum(counts.values()),
    )


async def _emit_registered(contract: AMCContract, *, renewed: bool = False) -> None:
    event = Event.AMC_RENEWED if renewed else Event.AMC_REGISTERED
    verb = "renewed" if renewed else "registered"
    await emit_safe(
        event=event,
        context={
            "message": (
                f"AMC {contract.contract_number} {verb} for {contract.customer_name} "
                f"({contract.plan_type}, expires {contract.end_date.isoformat()})."
            ),
            "category": "amc",
            "data": {
                "amc_id": str(contract.id),
                "contract_number": contract.contract_number,
                "end_date": contract.end_date.isoformat(),
            },
        },
        # The franchise's own support/sales staff read it in-app.
        audience=Audience(franchise_id=str(contract.franchise_id)),
    )
