"""Customer CRUD, franchise-scoped (mirrors franchise_service)."""

from __future__ import annotations

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

import uuid

from collections import defaultdict

from app.core.exceptions import NotFoundError, ValidationError
from app.deps.scoping import (
    assert_can_access,
    attach_franchise_names,
    resolve_franchise_for_create,
    scope_query,
)
from app.models.customer import Customer
from app.models.invoice import Invoice
from app.models.order import Order
from app.models.order_product_serial import OrderProductSerial
from app.models.user import User
from app.schemas.customer import CustomerCreate, CustomerProductOut, CustomerUpdate
from app.services import audit_service, code_service


async def get_customer(db: AsyncSession, actor: User, customer_id: uuid.UUID) -> Customer:
    customer = await db.get(Customer, customer_id)
    if customer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)
    return customer


async def update_customer(
    db: AsyncSession, actor: User, customer_id: uuid.UUID, data: CustomerUpdate
) -> Customer:
    customer = await get_customer(db, actor, customer_id)
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(customer, field, value)
    await audit_service.record(
        db,
        actor,
        "Updated customer",
        "customer",
        customer.id,
        franchise_id=customer.franchise_id,
        summary=customer.name,
    )
    await db.commit()
    await db.refresh(customer)
    return customer


async def list_owned_products(
    db: AsyncSession, actor: User, customer_id: uuid.UUID
) -> list[CustomerProductOut]:
    """Products the customer owns — derived from their SALE invoices so it shows
    even when no per-unit serials were captured. Serials are attached when present."""
    customer = await db.get(Customer, customer_id)
    if customer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)

    invs = list(await db.scalars(
        select(Invoice)
        .where(
            Invoice.customer_id == customer_id,
            Invoice.kind == "sale",
            Invoice.status != "cancelled",
        )
        .order_by(Invoice.issued_at.desc().nulls_last(), Invoice.created_at.desc())
    ))
    order_ids = [i.order_id for i in invs if i.order_id]
    onums: dict = {}
    if order_ids:
        rows = await db.execute(select(Order.id, Order.order_number).where(Order.id.in_(order_ids)))
        onums = {oid: onum for oid, onum in rows.all()}

    # Vendor/UPS4ME serials captured per (order, product) — used to enrich lines.
    umap: dict = defaultdict(list)
    vmap: dict = defaultdict(list)
    for s in await db.scalars(
        select(OrderProductSerial).where(OrderProductSerial.customer_id == customer_id)
    ):
        key = (s.order_id, s.product_id)
        if s.ups4me_serial:
            umap[key].append(s.ups4me_serial)
        if s.vendor_serial:
            vmap[key].append(s.vendor_serial)

    out: list[CustomerProductOut] = []
    for inv in invs:
        for ln in inv.lines:
            key = (inv.order_id, ln.product_id)
            ups = [u for u in (ln.ups4me_serials or []) if u] or umap.get(key, [])
            out.append(CustomerProductOut(
                product_id=ln.product_id,
                product_name=ln.description,
                quantity=ln.quantity,
                ups4me_serials=ups,
                vendor_serials=vmap.get(key, []),
                invoice_number=inv.invoice_number,
                order_number=onums.get(inv.order_id),
                issued_at=inv.issued_at,
            ))
    return out


async def list_serials(
    db: AsyncSession, actor: User, customer_id: uuid.UUID
) -> list[OrderProductSerial]:
    """The customer's product serials (UPS4ME + vendor) — kept for our records."""
    customer = await db.get(Customer, customer_id)
    if customer is None:
        raise NotFoundError("Customer not found")
    assert_can_access(customer.franchise_id, actor)
    return list(
        await db.scalars(
            select(OrderProductSerial)
            .where(OrderProductSerial.customer_id == customer_id)
            .order_by(OrderProductSerial.product_name, OrderProductSerial.unit_index)
        )
    )


async def create_customer(db: AsyncSession, actor: User, data: CustomerCreate) -> Customer:
    franchise_id = resolve_franchise_for_create(actor.role, data.franchise_id, actor)
    if franchise_id is None:
        raise ValidationError("franchise_id is required for a customer")
    customer = Customer(
        franchise_id=franchise_id,
        code=await code_service.next_for(db, "customer", franchise_id=franchise_id),
        name=data.name,
        phone=data.phone,
        email=data.email,
        site_address=data.site_address,
        billing_address=data.billing_address,
        notes=data.notes,
        gstin=data.gstin,
        state=data.state,
        state_code=data.state_code,
    )
    db.add(customer)
    await db.flush()
    await audit_service.record(
        db,
        actor,
        "Created customer",
        "customer",
        customer.id,
        franchise_id=customer.franchise_id,
        summary=customer.name,
    )
    await db.commit()
    await db.refresh(customer)
    return customer


async def list_customers(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    search: str | None = None,
) -> tuple[list[Customer], int]:
    stmt = scope_query(select(Customer), Customer, actor)
    if search:
        like = f"%{search}%"
        stmt = stmt.where(
            Customer.name.ilike(like)
            | Customer.phone.ilike(like)
            | Customer.email.ilike(like)
        )
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Customer.name).limit(page_size).offset((page - 1) * page_size)
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    return items, int(total or 0)
