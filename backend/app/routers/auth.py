from __future__ import annotations

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.db.session import get_db
from app.deps.auth import get_current_user
from app.models.user import User
from app.schemas.auth import (
    ForgotPasswordRequest,
    LoginRequest,
    LogoutRequest,
    RefreshRequest,
    ResetPasswordRequest,
    SetPasswordRequest,
    TokenPair,
    VerifyEmailRequest,
)
from app.schemas.common import Message
from app.schemas.user import UserOut
from app.services import auth_service
from app.services.rate_limit import client_ip, enforce

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/login", response_model=TokenPair)
async def login(body: LoginRequest, request: Request, db: AsyncSession = Depends(get_db)):
    ip = client_ip(request)
    await enforce(
        f"login:{ip}:{body.email.lower()}",
        limit=settings.LOGIN_RATE_LIMIT,
        window=settings.LOGIN_RATE_WINDOW,
    )
    user = await auth_service.authenticate(db, body.email, body.password)
    return await auth_service.issue_token_pair(user)


@router.post("/refresh", response_model=TokenPair)
async def refresh(body: RefreshRequest, db: AsyncSession = Depends(get_db)):
    return await auth_service.rotate_refresh(db, body.refresh_token)


@router.post("/logout", response_model=Message)
async def logout(body: LogoutRequest):
    await auth_service.logout(body.refresh_token)
    return Message(message="Logged out")


@router.post("/verify-email", response_model=Message)
async def verify_email(body: VerifyEmailRequest, db: AsyncSession = Depends(get_db)):
    await auth_service.verify_email_token(db, body.token)
    return Message(message="Email verified. You can now log in.")


@router.post("/set-password", response_model=TokenPair)
async def set_password(body: SetPasswordRequest, db: AsyncSession = Depends(get_db)):
    user = await auth_service.set_password_with_token(db, body.token, body.new_password)
    # Log the user straight in after first-time password setup.
    return await auth_service.issue_token_pair(user)


@router.post("/forgot-password", response_model=Message)
async def forgot_password(
    body: ForgotPasswordRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
):
    await enforce(f"forgot:{client_ip(request)}:{body.email.lower()}", limit=5, window=3600)
    await auth_service.forgot_password(db, body.email)
    return Message(message="If that email exists, a reset link has been sent.")


@router.post("/reset-password", response_model=Message)
async def reset_password(body: ResetPasswordRequest, db: AsyncSession = Depends(get_db)):
    await auth_service.reset_password(db, body.token, body.new_password)
    return Message(message="Password reset. You can now log in.")


@router.get("/me", response_model=UserOut)
async def me(user: User = Depends(get_current_user)):
    return user
