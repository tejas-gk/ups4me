"""Product catalog — global master data (not franchise-scoped)."""

from __future__ import annotations

import uuid

from datetime import datetime, timezone

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, NotFoundError
from app.models.product import Product
from app.models.product_type import ProductType
from app.schemas.product import ProductCreate, ProductUpdate
from app.services import code_service


async def list_products(
    db: AsyncSession,
    *,
    page: int = 1,
    page_size: int = 50,
    search: str | None = None,
    active_only: bool = False,
    product_type_id: uuid.UUID | None = None,
    archived_only: bool = False,
) -> tuple[list[Product], int]:
    stmt = select(Product)
    # Archived products are hidden from normal lists and shown only on demand.
    stmt = stmt.where(
        Product.archived_at.is_not(None) if archived_only else Product.archived_at.is_(None)
    )
    if active_only:
        stmt = stmt.where(Product.is_active.is_(True))
    if product_type_id is not None:
        stmt = stmt.where(Product.product_type_id == product_type_id)
    if search:
        like = f"%{search}%"
        stmt = stmt.where(or_(Product.name.ilike(like), Product.code.ilike(like)))
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(Product.name).limit(page_size).offset((page - 1) * page_size)
    return list(await db.scalars(stmt)), int(total or 0)


async def get_product(db: AsyncSession, product_id: uuid.UUID) -> Product:
    product = await db.get(Product, product_id)
    if not product:
        raise NotFoundError("Product not found")
    return product


async def create_product(db: AsyncSession, data: ProductCreate) -> Product:
    # Code is auto-generated from the product type's prefix (<PREFIX>-00001),
    # falling back to PRD when the product has no type / the type has no prefix.
    prefix: str | None = None
    if data.product_type_id is not None:
        pt = await db.get(ProductType, data.product_type_id)
        prefix = pt.prefix if pt else None
    code = await code_service.next_product_code(db, prefix)
    product = Product(code=code, **data.model_dump())
    db.add(product)
    await db.commit()
    await db.refresh(product)
    return product


async def update_product(
    db: AsyncSession, product_id: uuid.UUID, data: ProductUpdate
) -> Product:
    product = await get_product(db, product_id)
    if product.archived_at is not None:
        raise ConflictError("This product is archived and can't be edited.")
    for field, value in data.model_dump(exclude_unset=True).items():
        if field == "warranty_coverage" and value is None:
            continue  # NOT NULL column — an explicit null leaves it unchanged
        setattr(product, field, value)
    await db.commit()
    await db.refresh(product)
    return product


async def archive_product(db: AsyncSession, product_id: uuid.UUID) -> Product:
    """Archive a catalog product: hidden from lists and no longer editable, but
    kept intact so historical orders/quotations/invoices stay referable."""
    product = await get_product(db, product_id)
    if product.archived_at is not None:
        raise ConflictError("This product is already archived.")
    product.archived_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(product)
    return product
