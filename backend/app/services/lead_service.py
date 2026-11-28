"""Lead (sales funnel) logic: franchise scoping, a funnel state machine, and
convert-on-Won → Customer (SOW §2/§3/§4)."""

from __future__ import annotations

import uuid
from decimal import Decimal
from datetime import datetime, timezone

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import ConflictError, NotFoundError, ValidationError
from app.core.permissions import Role, is_ho_role
from app.deps.scoping import (
    assert_can_access,
    attach_expected_delivery_by_lead,
    attach_franchise_names,
    resolve_franchise_for_create,
    scope_query,
)
from app.models.customer import Customer
from app.models.lead import Lead, LeadRequirementItem, LeadStatus
from app.models.lead_followup import FollowupStatus, LeadFollowup
from app.models.product_type import ProductType
from app.models.user import User
from app.schemas.lead import LeadCreate, LeadUpdate
from app.services import audit_service, code_service
from app.services.notification.events import Audience, Event, emit_safe

# Highest-to-lowest precedence when several requirement conditions fire at once.
# The default target role (no condition fired) is the sales executive.
_ROLE_PRECEDENCE = [
    Role.ADMIN.value,
    Role.HO_EXECUTIVE.value,
    Role.SERVICE_MANAGER.value,
    Role.CUSTOMER_SUPPORT.value,
    Role.SALES_EXECUTIVE.value,
]
_DEFAULT_TARGET_ROLE = Role.SALES_EXECUTIVE.value


def _role_rank(role: str) -> int:
    try:
        return _ROLE_PRECEDENCE.index(role)
    except ValueError:
        return len(_ROLE_PRECEDENCE)

# Allowed funnel transitions (SOW §2 statuses).
_LEAD_TRANSITIONS: dict[LeadStatus, set[LeadStatus]] = {
    LeadStatus.NEW: {LeadStatus.CONTACTED, LeadStatus.LOST},
    LeadStatus.CONTACTED: {
        LeadStatus.REQUIREMENT_COLLECTED,
        LeadStatus.QUALIFIED,
        LeadStatus.LOST,
    },
    LeadStatus.REQUIREMENT_COLLECTED: {LeadStatus.QUALIFIED, LeadStatus.LOST},
    LeadStatus.QUALIFIED: {LeadStatus.QUOTATION_SENT, LeadStatus.LOST},
    LeadStatus.QUOTATION_SENT: {
        LeadStatus.NEGOTIATION,
        LeadStatus.WON,
        LeadStatus.LOST,
    },
    LeadStatus.NEGOTIATION: {LeadStatus.WON, LeadStatus.LOST},
    LeadStatus.WON: set(),
    LeadStatus.LOST: {LeadStatus.NEW},  # allow re-opening a lost lead
}


def _evaluate_field_routing(field: "ProductTypeField", value) -> str | None:
    """A single field's routing verdict for a captured value, or None if it does
    not fire. number → below/at-or-above a threshold; dropdown → per-option role."""
    routing = field.routing or {}
    if not routing or value is None or value == "":
        return None
    if field.datatype == "number":
        threshold = routing.get("threshold")
        if threshold is None:
            return None
        try:
            num = float(value)
        except (TypeError, ValueError):
            return None
        if num >= float(threshold):
            return routing.get("role_at_or_above")
        return routing.get("role_below")
    if field.datatype == "dropdown":
        options = routing.get("options") or {}
        return options.get(str(value))
    return None


async def _resolve_target_role(db: AsyncSession, requirements) -> str:
    """Highest-precedence role selected by any requirement's field conditions,
    defaulting to the sales executive when nothing fires. Works for Pydantic
    inputs (product_type_id + values) and ORM rows alike."""
    type_ids = {
        r.product_type_id
        for r in (requirements or [])
        if getattr(r, "product_type_id", None) is not None
    }
    if not type_ids:
        return _DEFAULT_TARGET_ROLE
    types = {
        t.id: t
        for t in await db.scalars(select(ProductType).where(ProductType.id.in_(type_ids)))
    }
    fired: list[str] = []
    for r in requirements:
        pt = types.get(getattr(r, "product_type_id", None))
        if pt is None:
            continue
        values = r.values or {}
        for f in pt.fields:
            role = _evaluate_field_routing(f, values.get(f.name))
            if role:
                fired.append(role)
    if not fired:
        return _DEFAULT_TARGET_ROLE
    return min(fired, key=_role_rank)


# --- Auto lead assignment (REQ §1, spec Note 01) --------------------------------
# The lead's franchise is the location/zone allocation; within that pool (or the
# global HO exec pool for >= threshold kVA leads) we pick the least-loaded exec.
# These functions must NOT use scope_query: HO execs have franchise_id NULL and a
# franchise-scoped query would drop them.

async def _active_lead_counts(
    db: AsyncSession, user_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Non-terminal (active) lead count per assignee, for the given users."""
    if not user_ids:
        return {}
    rows = await db.execute(
        select(Lead.assigned_to_id, func.count())
        .where(
            Lead.assigned_to_id.in_(user_ids),
            Lead.status.notin_([LeadStatus.WON.value, LeadStatus.LOST.value]),
        )
        .group_by(Lead.assigned_to_id)
    )
    return {uid: n for uid, n in rows.all()}


async def _pool_for_role(
    db: AsyncSession, franchise_id: uuid.UUID, role: str
) -> list[User]:
    """Active users eligible for a target role. HO roles form a global pool;
    franchise roles are scoped to the lead's franchise. When the target is the
    sales executive but the franchise has none, fall back to the franchisee."""
    stmt = select(User).where(User.role == role, User.is_active.is_(True))
    if not is_ho_role(role):
        stmt = stmt.where(User.franchise_id == franchise_id)
    pool = list(await db.scalars(stmt))
    if pool or role != Role.SALES_EXECUTIVE.value:
        return pool
    return list(
        await db.scalars(
            select(User).where(
                User.role == Role.FRANCHISE_MANAGER.value,
                User.franchise_id == franchise_id,
                User.is_active.is_(True),
            )
        )
    )


async def _least_loaded_of_role(
    db: AsyncSession, franchise_id: uuid.UUID, role: str
) -> User | None:
    """Least-loaded active user of the target role for a new lead, or None if the
    pool is empty. Ties broken by full_name for deterministic behaviour."""
    pool = await _pool_for_role(db, franchise_id, role)
    if not pool:
        return None
    counts = await _active_lead_counts(db, [u.id for u in pool])
    return min(pool, key=lambda u: (counts.get(u.id, 0), u.full_name))


async def list_assignees(
    db: AsyncSession, actor: User, *, franchise_id: uuid.UUID | None = None
) -> list[tuple[User, int]]:
    """Users eligible to own a lead in the target franchise plus the global HO
    executive pool, each with their current active-lead count. HO actors may pass
    a franchise_id to narrow; franchise actors are forced to their own franchise."""
    target = franchise_id if is_ho_role(actor.role) else actor.franchise_id
    stmt = select(User).where(
        User.is_active.is_(True),
        User.role.in_(
            [
                Role.SALES_EXECUTIVE.value,
                Role.FRANCHISE_MANAGER.value,
                Role.HO_EXECUTIVE.value,
            ]
        ),
    )
    if target is not None:
        stmt = stmt.where(
            or_(User.franchise_id == target, User.role == Role.HO_EXECUTIVE.value)
        )
    # An HO actor that didn't narrow to a franchise sees the full cross-franchise
    # eligible pool (per the docstring); franchise actors always have a target.
    users = list(await db.scalars(stmt.order_by(User.full_name)))
    counts = await _active_lead_counts(db, [u.id for u in users])
    return [(u, counts.get(u.id, 0)) for u in users]


async def _next_lead_number(db: AsyncSession, franchise_id) -> str:
    return await code_service.next_for(db, "lead", franchise_id=franchise_id)


async def list_leads(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 50,
    status: str | None = None,
    source: str | None = None,
    search: str | None = None,
) -> tuple[list[Lead], int]:
    stmt = scope_query(select(Lead), Lead, actor)
    if status:
        stmt = stmt.where(Lead.status == status)
    if source:
        stmt = stmt.where(Lead.source == source)
    if search:
        like = f"%{search}%"
        stmt = stmt.where(
            or_(
                Lead.customer_name.ilike(like),
                Lead.phone.ilike(like),
                Lead.email.ilike(like),
            )
        )
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = (
        stmt.order_by(Lead.created_at.desc())
        .limit(page_size)
        .offset((page - 1) * page_size)
    )
    items = list(await db.scalars(stmt))
    await attach_franchise_names(db, items)
    await attach_expected_delivery_by_lead(db, items)
    return items, int(total or 0)


async def get_lead(db: AsyncSession, actor: User, lead_id: uuid.UUID) -> Lead:
    lead = await db.get(Lead, lead_id)
    if not lead:
        raise NotFoundError("Lead not found")
    assert_can_access(lead.franchise_id, actor)
    await attach_expected_delivery_by_lead(db, [lead])
    return lead


async def _build_requirement_items(
    db: AsyncSession, requirements
) -> list[LeadRequirementItem]:
    """Construct requirement ORM rows, snapshotting the product type name and
    validating that each referenced product type exists."""
    if not requirements:
        return []
    type_ids = {r.product_type_id for r in requirements}
    names = {
        t.id: t.name
        for t in await db.scalars(select(ProductType).where(ProductType.id.in_(type_ids)))
    }
    missing = type_ids - names.keys()
    if missing:
        raise ValidationError("Unknown product type on a requirement line")
    return [
        LeadRequirementItem(
            product_type_id=r.product_type_id,
            product_type_name=names.get(r.product_type_id),
            quantity=r.quantity,
            values=dict(r.values or {}),
        )
        for r in requirements
    ]


async def create_lead(db: AsyncSession, actor: User, data: LeadCreate) -> Lead:
    franchise_id = resolve_franchise_for_create(actor.role, data.franchise_id, actor)
    if franchise_id is None:
        raise ValidationError("franchise_id is required for a lead")
    assigned_id = data.assigned_to_id
    auto_assigned = False
    target_role = await _resolve_target_role(db, data.requirements)
    if assigned_id is not None:
        await _validate_assignee(db, assigned_id, franchise_id)
    elif settings.LEAD_AUTO_ASSIGN:
        # A fired condition targets a specific role; with no condition the default
        # target is the sales executive. A sales-exec creator with no condition
        # keeps the lead; everyone else (HO exec, support, franchisee) hands it to
        # the least-loaded user of the target role in the franchise.
        if (
            target_role == _DEFAULT_TARGET_ROLE
            and actor.role == Role.SALES_EXECUTIVE.value
            and actor.franchise_id == franchise_id
        ):
            assigned_id = actor.id
        else:
            chosen = await _least_loaded_of_role(db, franchise_id, target_role)
            if chosen is not None:
                assigned_id = chosen.id
                auto_assigned = True
    lead = Lead(
        franchise_id=franchise_id,
        lead_number=await _next_lead_number(db, franchise_id),
        customer_name=data.customer_name,
        phone=data.phone,
        city=data.city,
        taluk=data.taluk,
        address=data.address,
        pincode=data.pincode,
        email=data.email,
        source=data.source.value if data.source else None,
        application_type=data.application_type.value if data.application_type else None,
        franchise_zone=data.franchise_zone,
        assigned_to_id=assigned_id,
        status=LeadStatus.NEW.value,
        next_follow_up=data.next_follow_up,
        inquiry_date=data.inquiry_date or datetime.now(timezone.utc),
        notes=data.notes,
        data={"target_role": target_role},
    )
    lead.requirements = await _build_requirement_items(db, data.requirements)
    db.add(lead)
    await db.flush()
    # A follow-up scheduled at creation becomes a real follow-up record so it
    # shows in the lead's follow-ups list (not just the denormalised next date).
    if data.next_follow_up is not None:
        db.add(
            LeadFollowup(
                lead_id=lead.id,
                due_on=data.next_follow_up,
                status=FollowupStatus.OPEN.value,
                created_by_id=actor.id,
            )
        )
    await audit_service.record(
        db,
        actor,
        "Created lead",
        "lead",
        lead.id,
        franchise_id=lead.franchise_id,
        summary=f"{lead.lead_number} — {lead.customer_name}",
    )
    await db.commit()
    await db.refresh(lead)
    # Notify the assignee only when it isn't the creator themselves (a sales exec
    # who kept their own lead already knows about it).
    if lead.assigned_to_id is not None and lead.assigned_to_id != actor.id:
        verb = "auto-assigned" if auto_assigned else "assigned"
        await emit_safe(
            event=Event.LEAD_ASSIGNED,
            context={
                "message": (
                    f"Lead {lead.lead_number} ({lead.customer_name}) was {verb} to you."
                ),
                "category": "sales",
                "data": {
                    "lead_id": str(lead.id),
                    "lead_number": lead.lead_number,
                    "auto_assigned": auto_assigned,
                },
            },
            audience=Audience(user_ids=[str(lead.assigned_to_id)]),
        )
    elif lead.assigned_to_id is None:
        await emit_safe(
            event=Event.LEAD_CREATED,
            context={
                "message": f"New lead {lead.lead_number} ({lead.customer_name}) needs an owner.",
                "category": "sales",
                "data": {"lead_id": str(lead.id), "lead_number": lead.lead_number},
            },
            audience=Audience(franchise_id=str(lead.franchise_id)),
        )
    return lead


async def update_lead(
    db: AsyncSession, actor: User, lead_id: uuid.UUID, data: LeadUpdate
) -> Lead:
    lead = await get_lead(db, actor, lead_id)
    fields = data.model_dump(exclude_unset=True)
    # requirements is a relationship, not a scalar — handle it separately.
    requirements_update = data.requirements if "requirements" in fields else None
    fields.pop("requirements", None)
    for field, value in fields.items():
        if field in ("source", "application_type") and value is not None:
            value = value.value if hasattr(value, "value") else value
        setattr(lead, field, value)
    if requirements_update is not None:
        lead.requirements = await _build_requirement_items(db, requirements_update)
        lead.data = {
            **(lead.data or {}),
            "target_role": await _resolve_target_role(db, requirements_update),
        }
    await audit_service.record(
        db, actor, "Updated lead", "lead", lead.id,
        franchise_id=lead.franchise_id,
        summary=", ".join(sorted(fields.keys())) or "requirements",
    )
    await db.commit()
    await db.refresh(lead)
    return lead


async def assign_lead(
    db: AsyncSession, actor: User, lead_id: uuid.UUID, assignee_id: uuid.UUID
) -> Lead:
    lead = await get_lead(db, actor, lead_id)
    await _validate_assignee(db, assignee_id, lead.franchise_id)
    lead.assigned_to_id = assignee_id
    assignee = await db.get(User, assignee_id)
    await audit_service.record(
        db,
        actor,
        "Assigned lead",
        "lead",
        lead.id,
        franchise_id=lead.franchise_id,
        summary=assignee.full_name if assignee else None,
    )
    await db.commit()
    await db.refresh(lead)
    await emit_safe(
        event=Event.LEAD_ASSIGNED,
        context={
            "message": f"Lead {lead.lead_number} ({lead.customer_name}) was assigned to you.",
            "category": "sales",
            "data": {"lead_id": str(lead.id), "lead_number": lead.lead_number},
        },
        audience=Audience(user_ids=[str(assignee_id)]),
    )
    return lead


async def _current_quotation(db: AsyncSession, lead_id: uuid.UUID):
    """The lead's live quotation revision (status + discount), or None."""
    from app.models.quotation import Quotation

    row = await db.execute(
        select(Quotation.status, Quotation.discount_total)
        .where(Quotation.lead_id == lead_id, Quotation.is_current.is_(True))
        .limit(1)
    )
    return row.first()


async def transition(
    db: AsyncSession, actor: User, lead_id: uuid.UUID, to: LeadStatus
) -> Lead:
    lead = await get_lead(db, actor, lead_id)
    current = LeadStatus(lead.status)
    if to not in _LEAD_TRANSITIONS.get(current, set()):
        raise ConflictError(f"Cannot move lead from '{current.value}' to '{to.value}'")
    # Both QUOTATION_SENT and WON require a real, approved quotation behind them,
    # and NEGOTIATION is only meaningful when that quotation carries a discount.
    # Stock is NOT checked here — that gate lives at convert-to-order.
    if to in (LeadStatus.QUOTATION_SENT, LeadStatus.NEGOTIATION, LeadStatus.WON):
        from app.models.quotation import QuotationStatus

        quote = await _current_quotation(db, lead.id)
        status = QuotationStatus(quote[0]) if quote else None
        approved = status in (QuotationStatus.APPROVED, QuotationStatus.SENT)
        if to == LeadStatus.QUOTATION_SENT and not approved:
            if quote is None:
                raise ConflictError(
                    "Generate a quotation for this lead before marking it "
                    "'quotation sent'."
                )
            raise ConflictError(
                f"This lead's quotation is {status.value} — it must be approved "
                "before the lead can be marked 'quotation sent'."
            )
        if to == LeadStatus.WON and not approved:
            raise ConflictError(
                "A lead can only be won once it has an approved quotation."
            )
        if to == LeadStatus.NEGOTIATION:
            discount = Decimal(quote[1] or 0) if quote else Decimal("0")
            if discount <= 0:
                raise ConflictError(
                    "Negotiation only applies when the quotation includes a "
                    "discount. Amend the quotation with a discount first, or "
                    "move the lead straight to won."
                )
    lead.status = to.value
    await audit_service.record(
        db,
        actor,
        "Changed lead status",
        "lead",
        lead.id,
        franchise_id=lead.franchise_id,
        status_from=current.value,
        status_to=to.value,
    )
    await db.commit()
    await db.refresh(lead)
    # Notify on the terminal outcomes only (WON/LOST); intermediate funnel moves are noise.
    if to in (LeadStatus.WON, LeadStatus.LOST):
        assignee = [str(lead.assigned_to_id)] if lead.assigned_to_id else []
        won = to == LeadStatus.WON
        await emit_safe(
            event=Event.LEAD_WON if won else Event.LEAD_LOST,
            context={
                "message": (
                    f"Lead {lead.lead_number} ({lead.customer_name}) was "
                    f"{'won' if won else 'marked lost'}."
                ),
                "category": "sales",
                "data": {"lead_id": str(lead.id), "lead_number": lead.lead_number},
            },
            audience=Audience(
                user_ids=assignee,
                franchise_id=str(lead.franchise_id),
            ),
        )
    return lead


def lead_full_address(lead: Lead) -> str | None:
    """The lead's complete postal address — "address, taluk, city - pincode" —
    skipping empty parts. Used as the customer's site/billing address."""
    head = ", ".join(p for p in (lead.address, lead.taluk, lead.city) if p)
    if lead.pincode:
        head = f"{head} - {lead.pincode}" if head else lead.pincode
    return head[:500] or None  # customer address columns are String(500)


async def convert_to_customer(
    db: AsyncSession,
    actor: User,
    lead_id: uuid.UUID,
    *,
    billing_address: str | None = None,
) -> Customer:
    """Mark the lead Won and create a Customer from it (idempotent). On an existing
    customer, a provided billing_address is filled in if not already set."""
    lead = await get_lead(db, actor, lead_id)
    was_won = LeadStatus(lead.status) == LeadStatus.WON
    site = lead_full_address(lead)
    # The address captured on the lead is the default billing address, so the
    # salesperson never re-types it at convert (an explicit one still wins).
    billing = billing_address or site
    if lead.converted_customer_id is not None:
        customer = await db.get(Customer, lead.converted_customer_id)
        if customer is not None:
            changed = False
            for field, value in (
                ("billing_address", billing),
                ("site_address", site),
                ("email", lead.email),
            ):
                if value and not getattr(customer, field):
                    setattr(customer, field, value)
                    changed = True
            if changed:
                await db.commit()
                await db.refresh(customer)
            return customer

    customer = Customer(
        franchise_id=lead.franchise_id,
        code=await code_service.next_for(db, "customer", franchise_id=lead.franchise_id),
        name=lead.customer_name,
        phone=lead.phone,
        email=lead.email,
        site_address=site,
        billing_address=billing,
        notes=lead.notes,
    )
    db.add(customer)
    await db.flush()

    lead.converted_customer_id = customer.id
    if LeadStatus(lead.status) != LeadStatus.WON:
        lead.status = LeadStatus.WON.value
    await audit_service.record(
        db,
        actor,
        "Marked won & converted to customer",
        "lead",
        lead.id,
        franchise_id=lead.franchise_id,
        summary=customer.name,
    )
    await db.commit()
    await db.refresh(customer)
    # Fire lead.won only if THIS call flipped a not-yet-won lead — so the two WON
    # paths (transition→WON, then convert) never double-notify.
    if not was_won:
        await emit_safe(
            event=Event.LEAD_WON,
            context={
                "message": (
                    f"Lead {lead.lead_number} ({lead.customer_name}) was won "
                    "and converted to a customer."
                ),
                "category": "sales",
                "data": {
                    "lead_id": str(lead.id),
                    "lead_number": lead.lead_number,
                    "customer_id": str(customer.id),
                },
            },
            audience=Audience(franchise_id=str(lead.franchise_id)),
        )
    return customer


async def convert_and_fulfil(
    db: AsyncSession,
    actor: User,
    lead_id: uuid.UUID,
    quotation_id: uuid.UUID,
    order_type,
    *,
    billing_address: str | None = None,
    delivery_address: str | None = None,
):
    """Convert an accepted lead: create the Customer and the Order (from the accepted
    approved quote). The GST invoice is NOT generated here — the order's serial
    numbers must be captured first (see order_service.set_serials), then the invoice
    is generated. Returns (customer, order, None)."""
    from app.models.quotation import Quotation, QuotationStatus
    from app.services import order_service

    lead = await get_lead(db, actor, lead_id)
    quote = await db.get(Quotation, quotation_id)
    if quote is None:
        raise NotFoundError("Quotation not found")
    assert_can_access(quote.franchise_id, actor)
    if quote.lead_id != lead.id:
        raise ConflictError("That quotation does not belong to this lead")
    if not quote.is_current:
        raise ConflictError("Only the current quotation revision can be converted")
    if QuotationStatus(quote.status) not in (QuotationStatus.APPROVED, QuotationStatus.SENT):
        raise ConflictError("Only an approved (or sent) quotation can be converted")

    customer = await convert_to_customer(
        db, actor, lead_id, billing_address=billing_address
    )  # idempotent; sets WON + link
    order = await order_service.create_from_quote(
        db, actor, quotation_id, order_type, delivery_address=delivery_address
    )
    return customer, order, None


async def _validate_assignee(
    db: AsyncSession, user_id: uuid.UUID, franchise_id: uuid.UUID
) -> None:
    user = await db.get(User, user_id)
    if not user:
        raise ValidationError("Assignee not found")
    # Franchise-scoped assignees must belong to the lead's franchise; HO users
    # (franchise_id is NULL) may be assigned across franchises.
    if user.franchise_id is not None and user.franchise_id != franchise_id:
        raise ValidationError("Assignee must belong to the lead's franchise")
