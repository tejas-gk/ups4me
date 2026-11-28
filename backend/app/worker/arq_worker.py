"""arq worker: background notification dispatch + transactional email.

Run with: ``arq app.worker.arq_worker.WorkerSettings``
"""

from __future__ import annotations

from arq import cron

from app.core.logging import configure_logging, get_logger
from app.db.session import SessionLocal
from app.services.notification import dispatcher
from app.services.notification.connectors.email import send_email
from app.worker.queue import redis_settings
from app.worker.reminders import (
    amc_reminders,
    followup_reminders,
    install_reminders,
    warranty_reminders,
)

log = get_logger(__name__)


async def dispatch_notification(
    ctx: dict, *, dispatch_id: str, event_key: str, context: dict, audience: dict
) -> None:
    async with SessionLocal() as db:
        await dispatcher.dispatch(
            db,
            dispatch_id=dispatch_id,
            event_key=event_key,
            context=context,
            audience=audience,
        )


async def send_email_task(ctx: dict, *, to: str, subject: str, html_body: str) -> None:
    """Transactional email (verification / reset / set-password links)."""
    async with SessionLocal() as db:
        await send_email(db, to=to, subject=subject, html_body=html_body)


async def on_startup(ctx: dict) -> None:
    configure_logging()
    log.info("arq worker started")


class WorkerSettings:
    functions = [dispatch_notification, send_email_task]
    # Daily follow-up reminders (#6/#58): 03:30 UTC = 09:00 IST business morning.
    # AMC renewal reminders + auto-expiry (#52): 03:40 UTC, just after.
    cron_jobs = [
        cron(followup_reminders, hour=3, minute=30),
        cron(amc_reminders, hour=3, minute=40),
        cron(warranty_reminders, hour=3, minute=45),
        # Upcoming-install reminders for technicians (SOW §7): 03:50 UTC.
        cron(install_reminders, hour=3, minute=50),
    ]
    on_startup = on_startup
    redis_settings = redis_settings()
    max_tries = 4
    # In-app is committed first; the rest is email/WhatsApp at up to 30s per send.
    job_timeout = 180
    keep_result = 3600
