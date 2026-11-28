from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ForbiddenError, NotFoundError
from app.core.permissions import Perm, has_permission
from app.db.session import get_db
from app.deps.auth import get_current_user
from app.models.user import User
from app.schemas.audit import AuditEntryOut
from app.services import (
    audit_service,
    customer_service,
    installation_service,
    lead_service,
    order_service,
    quotation_service,
    service_request_service,
)

router = APIRouter(prefix="/audit", tags=["audit"])

# resource_type → (read permission, access-checked getter). The permission mirrors the
# gate on the entity's own router (e.g. a service manager has no lead:read), and the
# getter mirrors its row-level visibility (e.g. a service manager / technician cannot
# read another's order / service). Both must pass before the timeline is returned.
_ACCESS_GUARDS = {
    "order": (Perm.ORDER_READ, order_service.get_order),
    "quotation": (Perm.QUOTE_READ, quotation_service.get_quotation),
    "lead": (Perm.LEAD_READ, lead_service.get_lead),
    "customer": (Perm.CUSTOMER_READ, customer_service.get_customer),
    "installation": (Perm.INSTALL_READ, installation_service.get_job),
    "service": (Perm.SERVICE_READ, service_request_service.get_request),
}


@router.get("", response_model=list[AuditEntryOut])
async def list_audit(
    resource_type: str = Query(..., description="order|quotation|lead|customer|installation|service"),
    resource_id: uuid.UUID = Query(...),
    actor: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    guard = _ACCESS_GUARDS.get(resource_type)
    if guard is None:
        raise NotFoundError("Unknown resource type")
    perm, getter = guard
    # Same read permission as the entity's own endpoint...
    if not has_permission(actor.role, perm):
        raise ForbiddenError()
    # ...plus its row-level visibility (raises 404/403 otherwise).
    await getter(db, actor, resource_id)
    entries = await audit_service.list_for(db, actor, resource_type, resource_id)
    return [AuditEntryOut.from_model(e) for e in entries]
