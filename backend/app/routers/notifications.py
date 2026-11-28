from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.deps.auth import get_current_user
from app.models.user import User
from app.schemas.common import Message, Page
from app.schemas.notification import NotificationOut, UnreadCount
from app.services.notification import config_service

router = APIRouter(prefix="/notifications", tags=["notifications"])


@router.get("", response_model=Page[NotificationOut])
async def list_notifications(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    items, total = await config_service.list_inapp(
        db, user.id, page=page, page_size=page_size
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.get("/unread-count", response_model=UnreadCount)
async def unread_count(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    return UnreadCount(count=await config_service.unread_count(db, user.id))


@router.post("/{notif_id}/read", response_model=Message)
async def mark_read(
    notif_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await config_service.mark_read(db, user.id, notif_id)
    return Message(message="Marked read")


@router.post("/read-all", response_model=Message)
async def mark_all_read(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    await config_service.mark_all_read(db, user.id)
    return Message(message="All marked read")
