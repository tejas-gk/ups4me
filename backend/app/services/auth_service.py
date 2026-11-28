"""Authentication flows: login, token issue/rotation, email verification,
set-password-on-first-login, forgot/reset password, logout."""

from __future__ import annotations

import uuid
from datetime import UTC, datetime

import jwt
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import AuthError
from app.core.logging import get_logger
from app.core.security import (
    TOKEN_TYPE_REFRESH,
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    needs_rehash,
    verify_password,
)
from app.models.user import User
from app.services import email_templates, token_store
from app.worker.queue import enqueue

log = get_logger(__name__)


# ---------------------------------------------------------------- lookups ---
async def get_user_by_email(db: AsyncSession, email: str) -> User | None:
    return await db.scalar(select(User).where(func.lower(User.email) == email.lower()))


async def get_user_by_id(db: AsyncSession, user_id: str) -> User | None:
    return await db.get(User, uuid.UUID(str(user_id)))


# ------------------------------------------------------------------ tokens ---
async def issue_token_pair(user: User) -> dict:
    family_id = uuid.uuid4().hex
    return await _issue(user, family_id)


async def _issue(user: User, family_id: str) -> dict:
    access, _ = create_access_token(
        user_id=str(user.id), role=user.role, franchise_id=user.franchise_id_str
    )
    refresh, jti = create_refresh_token(user_id=str(user.id), family_id=family_id)
    await token_store.store_refresh(str(user.id), jti, family_id)
    return {
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "bearer",
        "expires_in": settings.ACCESS_TOKEN_TTL,
    }


async def rotate_refresh(db: AsyncSession, refresh_token: str) -> dict:
    try:
        payload = decode_token(refresh_token)
    except jwt.PyJWTError as exc:
        raise AuthError("Invalid refresh token") from exc
    if payload.get("type") != TOKEN_TYPE_REFRESH:
        raise AuthError("Invalid token type")

    user_id = payload["sub"]
    jti = payload["jti"]
    family = payload.get("family", "")

    if not await token_store.refresh_exists(user_id, jti):
        # Validly signed but not in store -> reuse of a rotated token = theft.
        await token_store.revoke_family(user_id, family)
        await token_store.revoke_access_tokens(user_id)
        raise AuthError("Refresh token reuse detected; sessions revoked")

    await token_store.revoke_refresh(user_id, jti)
    user = await get_user_by_id(db, user_id)
    if not user or not user.is_active:
        raise AuthError("User not found or inactive")
    return await _issue(user, family)


async def logout(refresh_token: str) -> None:
    try:
        payload = decode_token(refresh_token)
        await token_store.revoke_refresh(payload["sub"], payload["jti"])
        await token_store.revoke_access_tokens(payload["sub"])
    except jwt.PyJWTError:
        return  # already invalid; nothing to do


# ------------------------------------------------------------------ login ---
async def authenticate(db: AsyncSession, email: str, password: str) -> User:
    user = await get_user_by_email(db, email)
    # Uniform error to avoid user enumeration.
    generic = AuthError("Invalid email or password")
    if not user or not user.is_active:
        raise generic
    if not user.password_hash:
        raise AuthError(
            "Account has no password set. Please complete the set-password link "
            "sent to your email.",
            code="password_not_set",
        )
    if not verify_password(password, user.password_hash):
        raise generic
    if not user.is_verified:
        raise AuthError(
            "Email not verified. Please check your inbox for the verification link.",
            code="email_not_verified",
        )
    if needs_rehash(user.password_hash):
        user.password_hash = hash_password(password)
    user.last_login_at = datetime.now(UTC)
    await db.commit()
    return user


# -------------------------------------------------- account activation email ---
def _link(path: str, token: str) -> str:
    return f"{settings.frontend_url}{path}?token={token}"


async def send_account_setup_email(db: AsyncSession, user: User) -> None:
    """No password set: one link both verifies and sets the password."""
    token = await token_store.create_one_time_token(token_store.PURPOSE_SETPW, str(user.id))
    url = _link(settings.FRONTEND_SETPW_PATH, token)
    subject, body = email_templates.set_password_email(user.full_name, url)
    await enqueue("send_email_task", to=user.email, subject=subject, html_body=body)


async def send_verification_email(db: AsyncSession, user: User) -> None:
    """Password already set: link just verifies the email."""
    token = await token_store.create_one_time_token(token_store.PURPOSE_VERIFY, str(user.id))
    url = _link(settings.FRONTEND_VERIFY_PATH, token)
    subject, body = email_templates.verify_email(user.full_name, url)
    await enqueue("send_email_task", to=user.email, subject=subject, html_body=body)


async def send_account_email(db: AsyncSession, user: User) -> None:
    """Dispatch the right activation email based on whether a password exists."""
    if user.password_hash:
        await send_verification_email(db, user)
    else:
        await send_account_setup_email(db, user)


# --------------------------------------------------------------- verify ---
async def verify_email_token(db: AsyncSession, token: str) -> User:
    user_id = await token_store.consume_one_time_token(token_store.PURPOSE_VERIFY, token)
    if not user_id:
        raise AuthError("Verification link is invalid or expired", code="invalid_token")
    user = await get_user_by_id(db, user_id)
    if not user:
        raise AuthError("User not found")
    user.is_verified = True
    await db.commit()
    return user


async def set_password_with_token(db: AsyncSession, token: str, new_password: str) -> User:
    """Consume a set-password token: sets password AND verifies the account."""
    user_id = await token_store.consume_one_time_token(token_store.PURPOSE_SETPW, token)
    if not user_id:
        raise AuthError("Link is invalid or expired", code="invalid_token")
    user = await get_user_by_id(db, user_id)
    if not user:
        raise AuthError("User not found")
    user.password_hash = hash_password(new_password)
    user.is_verified = True
    await db.commit()
    await token_store.revoke_all_sessions(str(user.id))
    await token_store.revoke_access_tokens(str(user.id))
    return user


# ----------------------------------------------------- forgot / reset ---
async def forgot_password(db: AsyncSession, email: str) -> None:
    """Always succeeds silently (no user enumeration)."""
    user = await get_user_by_email(db, email)
    if not user or not user.is_active or not user.password_hash:
        return
    token = await token_store.create_one_time_token(token_store.PURPOSE_RESET, str(user.id))
    url = _link(settings.FRONTEND_RESET_PATH, token)
    subject, body = email_templates.reset_password_email(user.full_name, url)
    await enqueue("send_email_task", to=user.email, subject=subject, html_body=body)


async def reset_password(db: AsyncSession, token: str, new_password: str) -> User:
    user_id = await token_store.consume_one_time_token(token_store.PURPOSE_RESET, token)
    if not user_id:
        raise AuthError("Reset link is invalid or expired", code="invalid_token")
    user = await get_user_by_id(db, user_id)
    if not user:
        raise AuthError("User not found")
    user.password_hash = hash_password(new_password)
    user.is_verified = True
    await db.commit()
    await token_store.revoke_all_sessions(str(user.id))  # log out other sessions
    await token_store.revoke_access_tokens(str(user.id))
    return user
