from __future__ import annotations

from fastapi import APIRouter
from sqlalchemy import text

from app.db.redis import get_redis
from app.db.session import engine

router = APIRouter(tags=["health"])


@router.get("/health")
async def health() -> dict:
    return {"status": "ok"}


@router.get("/ready")
async def ready() -> dict:
    checks = {"db": False, "redis": False}
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
        checks["db"] = True
    except Exception:
        pass
    try:
        await get_redis().ping()
        checks["redis"] = True
    except Exception:
        pass
    checks["status"] = "ok" if all(v for k, v in checks.items() if k != "status") else "degraded"
    return checks
