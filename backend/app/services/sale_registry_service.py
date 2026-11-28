"""Sale Registry (spec 6): a per-franchise register of every product ever sold
+ units sold, drilling down to the customers who own each product (with warranty
/ AMC coverage flags), globally searchable by product/customer/order/invoice.

There is no single "owned unit" table, so figures are derived from the billing
ledger: units-sold = Σ InvoiceLine.quantity over non-cancelled SALE invoices,
scoped by Invoice.franchise_id. Coverage is at the (customer, product) grain via
the Warranty / AMCContract tables (matches the existing service helpers).
"""

from __future__ import annotations

import uuid
from datetime import date

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.deps.scoping import scope_query
from app.models.amc import AMCContract
from app.models.customer import Customer
from app.models.invoice import Invoice, InvoiceLine
from app.models.order import Order
from app.models.product import Product
from app.models.product_type import ProductType
from app.models.user import User
from app.models.warranty import Warranty
from app.schemas.sale_registry import SaleRegistryCustomerRow, SaleRegistryRow

_SALE = Invoice.kind == "sale"
_LIVE = Invoice.status != "cancelled"


async def list_products(
    db: AsyncSession, actor: User, *, franchise_id: uuid.UUID | None = None, search: str | None = None,
) -> list[SaleRegistryRow]:
    stmt = (
        scope_query(
            select(
                Product.id, Product.code, Product.name, ProductType.name,
                func.coalesce(func.sum(InvoiceLine.quantity), 0),
            ),
            Invoice, actor, franchise_filter=franchise_id,
        )
        .select_from(InvoiceLine)
        .join(Invoice, Invoice.id == InvoiceLine.invoice_id)
        .join(Product, Product.id == InvoiceLine.product_id)
        .outerjoin(ProductType, ProductType.id == Product.product_type_id)
        .where(_LIVE, _SALE)
    )
    if search:
        s = f"%{search.strip()}%"
        stmt = stmt.where(or_(Product.code.ilike(s), Product.name.ilike(s)))
    stmt = stmt.group_by(Product.id, Product.code, Product.name, ProductType.name).order_by(
        func.coalesce(func.sum(InvoiceLine.quantity), 0).desc()
    )
    return [
        SaleRegistryRow(product_id=pid, code=code, name=name, type_name=tname, units_sold=int(units))
        for pid, code, name, tname, units in (await db.execute(stmt)).all()
    ]


async def list_product_customers(
    db: AsyncSession, actor: User, product_id: uuid.UUID, *,
    franchise_id: uuid.UUID | None = None,
    warranty: str | None = None,  # "in" | "out"
    amc: str | None = None,       # "active"
    search: str | None = None,
) -> list[SaleRegistryCustomerRow]:
    today = date.today()
    # Coverage sets (customer ids) for this product, franchise-scoped.
    warr_ids = set(await db.scalars(
        scope_query(select(Warranty.customer_id), Warranty, actor, franchise_filter=franchise_id)
        .where(Warranty.product_id == product_id, Warranty.status == "active", Warranty.end_date >= today)
    ))
    amc_ids = set(await db.scalars(
        scope_query(select(AMCContract.customer_id), AMCContract, actor, franchise_filter=franchise_id)
        .where(AMCContract.product_id == product_id, AMCContract.status == "active", AMCContract.end_date >= today)
    ))

    stmt = (
        scope_query(
            select(
                Customer.id, Customer.code, Customer.name, Customer.phone,
                func.coalesce(func.sum(InvoiceLine.quantity), 0),
                func.max(Invoice.invoice_number), func.max(Order.order_number),
            ),
            Invoice, actor, franchise_filter=franchise_id,
        )
        .select_from(InvoiceLine)
        .join(Invoice, Invoice.id == InvoiceLine.invoice_id)
        .join(Customer, Customer.id == Invoice.customer_id)
        .outerjoin(Order, Order.id == Invoice.order_id)
        .where(InvoiceLine.product_id == product_id, _LIVE, _SALE)
    )
    if search:
        s = f"%{search.strip()}%"
        stmt = stmt.where(or_(
            Customer.name.ilike(s), Customer.phone.ilike(s),
            Invoice.invoice_number.ilike(s), Order.order_number.ilike(s),
        ))
    stmt = stmt.group_by(Customer.id, Customer.code, Customer.name, Customer.phone)

    rows: list[SaleRegistryCustomerRow] = []
    for cid, code, name, phone, units, inv_no, ord_no in (await db.execute(stmt)).all():
        in_warranty = cid in warr_ids
        amc_active = cid in amc_ids
        if warranty == "in" and not in_warranty:
            continue
        if warranty == "out" and in_warranty:
            continue
        if amc == "active" and not amc_active:
            continue
        rows.append(SaleRegistryCustomerRow(
            customer_id=cid, code=code, name=name, phone=phone, units=int(units),
            in_warranty=in_warranty, amc_active=amc_active,
            latest_order_number=ord_no, latest_invoice_number=inv_no,
        ))
    rows.sort(key=lambda r: r.name.lower())
    return rows
