from __future__ import annotations

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.deps.auth import get_current_user
from app.models.user import User
from app.schemas.common import Message
from app.schemas.profile import (
    ChangeEmailRequest,
    ChangePasswordRequest,
    FranchiseScopeIn,
    FranchiseScopeOut,
    ProfileUpdate,
)
from app.schemas.user import UserOut
from app.services import profile_service

router = APIRouter(prefix="/profile", tags=["profile"])


@router.get("", response_model=UserOut)
async def get_profile(user: User = Depends(get_current_user)):
    return user


@router.get("/franchise-scope", response_model=FranchiseScopeOut)
async def get_franchise_scope(user: User = Depends(get_current_user)):
    """The HO Executive's persisted franchise selection (empty = all franchises)."""
    return FranchiseScopeOut(franchise_ids=list(user.active_franchise_ids or []))


@router.put("/franchise-scope", response_model=FranchiseScopeOut)
async def set_franchise_scope(
    body: FranchiseScopeIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ids = await profile_service.set_franchise_scope(db, user, body.franchise_ids)
    return FranchiseScopeOut(franchise_ids=ids)


@router.patch("", response_model=UserOut)
async def update_profile(
    body: ProfileUpdate,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    return await profile_service.update_profile(db, user, body)


@router.post("/change-password", response_model=Message)
async def change_password(
    body: ChangePasswordRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await profile_service.change_password(db, user, body)
    return Message(message="Password changed. Other sessions were signed out.")


@router.post("/change-email", response_model=Message)
async def change_email(
    body: ChangeEmailRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await profile_service.change_email(db, user, body)
    return Message(message="Email updated. Please verify your new address.")
