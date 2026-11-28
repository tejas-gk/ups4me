"""Quotation logic (SOW §6/§7): franchise scoping, totals from lines with a single
company GST rate, discount-based auto/HO approval, and a versioned revision chain.

Every amendment or revert creates a NEW quotation row in the same chain; exactly one
row per chain is ``is_current`` and all actions target it. Older rows are read-only
history."""

from __future__ import annotations

import uuid
from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError, ValidationError
from app.core.permissions import Perm, Role, has_permission
from app.deps.scoping import (
    assert_can_access,
    attach_franchise_names,
    resolve_franchise_for_create,
    scope_query,
)
from app.models.lead import Lead, LeadStatus
from app.models.quotation import Quotation, QuotationLine, QuotationStatus
from app.models.user import User
from app.schemas.quotation import QuotationCreate, QuotationLineIn, QuotationUpdate
from app.services.notification.events import Audience, Event, emit_safe
from app.services import audit_service, code_service, inventory_service
from app.services.settings_service import get_gst_rate

_Q2 = Decimal("0.01")

# A quotation may only be created once its lead has reached the qualified stage.
_QUOTE_ELIGIBLE_LEAD = {
    LeadStatus.QUALIFIED,
    LeadStatus.QUOTATION_SENT,
    LeadStatus.NEGOTIATION,
}

_TRANSITIONS: dict[QuotationStatus, set[QuotationStatus]] = {
    QuotationStatus.DRAFT: {QuotationStatus.SUBMITTED, QuotationStatus.APPROVED},
    QuotationStatus.SUBMITTED: {
        QuotationStatus.APPROVED,
        QuotationStatus.REJECTED,
        QuotationStatus.DRAFT,
    },
    QuotationStatus.APPROVED: {QuotationStatus.SENT},
    QuotationStatus.REJECTED: {QuotationStatus.DRAFT},
    QuotationStatus.SENT: {QuotationStatus.CONVERTED},
    QuotationStatus.CONVERTED: set(),
    QuotationStatus.EXPIRED: set(),
}


def _money(v: Decimal) -> Decimal:
    return v.quantize(_Q2, rounding=ROUND_HALF_UP)


def _initial_status(discount_total: Decimal) -> str:
    """No discount → auto-approved; any discount → needs head-office approval."""
    return (
        QuotationStatus.APPROVED.value
        if Decimal(discount_total) <= 0
        else QuotationStatus.SUBMITTED.value
    )


async def _build_lines(
    db: AsyncSession, items: list[QuotationLineIn]
) -> tuple[list[QuotationLine], dict[str, Decimal]]:
    """Build line rows with computed line_total, and the quotation totals. Every line
    must reference a catalog product (no free-text) — the description comes from the
    product name. GST% is server-authoritative: each line uses its product's
    ``gst_percent``, falling back to the company-wide rate when the product leaves
    it undefined (spec 1.1/1.2). The unit price is equally server-authoritative —
    it is read from the product ledger (``Product.mrp``, GST-exclusive), never
    from the request, so quotations cannot be used to alter prices."""
    from app.models.product import Product

    company_rate = await get_gst_rate(db)  # percent, e.g. Decimal("18")
    subtotal = discount_total = gst_total = Decimal("0")
    rows: list[QuotationLine] = []
    for it in items:
        if it.product_id is None:
            raise ValidationError("Each quotation line must reference a catalog product")
        product = await db.get(Product, it.product_id)
        if product is None or not product.is_active:
            raise ValidationError("Quotation line references an unknown or inactive product")
        line_rate = product.gst_percent if product.gst_percent is not None else company_rate
        gst_frac = Decimal(line_rate) / 100
        price = Decimal(product.mrp)  # ledger price — never client-supplied
        qty = Decimal(it.quantity)
        disc = Decimal(str(it.discount_percent)) / 100
        gross = price * qty
        line_discount = gross * disc
        net = gross - line_discount
        line_gst = net * gst_frac
        subtotal += gross
        discount_total += line_discount
        gst_total += line_gst
        rows.append(
            QuotationLine(
                product_id=it.product_id,
                description=product.name,  # server-authoritative — no manual product text
                unit_price=_money(price),
                quantity=it.quantity,
                discount_percent=Decimal(str(it.discount_percent)),
                gst_percent=Decimal(line_rate),
                line_total=_money(net + line_gst),
            )
        )
    total = subtotal - discount_total + gst_total
    totals = {
        "subtotal": _money(subtotal),
        "discount_total": _money(discount_total),
        "gst_total": _money(gst_total),
        "total": _money(total),
    }
    return rows, totals


def _clone_lines(src: Quotation) -> list[QuotationLine]:
    """Fresh QuotationLine rows duplicating another quotation's lines."""
    return [
        QuotationLine(
            product_id=l.product_id,
            description=l.description,
            unit_price=l.unit_price,
            quantity=l.quantity,
            discount_percent=l.discount_percent,
            gst_percent=l.gst_percent,
            line_total=l.line_total,
        )
        for l in src.lines
    ]


def _totals_of(q: Quotation) -> dict[str, Decimal]:
    return {
        "subtotal": q.subtotal,
        "discount_total": q.discount_total,
        "gst_total": q.gst_total,
        "total": q.total,
    }


async def _next_quote_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "quotation", franchise_id=franchise_id)


async def _chain(db: AsyncSession, quote: Quotation) -> list[Quotation]:
    """All revisions in a quote's chain, oldest first (rev 1 → rev N)."""
    root = quote.chain_id
    return list(
        await db.scalars(
            select(Quotation)
            .where(Quotation.root_id == root)
            .order_by(Quotation.revision_number)
        )
    )


async def list_quotations(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    status: str | None = None,
    search: str | None = None,
    lead_id: uuid.UUID | None = None,
    current_only: bool = False,
) -> tuple[list[Quotation], int]:
    stmt = scope_query(select(Quotation), Quotation, actor)
    if status:
        stmt = stmt.where(Quotation.status == status)
    if lead_id:
        stmt = stmt.where(Quotation.lead_id == lead_id)
    if current_only:
        stmt = stmt.where(Quotation.is_current.is_(True))
    if search:
        stmt = stmt.where(Quotation.customer_name.ilike(f"%{search}%"))
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = (
        stmt.order_by(Quotation.created_at.desc())
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    return items, int(total or 0)


async def get_quotation(db: AsyncSession, actor: User, quote_id: uuid.UUID) -> Quotation:
    quote = await db.get(Quotation, quote_id)
    if not quote:
        raise NotFoundError("Quotation not found")
    assert_can_access(quote.franchise_id, actor)
    return quote


# --- #9 Live stock during quotation (spec Note 02) -----------------------------
async def stock_map(
    db: AsyncSession,
    actor: User,
    franchise_id: uuid.UUID,
    product_ids: list[uuid.UUID] | None = None,
) -> dict[uuid.UUID, int]:
    """Live per-franchise available-to-sell stock keyed by product_id, computed from
    the actual count of IN_STOCK InventoryItem units (the same source the order
    conversion gate and serial sheet use) — NOT the StockLevel cache, which drifts
    (it can even go negative) because a dispatch path bumps it without backing units.
    Display-only; no reservation/decrement. Only products with stock are returned."""
    assert_can_access(franchise_id, actor)
    counts = await inventory_service.counts_by_product(db, franchise_id)
    if product_ids:
        wanted = set(product_ids)
        return {pid: n for pid, n in counts.items() if pid in wanted}
    return counts


# --- #12 Revision history: the real-row chain -----------------------------------
async def list_revisions(
    db: AsyncSession, actor: User, quote_id: uuid.UUID
) -> list[Quotation]:
    """Every revision in the quote's chain, newest first."""
    quote = await get_quotation(db, actor, quote_id)
    chain = await _chain(db, quote)
    return list(reversed(chain))


async def _emit_quote_status(quote: Quotation) -> None:
    """Notify on the status a freshly created/amended revision lands in."""
    if quote.status == QuotationStatus.SUBMITTED.value:
        await emit_safe(
            event=Event.QUOTE_SUBMITTED,
            context={
                "message": (
                    f"Quotation {quote.quote_number} ({quote.customer_name}, "
                    f"₹{quote.total}) has a discount and needs head-office approval."
                ),
                "category": "quotation",
                "data": {"quotation_id": str(quote.id), "quote_number": quote.quote_number},
            },
            audience=Audience(franchise_id=str(quote.franchise_id)),
        )
    elif quote.status == QuotationStatus.APPROVED.value and quote.created_by_id:
        await emit_safe(
            event=Event.QUOTE_APPROVED,
            context={
                "message": (
                    f"Quotation {quote.quote_number} ({quote.customer_name}) was "
                    "auto-approved (no discount) — ready to share."
                ),
                "category": "quotation",
                "data": {"quotation_id": str(quote.id), "quote_number": quote.quote_number},
            },
            audience=Audience(user_ids=[str(quote.created_by_id)]),
        )


async def create_quotation(db: AsyncSession, actor: User, data: QuotationCreate) -> Quotation:
    franchise_id = resolve_franchise_for_create(actor.role, data.franchise_id, actor)
    if franchise_id is None:
        raise ValidationError("franchise_id is required for a quotation")
    # A quotation is always anchored to a lead or an existing customer — never a
    # standalone free-text customer (spec: create from a lead or a customer order).
    if data.lead_id is None and data.customer_id is None:
        raise ValidationError(
            "A quotation must be created from a lead or an existing customer."
        )
    if data.lead_id is not None:
        lead = await db.get(Lead, data.lead_id)
        if lead is None:
            raise NotFoundError("Lead not found")
        assert_can_access(lead.franchise_id, actor)
        if LeadStatus(lead.status) not in _QUOTE_ELIGIBLE_LEAD:
            raise ConflictError(
                "A quotation can only be created once the lead is qualified"
            )
        # One quotation chain per lead — a further quote must be a REVISION.
        existing = await db.scalar(
            select(Quotation.id)
            .where(Quotation.lead_id == data.lead_id, Quotation.is_current.is_(True))
            .limit(1)
        )
        if existing is not None:
            raise ConflictError(
                "This lead already has a quotation — edit it to create a new revision."
            )
    rows, totals = await _build_lines(db, data.lines)
    quote = Quotation(
        franchise_id=franchise_id,
        quote_number=await _next_quote_number(db, franchise_id),
        lead_id=data.lead_id,
        customer_id=data.customer_id,
        customer_name=data.customer_name,
        status=_initial_status(totals["discount_total"]),
        created_by_id=actor.id,
        notes=data.notes,
        delivery_within_days=data.delivery_within_days,
        revision_number=1,
        is_current=True,
        lines=rows,
        **totals,
    )
    db.add(quote)
    await db.flush()
    quote.root_id = quote.id  # rev 1 is its own chain root
    await audit_service.record(
        db,
        actor,
        "Created quotation",
        "quotation",
        quote.id,
        franchise_id=quote.franchise_id,
        summary=quote.quote_number,
    )
    await db.commit()
    await db.refresh(quote)
    await _emit_quote_status(quote)
    return quote


async def update_quotation(
    db: AsyncSession, actor: User, quote_id: uuid.UUID, data: QuotationUpdate
) -> Quotation:
    """Amend the CURRENT revision → creates a NEW revision (rev N+1) and marks the
    prior revision read-only. Approval is recomputed from the new discount."""
    current = await get_quotation(db, actor, quote_id)
    if not current.is_current:
        raise ConflictError("Amend the current revision, not an older one")
    if QuotationStatus(current.status) in (
        QuotationStatus.CONVERTED,
        QuotationStatus.EXPIRED,
    ):
        raise ConflictError("This quotation can no longer be amended")

    if data.lines is not None:
        rows, totals = await _build_lines(db, data.lines)
    else:
        rows, totals = _clone_lines(current), _totals_of(current)

    new_q = Quotation(
        franchise_id=current.franchise_id,
        quote_number=await _next_quote_number(db, current.franchise_id),
        lead_id=current.lead_id,
        customer_id=current.customer_id,
        customer_name=data.customer_name or current.customer_name,
        status=_initial_status(totals["discount_total"]),
        created_by_id=actor.id,
        notes=data.notes if data.notes is not None else current.notes,
        delivery_within_days=(
            data.delivery_within_days
            if data.delivery_within_days is not None
            else current.delivery_within_days
        ),
        revision_number=current.revision_number + 1,
        is_current=True,
        root_id=current.chain_id,
        previous_id=current.id,
        data={"reason": data.reason} if data.reason else {},
        lines=rows,
        **totals,
    )
    current.is_current = False
    db.add(new_q)
    await db.flush()
    await audit_service.record(
        db,
        actor,
        "Revised quotation",
        "quotation",
        new_q.id,
        franchise_id=new_q.franchise_id,
        summary=new_q.quote_number,
    )
    await db.commit()
    await db.refresh(new_q)
    await _emit_quote_status(new_q)
    return new_q


async def revert_to(db: AsyncSession, actor: User, revision_id: uuid.UUID) -> Quotation:
    """Clone an older revision's values as a NEW current revision (rev N+1)."""
    target = await get_quotation(db, actor, revision_id)
    chain = await _chain(db, target)
    current = next((q for q in chain if q.is_current), chain[-1])
    if QuotationStatus(current.status) in (
        QuotationStatus.CONVERTED,
        QuotationStatus.EXPIRED,
    ):
        raise ConflictError("This quotation chain can no longer be revised")
    max_rev = max(q.revision_number for q in chain)
    totals = _totals_of(target)
    new_q = Quotation(
        franchise_id=target.franchise_id,
        quote_number=await _next_quote_number(db, target.franchise_id),
        lead_id=target.lead_id,
        customer_id=target.customer_id,
        customer_name=target.customer_name,
        status=_initial_status(totals["discount_total"]),
        created_by_id=actor.id,
        notes=target.notes,
        delivery_within_days=target.delivery_within_days,
        revision_number=max_rev + 1,
        is_current=True,
        root_id=target.chain_id,
        previous_id=target.id,
        data={"reverted_from": str(target.id), "reverted_to_rev": target.revision_number},
        lines=_clone_lines(target),
        **totals,
    )
    current.is_current = False
    db.add(new_q)
    await db.flush()
    await audit_service.record(
        db,
        actor,
        "Revised quotation",
        "quotation",
        new_q.id,
        franchise_id=new_q.franchise_id,
        summary=new_q.quote_number,
    )
    await db.commit()
    await db.refresh(new_q)
    await _emit_quote_status(new_q)
    return new_q


async def transition(
    db: AsyncSession, actor: User, quote_id: uuid.UUID, to: QuotationStatus
) -> Quotation:
    quote = await get_quotation(db, actor, quote_id)
    if not quote.is_current:
        raise ConflictError("Only the current revision can change status")
    current = QuotationStatus(quote.status)
    if to not in _TRANSITIONS.get(current, set()):
        raise ConflictError(f"Cannot move quotation from '{current.value}' to '{to.value}'")
    if to == QuotationStatus.APPROVED:
        # A DISCOUNT is approved by the HO Executive and nobody else; a
        # zero-discount quote can still be self-approved by the sales side
        # (sales exec / franchise manager) or by finance.
        role = Role(actor.role)
        has_discount = quote.discount_total is not None and Decimal(quote.discount_total) > 0
        if has_discount:
            if role is not Role.HO_EXECUTIVE:
                raise ForbiddenError(
                    "Only a Head Office Executive can approve a discounted quotation"
                )
        elif role not in (
            Role.ADMIN,
            Role.HO_EXECUTIVE,
            Role.FINANCE,
            Role.FRANCHISE_MANAGER,
            Role.SALES_EXECUTIVE,
        ):
            raise ForbiddenError("You cannot approve quotations")
    elif to == QuotationStatus.REJECTED:
        if not has_permission(actor.role, Perm.QUOTE_APPROVE):
            raise ForbiddenError("You cannot reject quotations")
    elif not has_permission(actor.role, Perm.QUOTE_MANAGE):
        raise ForbiddenError("You cannot change this quotation")

    quote.status = to.value
    # Sharing a quote advances its lead into the quotation_sent stage.
    if to == QuotationStatus.SENT and quote.lead_id is not None:
        lead = await db.get(Lead, quote.lead_id)
        if lead is not None and LeadStatus(lead.status) == LeadStatus.QUALIFIED:
            lead.status = LeadStatus.QUOTATION_SENT.value
    await audit_service.record(
        db,
        actor,
        "Changed quotation status",
        "quotation",
        quote.id,
        franchise_id=quote.franchise_id,
        status_from=current.value,
        status_to=to.value,
    )
    await db.commit()
    await db.refresh(quote)

    if to == QuotationStatus.SUBMITTED:
        await emit_safe(
            event=Event.QUOTE_SUBMITTED,
            context={
                "message": (
                    f"Quotation {quote.quote_number} ({quote.customer_name}, "
                    f"₹{quote.total}) needs approval."
                ),
                "category": "quotation",
                "data": {"quotation_id": str(quote.id), "quote_number": quote.quote_number},
            },
            audience=Audience(franchise_id=str(quote.franchise_id)),
        )
    elif to in (QuotationStatus.APPROVED, QuotationStatus.REJECTED):
        approved = to == QuotationStatus.APPROVED
        await emit_safe(
            event=Event.QUOTE_APPROVED if approved else Event.QUOTE_REJECTED,
            context={
                "message": (
                    f"Quotation {quote.quote_number} ({quote.customer_name}) was "
                    f"{'approved' if approved else 'rejected'}."
                ),
                "category": "quotation",
                "data": {"quotation_id": str(quote.id), "quote_number": quote.quote_number},
            },
            audience=Audience(user_ids=[str(quote.created_by_id)]),
        )
    # SENT → the recipient is the customer, and no customer users exist; no emit.
    return quote


async def render_pdf(db: AsyncSession, actor: User, quote_id: uuid.UUID) -> tuple[Quotation, bytes]:
    """Fetch + access-check a quotation and render its PDF bytes."""
    from app.models.franchise import Franchise
    from app.services.quotation_pdf import render_quotation_pdf

    quote = await get_quotation(db, actor, quote_id)
    seller = await db.get(Franchise, quote.franchise_id)
    return quote, render_quotation_pdf(quote, seller)
