"""Franchise CRUD (HO roles manage; franchise roles read their own)."""

from __future__ import annotations

import uuid

from sqlalchemy import delete, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError
from app.core.permissions import is_ho_role
from app.deps.scoping import assert_can_access
from app.models.franchise import Franchise
from app.models.user import User
from app.schemas.franchise import FranchiseCreate, FranchiseUpdate


async def create_franchise(db: AsyncSession, data: FranchiseCreate) -> Franchise:
    payload = data.model_dump()
    payload["type"] = payload["type"].value
    payload["code"] = payload["code"].strip().upper()  # normalise: codes are case-insensitive
    exists = await db.scalar(select(Franchise).where(Franchise.code == payload["code"]))
    if exists:
        raise ConflictError("A franchise with this code already exists")
    franchise = Franchise(**payload)
    db.add(franchise)
    await db.commit()
    await db.refresh(franchise)
    return franchise


async def list_franchises(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    search: str | None = None,
    is_active: bool | None = None,
) -> tuple[list[Franchise], int]:
    stmt = select(Franchise)
    if not is_ho_role(actor.role):
        stmt = stmt.where(Franchise.id == actor.franchise_id)
    if search:
        like = f"%{search}%"
        stmt = stmt.where(
            or_(
                Franchise.name.ilike(like),
                Franchise.code.ilike(like),
                Franchise.contact_person.ilike(like),
            )
        )
    if is_active is not None:
        stmt = stmt.where(Franchise.is_active == is_active)
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Franchise.name).limit(page_size).offset((page - 1) * page_size)
    return list(await db.scalars(stmt)), int(total or 0)


async def get_franchise(db: AsyncSession, actor: User, franchise_id: uuid.UUID) -> Franchise:
    franchise = await db.get(Franchise, franchise_id)
    if not franchise:
        raise NotFoundError("Franchise not found")
    assert_can_access(franchise.id, actor)
    return franchise


async def update_franchise(
    db: AsyncSession, franchise_id: uuid.UUID, data: FranchiseUpdate
) -> Franchise:
    franchise = await db.get(Franchise, franchise_id)
    if not franchise:
        raise NotFoundError("Franchise not found")
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(franchise, field, value.value if hasattr(value, "value") else value)
    await db.commit()
    await db.refresh(franchise)
    return franchise


async def delete_franchise(
    db: AsyncSession, franchise_id: uuid.UUID
) -> tuple[Franchise, dict[str, int]]:
    """HARD, IRREVERSIBLE purge: delete the franchise and every row it owns.

    Franchise-scoped FKs are `RESTRICT` by design, so we delete the owning rows
    ourselves in FK-dependency order (children first; each parent delete cascades
    its own non-scoped children — e.g. order_media/invoice_lines). Ordering rules:
    invoice → order (invoice.order_id RESTRICT); everything referencing customers
    (RESTRICT) is deleted before customers; tasks limited to franchise-owned rows.
    All in one transaction — a stray RESTRICT rolls the whole purge back safely.
    """
    from app.models.amc import AMCContract
    from app.models.customer import Customer
    from app.models.dispatch_order import DispatchOrder
    from app.models.installation import InstallationJob
    from app.models.inventory_item import InventoryItem
    from app.models.invoice import Invoice
    from app.models.lead import Lead
    from app.models.order import Order
    from app.models.purchase_order import PurchaseOrder
    from app.models.quotation import Quotation
    from app.models.service_request import ServiceRequest
    from app.models.spare_part import SparePartRequest, SparePartReturn
    from app.models.stock_level import StockLevel
    from app.models.warranty import Warranty
    from app.models.warranty_extension import WarrantyExtensionRequest

    franchise = await db.get(Franchise, franchise_id)
    if not franchise:
        raise NotFoundError("Franchise not found")

    # (label, model, franchise-column) in safe delete order. Each parent delete
    # cascades its own non-scoped children (order_media, invoice_lines, …).
    # NOTE: dispatch_orders land in a later phase — add them here (before
    # inventory_items) so the purge stays whole.
    steps: list[tuple[str, type, str]] = [
        ("warranty_extensions", WarrantyExtensionRequest, "franchise_id"),
        ("warranties", Warranty, "franchise_id"),
        ("amc_contracts", AMCContract, "franchise_id"),
        ("invoices", Invoice, "franchise_id"),
        ("installations", InstallationJob, "franchise_id"),
        ("spare_part_requests", SparePartRequest, "franchise_id"),
        ("spare_part_returns", SparePartReturn, "franchise_id"),
        ("service_requests", ServiceRequest, "franchise_id"),
        ("orders", Order, "franchise_id"),
        ("quotations", Quotation, "franchise_id"),
        ("leads", Lead, "franchise_id"),
        ("customers", Customer, "franchise_id"),
        ("purchase_orders", PurchaseOrder, "franchise_id"),
        ("dispatch_orders", DispatchOrder, "franchise_id"),
        ("inventory_items", InventoryItem, "owner_franchise_id"),
        ("stock_levels", StockLevel, "franchise_id"),
        ("users", User, "franchise_id"),
    ]
    wiped: dict[str, int] = {}
    for label, model, column in steps:
        result = await db.execute(
            delete(model).where(getattr(model, column) == franchise_id)
        )
        wiped[label] = int(result.rowcount or 0)

    await db.execute(delete(Franchise).where(Franchise.id == franchise_id))
    await db.commit()
    return franchise, wiped
