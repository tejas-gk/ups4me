from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.permissions import Perm
from app.db.session import get_db
from app.deps.auth import require_perm
from app.models.user import User
from app.schemas.common import Message, Page
from app.schemas.user import UserCreate, UserOut, UserUpdate
from app.services import user_service

router = APIRouter(prefix="/users", tags=["users"])


@router.get("", response_model=Page[UserOut])
async def list_users(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    search: str | None = None,
    role: str | None = None,
    franchise_id: uuid.UUID | None = None,
    is_active: bool | None = None,
    actor: User = Depends(require_perm(Perm.USER_READ)),
    db: AsyncSession = Depends(get_db),
):
    items, total = await user_service.list_users(
        db,
        actor,
        page=page,
        page_size=page_size,
        search=search,
        role=role,
        franchise_id=franchise_id,
        is_active=is_active,
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=UserOut, status_code=201)
async def create_user(
    body: UserCreate,
    actor: User = Depends(require_perm(Perm.USER_CREATE)),
    db: AsyncSession = Depends(get_db),
):
    return await user_service.create_user(db, body, actor)


@router.get("/{user_id}", response_model=UserOut)
async def get_user(
    user_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.USER_READ)),
    db: AsyncSession = Depends(get_db),
):
    return await user_service.get_user(db, actor, user_id)


@router.patch("/{user_id}", response_model=UserOut)
async def update_user(
    user_id: uuid.UUID,
    body: UserUpdate,
    actor: User = Depends(require_perm(Perm.USER_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    return await user_service.update_user(db, actor, user_id, body)


@router.post("/{user_id}/deactivate", response_model=UserOut)
async def deactivate_user(
    user_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.USER_DEACTIVATE)),
    db: AsyncSession = Depends(get_db),
):
    return await user_service.deactivate_user(db, actor, user_id)


@router.delete("/{user_id}", response_model=Message)
async def delete_user(
    user_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.USER_DELETE)),
    db: AsyncSession = Depends(get_db),
):
    await user_service.delete_user(db, actor, user_id)
    return Message(message="User deleted")


@router.post("/{user_id}/resend-verification", response_model=Message)
async def resend_verification(
    user_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.USER_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    await user_service.resend_verification(db, actor, user_id)
    return Message(message="Activation email sent")


@router.post("/{user_id}/revoke-sessions", response_model=Message)
async def revoke_sessions(
    user_id: uuid.UUID,
    actor: User = Depends(require_perm(Perm.USER_UPDATE)),
    db: AsyncSession = Depends(get_db),
):
    await user_service.revoke_sessions(db, actor, user_id)
    return Message(message="Sessions revoked")
