"""Password hashing (argon2id) and JWT encode/decode helpers."""

from __future__ import annotations

import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError

from app.core.config import settings

_ph = PasswordHasher()

TOKEN_TYPE_ACCESS = "access"
TOKEN_TYPE_REFRESH = "refresh"


def hash_password(password: str) -> str:
    return _ph.hash(password)


def verify_password(password: str, password_hash: str | None) -> bool:
    if not password_hash:
        return False
    try:
        return _ph.verify(password_hash, password)
    except (VerifyMismatchError, InvalidHashError, Exception):
        return False


def needs_rehash(password_hash: str) -> bool:
    try:
        return _ph.check_needs_rehash(password_hash)
    except Exception:
        return False


def _now() -> datetime:
    return datetime.now(UTC)


def _encode(payload: dict[str, Any]) -> str:
    return jwt.encode(payload, settings.SECRET_KEY, algorithm=settings.JWT_ALG)


def create_access_token(
    *, user_id: str, role: str, franchise_id: str | None
) -> tuple[str, str]:
    """Return (token, jti)."""
    jti = uuid.uuid4().hex
    now = _now()
    payload = {
        "sub": str(user_id),
        "role": role,
        "franchise_id": str(franchise_id) if franchise_id else None,
        "type": TOKEN_TYPE_ACCESS,
        "jti": jti,
        "iat": now.timestamp(),
        "exp": int((now + timedelta(seconds=settings.ACCESS_TOKEN_TTL)).timestamp()),
    }
    return _encode(payload), jti


def create_refresh_token(*, user_id: str, family_id: str) -> tuple[str, str]:
    """Return (token, jti). ``family_id`` groups a rotation chain for reuse detection."""
    jti = uuid.uuid4().hex
    now = _now()
    payload = {
        "sub": str(user_id),
        "type": TOKEN_TYPE_REFRESH,
        "jti": jti,
        "family": family_id,
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(seconds=settings.REFRESH_TOKEN_TTL)).timestamp()),
    }
    return _encode(payload), jti


def decode_token(token: str) -> dict[str, Any]:
    """Decode & verify a JWT. Raises jwt exceptions on failure."""
    return jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.JWT_ALG])
