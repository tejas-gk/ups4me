"""Redis-backed storage for refresh-token sessions and one-time tokens.

- Refresh sessions: ``refresh:{user_id}:{jti}`` -> family_id, TTL = refresh TTL.
  Rotation deletes the old jti and writes a new one; presenting a validly-signed
  jti that is absent means reuse -> the whole family is revoked (theft response).
- One-time tokens (verify / setpw / reset): ``ot:{purpose}:{token_hash}`` ->
  user_id, TTL per purpose, single-use (deleted on consume). The token itself is
  opaque and only its SHA-256 hash is stored.
"""

from __future__ import annotations

import hashlib
import secrets
import time

from app.core.config import settings
from app.db.redis import get_redis

# --- One-time token purposes ---
PURPOSE_VERIFY = "verify"
PURPOSE_SETPW = "setpw"
PURPOSE_RESET = "reset"

_PURPOSE_TTL = {
    PURPOSE_VERIFY: settings.VERIFY_TOKEN_TTL,
    PURPOSE_SETPW: settings.SETPW_TOKEN_TTL,
    PURPOSE_RESET: settings.RESET_TOKEN_TTL,
}


def _hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


# ---------------------------------------------------------------- refresh ---
def _refresh_key(user_id: str, jti: str) -> str:
    return f"refresh:{user_id}:{jti}"


async def store_refresh(user_id: str, jti: str, family_id: str) -> None:
    r = get_redis()
    await r.set(_refresh_key(user_id, jti), family_id, ex=settings.REFRESH_TOKEN_TTL)


async def refresh_exists(user_id: str, jti: str) -> bool:
    return await get_redis().exists(_refresh_key(user_id, jti)) == 1


async def revoke_refresh(user_id: str, jti: str) -> None:
    await get_redis().delete(_refresh_key(user_id, jti))


async def revoke_family(user_id: str, family_id: str) -> None:
    """Delete every refresh session for a user belonging to ``family_id``."""
    r = get_redis()
    pattern = f"refresh:{user_id}:*"
    async for key in r.scan_iter(match=pattern):
        if await r.get(key) == family_id:
            await r.delete(key)


async def revoke_all_sessions(user_id: str) -> None:
    r = get_redis()
    async for key in r.scan_iter(match=f"refresh:{user_id}:*"):
        await r.delete(key)


def _revocation_key(user_id: str) -> str:
    return f"auth:revoked:{user_id}"


async def revoke_access_tokens(user_id: str) -> None:
    await get_redis().set(
        _revocation_key(user_id), time.time(), ex=settings.ACCESS_TOKEN_TTL
    )


async def access_token_revoked(user_id: str, issued_at: float) -> bool:
    revoked_at = await get_redis().get(_revocation_key(user_id))
    return revoked_at is not None and float(revoked_at) > float(issued_at)


# ------------------------------------------------------------- one-time ---
def _ot_key(purpose: str, token_hash: str) -> str:
    return f"ot:{purpose}:{token_hash}"


async def create_one_time_token(purpose: str, user_id: str) -> str:
    """Create an opaque single-use token, store its hash, return the raw token."""
    token = secrets.token_urlsafe(32)
    ttl = _PURPOSE_TTL[purpose]
    await get_redis().set(_ot_key(purpose, _hash(token)), user_id, ex=ttl)
    return token


async def consume_one_time_token(purpose: str, token: str) -> str | None:
    """Return the user_id and delete the token (single use), or None if invalid."""
    r = get_redis()
    key = _ot_key(purpose, _hash(token))
    async with r.pipeline(transaction=True) as pipe:
        pipe.get(key)
        pipe.delete(key)
        user_id, _ = await pipe.execute()
    return user_id


async def peek_one_time_token(purpose: str, token: str) -> str | None:
    """Return user_id without consuming (for pre-validation of a link)."""
    return await get_redis().get(_ot_key(purpose, _hash(token)))
