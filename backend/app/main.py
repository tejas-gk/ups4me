"""FastAPI application factory."""

from __future__ import annotations

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import settings
from app.core.exceptions import register_exception_handlers
from app.core.logging import configure_logging, get_logger
from app.routers import (
    admin_settings,
    amc,
    amc_plans,
    audit,
    auth,
    customers,
    dispatch,
    finance,
    franchises,
    health,
    installations,
    inventory,
    invoices,
    leads,
    notifications,
    orders,
    procurement,
    product_types,
    products,
    profile,
    public,
    quotations,
    reports,
    sale_registry,
    service_requests,
    spare_parts,
    support_cases,
    users,
    vendors,
    warehouses,
    warranties,
)
from app.seed.bootstrap import run_bootstrap

log = get_logger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    configure_logging()
    log.info("Starting %s (%s)", settings.APP_NAME, settings.APP_ENV)
    if settings.is_production:
        if not settings.SECRET_KEY or "change_me" in settings.SECRET_KEY.lower():
            raise RuntimeError("SECRET_KEY must be set to a strong value in production")
        encryption_key = settings.SECRET_ENCRYPTION_KEY
        if not encryption_key or "change_me" in encryption_key.lower():
            raise RuntimeError("SECRET_ENCRYPTION_KEY must be set in production")
    try:
        await run_bootstrap()
    except Exception as exc:  # noqa: BLE001
        log.error("bootstrap failed: %s", exc)
    yield
    from app.worker.queue import close_pool

    await close_pool()


def create_app() -> FastAPI:
    app = FastAPI(
        title=f"{settings.APP_NAME} API",
        version="0.1.0",
        lifespan=lifespan,
        docs_url="/docs",
        openapi_url="/openapi.json",
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_exception_handlers(app)

    prefix = settings.API_V1_PREFIX
    app.include_router(health.router, prefix=prefix)
    app.include_router(auth.router, prefix=prefix)
    app.include_router(profile.router, prefix=prefix)
    app.include_router(users.router, prefix=prefix)
    app.include_router(franchises.router, prefix=prefix)
    app.include_router(customers.router, prefix=prefix)
    app.include_router(leads.router, prefix=prefix)
    app.include_router(products.router, prefix=prefix)
    app.include_router(product_types.router, prefix=prefix)
    app.include_router(quotations.router, prefix=prefix)
    app.include_router(orders.router, prefix=prefix)
    app.include_router(invoices.router, prefix=prefix)
    app.include_router(installations.router, prefix=prefix)
    app.include_router(service_requests.router, prefix=prefix)
    app.include_router(support_cases.router, prefix=prefix)
    app.include_router(spare_parts.router, prefix=prefix)
    app.include_router(reports.router, prefix=prefix)
    app.include_router(finance.router, prefix=prefix)
    app.include_router(sale_registry.router, prefix=prefix)
    app.include_router(vendors.router, prefix=prefix)
    app.include_router(warehouses.router, prefix=prefix)
    app.include_router(procurement.router, prefix=prefix)
    app.include_router(inventory.router, prefix=prefix)
    app.include_router(dispatch.router, prefix=prefix)
    app.include_router(warranties.router, prefix=prefix)
    app.include_router(amc.router, prefix=prefix)
    app.include_router(amc_plans.router, prefix=prefix)
    app.include_router(notifications.router, prefix=prefix)
    app.include_router(admin_settings.router, prefix=prefix)
    app.include_router(audit.router, prefix=prefix)
    # Public, unauthenticated document links (no API prefix): GET /d/{token}
    app.include_router(public.router)
    return app


app = create_app()
