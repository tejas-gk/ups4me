"""Self-service profile + account settings."""

from __future__ import annotations

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import AuthError, ConflictError, ForbiddenError, ValidationError
from app.core.permissions import is_ho_role
from app.core.security import hash_password, verify_password
from app.models.franchise import Franchise
from app.models.user import User
from app.schemas.profile import ChangeEmailRequest, ChangePasswordRequest, ProfileUpdate
from app.services import auth_service, token_store


async def update_profile(db: AsyncSession, user: User, data: ProfileUpdate) -> User:
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(user, field, value)
    await db.commit()
    await db.refresh(user)
    return user


async def set_franchise_scope(
    db: AsyncSession, user: User, franchise_ids: list[uuid.UUID]
) -> list[uuid.UUID]:
    """Persist the HO Executive's active franchise selection (empty = all)."""
    if not is_ho_role(user.role):
        raise ForbiddenError("Only head-office roles can set a franchise scope")
    ids = list(dict.fromkeys(franchise_ids))  # de-dupe, preserve order
    if ids:
        found = set(
            await db.scalars(select(Franchise.id).where(Franchise.id.in_(ids)))
        )
        missing = [i for i in ids if i not in found]
        if missing:
            raise ValidationError("One or more selected franchises do not exist")
    user.active_franchise_ids = [str(i) for i in ids]
    await db.commit()
    await db.refresh(user)
    return ids


async def change_password(
    db: AsyncSession, user: User, data: ChangePasswordRequest
) -> None:
    if not verify_password(data.current_password, user.password_hash):
        raise AuthError("Current password is incorrect", code="wrong_password")
    user.password_hash = hash_password(data.new_password)
    await db.commit()
    # Revoke other sessions for safety (current client will refresh).
    await token_store.revoke_all_sessions(str(user.id))


async def change_email(db: AsyncSession, user: User, data: ChangeEmailRequest) -> None:
    """Change email and re-trigger verification (uniform response on conflict)."""
    if not verify_password(data.current_password, user.password_hash):
        raise AuthError("Current password is incorrect", code="wrong_password")
    existing = await auth_service.get_user_by_email(db, data.new_email)
    if existing and existing.id != user.id:
        raise ConflictError("Email is already in use")
    user.email = data.new_email.lower()
    user.is_verified = False
    await db.commit()
    await db.refresh(user)
    await auth_service.send_verification_email(db, user)
