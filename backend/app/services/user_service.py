"""User management (admin): create / list / update / deactivate / delete / resend."""

from __future__ import annotations

import uuid

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ConflictError, ForbiddenError, NotFoundError
from app.core.permissions import (
    Role,
    can_manage_role,
    is_delegated_user_manager,
    manageable_roles,
)
from app.core.security import hash_password
from app.deps.scoping import scope_query
from app.models.user import User
from app.schemas.user import UserCreate, UserUpdate
from app.services import auth_service, token_store
from app.services.notification.events import Audience, Event, emit


def _assert_manageable(actor: User, target_role: Role | str, *, verb: str) -> None:
    """Delegated user management: an actor may only touch the roles in their slice
    (admin: every role). This is what stops a service manager from editing a
    franchise manager, or anyone from escalating an account past their own reach."""
    if not can_manage_role(actor.role, target_role):
        label = Role(target_role).value.replace("_", " ")
        raise ForbiddenError(f"You are not allowed to {verb} a {label} account")


def _resolve_franchise(actor: User, requested: uuid.UUID | None) -> uuid.UUID | None:
    """Server-authoritative franchise for a provisioned account. A franchise-bound
    manager is LOCKED to their own franchise and can never staff another branch."""
    if actor.franchise_id is None:
        return requested
    if requested is not None and requested != actor.franchise_id:
        raise ForbiddenError("You can only manage users within your own franchise")
    return actor.franchise_id


async def create_user(db: AsyncSession, data: UserCreate, actor: User) -> User:
    _assert_manageable(actor, data.role, verb="create")
    franchise_id = _resolve_franchise(actor, data.franchise_id)

    existing = await auth_service.get_user_by_email(db, data.email)
    if existing:
        raise ConflictError("A user with this email already exists")

    has_password = bool(data.password)
    user = User(
        email=data.email.lower(),
        full_name=data.full_name,
        phone=data.phone,
        role=data.role.value,
        franchise_id=franchise_id,
        password_hash=hash_password(data.password) if has_password else None,
        is_verified=has_password,  # admin-set password => trusted, no email verify needed
        is_active=True,
        created_by_id=actor.id,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)

    # Always send an activation email (verify link, or set-password link if no password).
    await auth_service.send_account_email(db, user)

    # Notify admins that a user was created.
    await emit(
        event=Event.USER_CREATED,
        context={
            "message": f"{user.full_name} ({user.role}) was added to {user.email}.",
            "category": "system",
            "data": {"user_id": str(user.id)},
        },
        audience=Audience(),
    )
    return user


async def list_users(
    db: AsyncSession,
    actor: User,
    *,
    page: int = 1,
    page_size: int = 20,
    search: str | None = None,
    role: str | None = None,
    franchise_id: uuid.UUID | None = None,
    is_active: bool | None = None,
) -> tuple[list[User], int]:
    stmt = select(User)
    stmt = scope_query(stmt, User, actor, franchise_filter=franchise_id)
    if search:
        like = f"%{search}%"
        stmt = stmt.where(or_(User.full_name.ilike(like), User.email.ilike(like)))
    if is_delegated_user_manager(actor.role):
        # Their user admin shows only the team they can actually manage.
        stmt = stmt.where(
            User.role.in_([r.value for r in manageable_roles(actor.role)])
        )
    if role:
        stmt = stmt.where(User.role == role)
    if is_active is not None:
        stmt = stmt.where(User.is_active.is_(is_active))

    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    stmt = stmt.order_by(User.created_at.desc()).limit(page_size).offset((page - 1) * page_size)
    items = list(await db.scalars(stmt))
    return items, int(total or 0)


async def get_user(db: AsyncSession, actor: User, user_id: uuid.UUID) -> User:
    user = await db.get(User, user_id)
    if not user:
        raise NotFoundError("User not found")
    from app.deps.scoping import assert_can_access

    assert_can_access(user.franchise_id, actor)
    # A delegated manager cannot even see accounts outside their slice (404, not 403,
    # so another team's account existence isn't leaked).
    if is_delegated_user_manager(actor.role) and not can_manage_role(actor.role, user.role):
        raise NotFoundError("User not found")
    return user


async def update_user(
    db: AsyncSession, actor: User, user_id: uuid.UUID, data: UserUpdate
) -> User:
    user = await get_user(db, actor, user_id)
    payload = data.model_dump(exclude_unset=True)

    # Must be allowed to touch the account as it stands...
    _assert_manageable(actor, user.role, verb="edit")
    new_role = Role(payload["role"]) if "role" in payload else Role(user.role)
    # ...and to grant whatever role it is being moved to (blocks escalation).
    if new_role != Role(user.role):
        _assert_manageable(actor, new_role, verb="assign")
    if "franchise_id" in payload:
        payload["franchise_id"] = _resolve_franchise(actor, payload["franchise_id"])

    for field, value in payload.items():
        setattr(user, field, value.value if hasattr(value, "value") else value)
    await db.commit()
    await db.refresh(user)
    return user


async def deactivate_user(db: AsyncSession, actor: User, user_id: uuid.UUID) -> User:
    user = await get_user(db, actor, user_id)
    _assert_manageable(actor, user.role, verb="deactivate")
    if user.id == actor.id:
        raise ForbiddenError("You cannot deactivate your own account")
    user.is_active = False
    await db.commit()
    await token_store.revoke_all_sessions(str(user.id))
    await db.refresh(user)
    return user


async def delete_user(db: AsyncSession, actor: User, user_id: uuid.UUID) -> None:
    user = await get_user(db, actor, user_id)
    _assert_manageable(actor, user.role, verb="delete")
    if user.id == actor.id:
        raise ForbiddenError("You cannot delete your own account")
    await db.delete(user)
    await db.commit()
    await token_store.revoke_all_sessions(str(user.id))


async def resend_verification(db: AsyncSession, actor: User, user_id: uuid.UUID) -> None:
    user = await get_user(db, actor, user_id)
    _assert_manageable(actor, user.role, verb="manage")
    await auth_service.send_account_email(db, user)


async def revoke_sessions(db: AsyncSession, actor: User, user_id: uuid.UUID) -> None:
    user = await get_user(db, actor, user_id)
    _assert_manageable(actor, user.role, verb="manage")
    await token_store.revoke_all_sessions(str(user.id))
