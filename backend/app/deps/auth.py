"""Auth dependencies: current-user resolution and RBAC guards."""

from __future__ import annotations

from collections.abc import Awaitable, Callable

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import AuthError, ForbiddenError
from app.core.permissions import Perm, Role, has_permission
from app.core.security import TOKEN_TYPE_ACCESS, decode_token
from app.db.session import get_db
from app.models.user import User
from app.services import token_store

_bearer = HTTPBearer(auto_error=False)


async def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: AsyncSession = Depends(get_db),
) -> User:
    if creds is None:
        raise AuthError("Missing bearer token")
    try:
        payload = decode_token(creds.credentials)
    except jwt.PyJWTError as exc:
        raise AuthError("Invalid or expired token") from exc
    if payload.get("type") != TOKEN_TYPE_ACCESS:
        raise AuthError("Invalid token type")
    if await token_store.access_token_revoked(payload["sub"], payload.get("iat", 0)):
        raise AuthError("Session has been revoked")

    user = await db.get(User, payload["sub"])
    if not user or not user.is_active:
        raise AuthError("User not found or inactive")
    return user


def require_roles(*roles: Role) -> Callable[..., Awaitable[User]]:
    allowed = {Role(r) for r in roles}

    async def _dep(user: User = Depends(get_current_user)) -> User:
        if Role(user.role) not in allowed:
            raise ForbiddenError()
        return user

    return _dep


def require_perm(perm: Perm) -> Callable[..., Awaitable[User]]:
    async def _dep(user: User = Depends(get_current_user)) -> User:
        if not has_permission(user.role, perm):
            raise ForbiddenError()
        return user

    return _dep


def require_any_perm(*perms: Perm) -> Callable[..., Awaitable[User]]:
    """Pass if the user holds ANY of the given permissions (finer-grained gating is
    left to the service, e.g. delivery is open to ORDER_MANAGE or ORDER_DELIVER, then
    a logistics executive is narrowed to their assigned order in the service)."""

    async def _dep(user: User = Depends(get_current_user)) -> User:
        if not any(has_permission(user.role, p) for p in perms):
            raise ForbiddenError()
        return user

    return _dep
