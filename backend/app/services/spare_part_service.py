"""Spare parts (SOW §22): technician requests parts on a service → service manager
approves + fulfils from franchise-owned serial-tracked stock; faulty returns land as
'faulty' inventory the franchisee then fixes or discards. Reuses the inventory system."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.media import decode_base64_image
from app.core.permissions import Role, is_ho_role
from app.deps.scoping import assert_can_access, scope_query
from app.models.inventory_item import InventoryItem, InventoryStatus
from app.models.product import Product
from app.models.service_request import ServiceRequest
from app.models.spare_part import (
    SparePartRequest,
    SparePartRequestItem,
    SparePartRequestStatus,
    SparePartReturn,
    SparePartReturnMedia,
    SparePartReturnStatus,
)
from app.models.user import User
from app.services import inventory_service
from app.services.installation_service import (
    _ALLOWED_MEDIA_TYPES,
    _MAX_MEDIA_BYTES,
    _sniff_image,
)
from app.services.notification.events import Audience, Event, emit_safe

MIN_RETURN_PHOTOS = 2
SPARE_PART_TYPE_NAME = "Spare Part"


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _price(product: Product) -> Decimal:
    return Decimal(str(product.franchise_price if product.franchise_price is not None else product.mrp))


def part_charge(product: Product, quantity: int, unit_price: Decimal, coverage_type: str) -> Decimal:
    """Discounted spare-part charge: warranty/AMC waive the product's configured %."""
    disc = Decimal("0")
    if coverage_type == "warranty" and product.warranty_discount_percent is not None:
        disc = Decimal(str(product.warranty_discount_percent))
    elif coverage_type == "amc" and product.amc_discount_percent is not None:
        disc = Decimal(str(product.amc_discount_percent))
    gross = unit_price * quantity
    return (gross * (Decimal("100") - disc) / Decimal("100")).quantize(Decimal("0.01"))


async def _service_for_actor(db: AsyncSession, actor: User, service_id: uuid.UUID) -> ServiceRequest:
    sr = await db.get(ServiceRequest, service_id)
    if sr is None:
        raise NotFoundError("Service request not found")
    assert_can_access(sr.franchise_id, actor)
    return sr


# --- Requests --------------------------------------------------------------
async def create_request(db: AsyncSession, actor: User, data) -> SparePartRequest:
    from app.models.product_type import ProductType

    sr = await _service_for_actor(db, actor, data.service_request_id)
    spare_type = await db.scalar(
        select(ProductType).where(ProductType.name == SPARE_PART_TYPE_NAME)
    )
    items: list[SparePartRequestItem] = []
    for it in data.items:
        product = await db.get(Product, it.product_id)
        if product is None:
            raise NotFoundError("Product not found")
        if spare_type is not None and product.product_type_id != spare_type.id:
            raise ValidationError(f"{product.name} is not a spare part")
        items.append(
            SparePartRequestItem(
                product_id=product.id,
                product_name=product.name,
                quantity=it.quantity,
                unit_price=_price(product),
            )
        )
    req = SparePartRequest(
        service_request_id=sr.id,
        franchise_id=sr.franchise_id,
        status=SparePartRequestStatus.PENDING.value,
        note=data.note,
        requested_by_id=actor.id,
        items=items,
    )
    db.add(req)
    await db.commit()
    await db.refresh(req)
    await emit_safe(
        event=Event.SPARE_PART_REQUESTED,
        context={
            "message": f"Spare-part request on {sr.service_number} awaiting approval.",
            "category": "service",
            "data": {"service_id": str(sr.id), "spare_request_id": str(req.id)},
        },
        audience=Audience(franchise_id=str(sr.franchise_id)),
    )
    return req


async def list_requests(
    db: AsyncSession, actor: User, *, service_id: uuid.UUID | None = None, status: str | None = None
) -> list[SparePartRequest]:
    stmt = scope_query(select(SparePartRequest), SparePartRequest, actor)
    if service_id is not None:
        stmt = stmt.where(SparePartRequest.service_request_id == service_id)
    if status:
        stmt = stmt.where(SparePartRequest.status == status)
    stmt = stmt.order_by(SparePartRequest.created_at.desc())
    return list(await db.scalars(stmt))


async def get_request(db: AsyncSession, actor: User, request_id: uuid.UUID) -> SparePartRequest:
    req = await db.get(SparePartRequest, request_id)
    if req is None:
        raise NotFoundError("Spare-part request not found")
    assert_can_access(req.franchise_id, actor)
    return req


async def decide_request(db: AsyncSession, actor: User, request_id: uuid.UUID, *, approve: bool, note: str | None) -> SparePartRequest:
    req = await get_request(db, actor, request_id)
    if SparePartRequestStatus(req.status) != SparePartRequestStatus.PENDING:
        raise ConflictError("This request has already been decided")
    req.decided_by_id = actor.id
    req.decided_at = _now()
    req.decision_note = note
    req.status = (
        SparePartRequestStatus.APPROVED.value if approve else SparePartRequestStatus.REJECTED.value
    )
    await db.commit()
    await db.refresh(req)
    return req


async def cancel_request(db: AsyncSession, actor: User, request_id: uuid.UUID) -> SparePartRequest:
    req = await get_request(db, actor, request_id)
    if SparePartRequestStatus(req.status) in (
        SparePartRequestStatus.FULFILLED,
        SparePartRequestStatus.CANCELLED,
        SparePartRequestStatus.REJECTED,
    ):
        raise ConflictError("This request can no longer be cancelled")
    req.status = SparePartRequestStatus.CANCELLED.value
    await db.commit()
    await db.refresh(req)
    return req


async def fulfill_request(db: AsyncSession, actor: User, request_id: uuid.UUID) -> SparePartRequest:
    """SM fulfils: consume franchise-owned in-stock spare units per item, tag them to
    the service, and add the discounted parts cost to the service request."""
    req = await get_request(db, actor, request_id)
    if SparePartRequestStatus(req.status) not in (
        SparePartRequestStatus.PENDING,
        SparePartRequestStatus.APPROVED,
    ):
        raise ConflictError("Only a pending/approved request can be fulfilled")
    sr = await db.get(ServiceRequest, req.service_request_id)
    parts_total = Decimal("0")
    touched: set[uuid.UUID] = set()
    for it in req.items:
        if it.product_id is None:
            continue
        avail = await inventory_service.available_items(
            db, req.franchise_id, it.product_id, limit=it.quantity
        )
        if len(avail) < it.quantity:
            raise ValidationError(
                f"Not enough {it.product_name} in stock (have {len(avail)}, need {it.quantity})"
            )
        for item in avail:
            item.status = InventoryStatus.SOLD.value
            item.service_request_id = sr.id if sr else None
            item.customer_id = sr.customer_id if sr else None
            touched.add(it.product_id)
        product = await db.get(Product, it.product_id)
        if product is not None:
            parts_total += part_charge(
                product, it.quantity, Decimal(str(it.unit_price)),
                sr.coverage_type if sr else "none",
            )
    await db.flush()
    for pid in touched:
        await inventory_service.sync_cache(db, req.franchise_id, pid)
    if sr is not None:
        sr.parts_cost = (Decimal(str(sr.parts_cost or 0)) + parts_total)
    req.status = SparePartRequestStatus.FULFILLED.value
    req.decided_by_id = actor.id
    req.decided_at = _now()
    await db.commit()
    await db.refresh(req)
    return req


# --- Returns (faulty parts) ------------------------------------------------
async def create_return(db: AsyncSession, actor: User, data) -> SparePartReturn:
    if data.service_request_id is not None:
        sr = await _service_for_actor(db, actor, data.service_request_id)
        franchise_id = sr.franchise_id
    else:
        franchise_id = actor.franchise_id
    if franchise_id is None:
        raise ValidationError("A franchise context is required for a spare-part return")
    ret = SparePartReturn(
        service_request_id=data.service_request_id,
        franchise_id=franchise_id,
        product_id=data.product_id,
        name=data.name,
        description=data.description,
        serial=data.serial,
        fault=data.fault,
        status=SparePartReturnStatus.PENDING.value,
        requested_by_id=actor.id,
    )
    db.add(ret)
    await db.commit()
    await db.refresh(ret)
    return ret


async def list_returns(
    db: AsyncSession, actor: User, *, status: str | None = None
) -> list[SparePartReturn]:
    stmt = scope_query(select(SparePartReturn), SparePartReturn, actor)
    if status:
        stmt = stmt.where(SparePartReturn.status == status)
    stmt = stmt.order_by(SparePartReturn.created_at.desc())
    return list(await db.scalars(stmt))


async def get_return(db: AsyncSession, actor: User, return_id: uuid.UUID) -> SparePartReturn:
    ret = await db.get(SparePartReturn, return_id)
    if ret is None:
        raise NotFoundError("Spare-part return not found")
    assert_can_access(ret.franchise_id, actor)
    return ret


async def _return_media_count(db: AsyncSession, return_id: uuid.UUID) -> int:
    n = await db.scalar(
        select(func.count()).select_from(SparePartReturnMedia).where(
            SparePartReturnMedia.spare_part_return_id == return_id
        )
    )
    return int(n or 0)


async def add_return_media(db: AsyncSession, actor: User, return_id: uuid.UUID, data) -> SparePartReturnMedia:
    ret = await get_return(db, actor, return_id)
    ctype = (data.content_type or "image/png").strip().lower()
    if ctype not in _ALLOWED_MEDIA_TYPES:
        raise ValidationError("Only PNG, JPEG or WEBP images are allowed")
    raw = decode_base64_image(data.data_base64, _MAX_MEDIA_BYTES)
    if not _sniff_image(raw):
        raise ValidationError("Invalid or oversized image")
    media = SparePartReturnMedia(
        spare_part_return_id=ret.id, kind="return_photo", content_type=ctype,
        caption=data.caption, data=raw, created_by_id=actor.id,
    )
    db.add(media)
    await db.commit()
    await db.refresh(media)
    return media


async def list_return_media(
    db: AsyncSession, actor: User, return_id: uuid.UUID
) -> list[SparePartReturnMedia]:
    """All proof photos attached to a faulty-part return (for later review)."""
    ret = await get_return(db, actor, return_id)
    rows = await db.scalars(
        select(SparePartReturnMedia)
        .where(SparePartReturnMedia.spare_part_return_id == ret.id)
        .order_by(SparePartReturnMedia.created_at)
    )
    return list(rows)


async def get_return_media(
    db: AsyncSession, actor: User, return_id: uuid.UUID, media_id: uuid.UUID
) -> tuple[bytes, str]:
    ret = await get_return(db, actor, return_id)
    media = await db.get(SparePartReturnMedia, media_id)
    if not media or media.spare_part_return_id != ret.id:
        raise NotFoundError("Media not found")
    return media.data, media.content_type


async def accept_return(db: AsyncSession, actor: User, return_id: uuid.UUID) -> SparePartReturn:
    """SM accepts a return → a franchise-owned 'faulty' inventory unit (≥2 photos)."""
    ret = await get_return(db, actor, return_id)
    if SparePartReturnStatus(ret.status) != SparePartReturnStatus.PENDING:
        raise ConflictError("This return has already been reviewed")
    if await _return_media_count(db, ret.id) < MIN_RETURN_PHOTOS:
        raise ValidationError(f"At least {MIN_RETURN_PHOTOS} photos are required")
    item = InventoryItem(
        product_id=ret.product_id,
        product_name=ret.name,
        ups4me_serial=ret.serial,
        owner_franchise_id=ret.franchise_id,
        status=InventoryStatus.FAULTY.value,
    )
    db.add(item)
    await db.flush()
    ret.inventory_item_id = item.id
    ret.decided_by_id = actor.id
    ret.status = SparePartReturnStatus.ACCEPTED.value
    await db.commit()
    await db.refresh(ret)
    return ret


# --- Faulty inventory management -------------------------------------------
# Owner-scoped like the rest of inventory: HO roles (warehouse) see/manage HO-owned
# units (owner_franchise_id NULL), franchise roles their own franchise's units, and
# an unbound admin everything.
def _faulty_owner_scope(actor: User) -> tuple[bool, uuid.UUID | None]:
    """(sees_all, owner_franchise_id) for the actor's faulty-inventory view."""
    if Role(actor.role) == Role.ADMIN and actor.franchise_id is None:
        return True, None
    if is_ho_role(actor.role):
        return False, None
    return False, actor.franchise_id


async def list_faulty(db: AsyncSession, actor: User) -> list[InventoryItem]:
    sees_all, owner = _faulty_owner_scope(actor)
    stmt = select(InventoryItem).where(InventoryItem.status == InventoryStatus.FAULTY.value)
    if not sees_all:
        stmt = stmt.where(
            InventoryItem.owner_franchise_id.is_(None)
            if owner is None
            else InventoryItem.owner_franchise_id == owner
        )
    return list(await db.scalars(stmt.order_by(InventoryItem.product_name, InventoryItem.created_at)))


async def _faulty_item(db: AsyncSession, actor: User, item_id: uuid.UUID) -> InventoryItem:
    item = await db.get(InventoryItem, item_id)
    if item is None or item.status != InventoryStatus.FAULTY.value:
        raise NotFoundError("Faulty item not found")
    sees_all, owner = _faulty_owner_scope(actor)
    if not sees_all and item.owner_franchise_id != owner:
        raise ForbiddenError("Not your inventory")
    return item


async def mark_fixed(db: AsyncSession, actor: User, item_id: uuid.UUID) -> InventoryItem:
    item = await _faulty_item(db, actor, item_id)
    item.status = InventoryStatus.IN_STOCK.value
    await db.flush()
    if item.product_id:
        await inventory_service.sync_cache(db, item.owner_franchise_id, item.product_id)
    await db.commit()
    await db.refresh(item)
    return item


async def discard(db: AsyncSession, actor: User, item_id: uuid.UUID) -> None:
    """Permanently remove a discarded faulty unit — it is gone from the database.
    Faulty units aren't counted as in-stock, so the stock cache is unaffected."""
    item = await _faulty_item(db, actor, item_id)
    await db.delete(item)
    await db.commit()
