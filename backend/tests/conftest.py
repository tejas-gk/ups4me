"""Pytest fixtures: isolated test DB, ASGI client, seeded admin + franchises.

Run with a reachable Postgres. Configure via env before running:
  TEST_DATABASE_URL=postgresql+asyncpg://ups4me:...@localhost:55432/ups4me_test
  REDIS_URL=redis://localhost:63790/1
"""

from __future__ import annotations

import os

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

os.environ.setdefault(
    "DATABASE_URL",
    os.environ.get(
        "TEST_DATABASE_URL",
        "postgresql+asyncpg://ups4me:3bcIdx6XBcg4e0ADJSWsxQZG@localhost:55432/ups4me_test",
    ),
)
os.environ.setdefault("REDIS_URL", "redis://localhost:63790/1")
os.environ.setdefault("SUPERADMIN_EMAIL", "admin@example.com")
os.environ.setdefault("SUPERADMIN_PASSWORD", "AdminPass123")
os.environ.setdefault("USE_HTTPS", "false")

from app.core.security import hash_password  # noqa: E402
from app.db.base import Base  # noqa: E402
from app.db.redis import get_redis  # noqa: E402
from app.db.session import get_db  # noqa: E402
from app.main import create_app  # noqa: E402
from app.models.franchise import Franchise  # noqa: E402
from app.models.user import User  # noqa: E402

engine = create_async_engine(os.environ["DATABASE_URL"], poolclass=None)
TestSession = async_sessionmaker(engine, expire_on_commit=False)


@pytest_asyncio.fixture(autouse=True)
async def _reset_db():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    r = get_redis()
    await r.flushdb()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest_asyncio.fixture
async def db():
    async with TestSession() as session:
        yield session


@pytest_asyncio.fixture
async def app_client():
    app = create_app()

    async def _get_db_override():
        async with TestSession() as session:
            yield session

    app.dependency_overrides[get_db] = _get_db_override
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test/api/v1") as client:
        yield client


@pytest_asyncio.fixture
async def seed(db):
    """Two franchises + an admin + one franchisee per franchise."""
    fa = Franchise(name="Alpha", code="ALPHA")
    fb = Franchise(name="Beta", code="BETA")
    db.add_all([fa, fb])
    await db.flush()
    admin = User(
        email="admin@example.com",
        full_name="Admin",
        role="admin",
        password_hash=hash_password("AdminPass123"),
        is_active=True,
        is_verified=True,
    )
    fza = User(
        email="fza@example.com",
        full_name="FZ Alpha",
        role="franchise_manager",
        franchise_id=fa.id,
        password_hash=hash_password("FzaPass123"),
        is_active=True,
        is_verified=True,
    )
    fzb = User(
        email="fzb@example.com",
        full_name="FZ Beta",
        role="franchise_manager",
        franchise_id=fb.id,
        password_hash=hash_password("FzbPass123"),
        is_active=True,
        is_verified=True,
    )
    db.add_all([admin, fza, fzb])
    await db.commit()
    return {"fa": fa, "fb": fb, "admin": admin, "fza": fza, "fzb": fzb}


async def login(client: AsyncClient, email: str, password: str) -> str:
    resp = await client.post("/auth/login", json={"email": email, "password": password})
    assert resp.status_code == 200, resp.text
    return resp.json()["access_token"]
