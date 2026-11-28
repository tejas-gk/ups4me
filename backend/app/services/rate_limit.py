"""Simple Redis fixed-window rate limiter."""

from __future__ import annotations

from fastapi import Request

from app.core.exceptions import RateLimitError
from app.db.redis import get_redis


def client_ip(request: Request) -> str:
    host = request.client.host if request.client else "unknown"
    forwarded = request.headers.get("x-forwarded-for")
    if host in {"127.0.0.1", "::1"} and forwarded:
        return forwarded.split(",", 1)[0].strip() or host
    return host


async def enforce(key: str, *, limit: int, window: int) -> None:
    r = get_redis()
    rkey = f"rl:{key}"
    count = await r.incr(rkey)
    if count == 1:
        await r.expire(rkey, window)
    if count > limit:
        raise RateLimitError()
