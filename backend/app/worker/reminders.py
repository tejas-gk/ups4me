"""Scheduled follow-up reminders (SOW §1.7 / §10, features #6 & #58).

A daily arq cron scans for overdue lead and service follow-ups and emits an in-app
notification to the owner. A per-item/day Redis guard prevents re-notifying the same
overdue item more than once per day (the notification pipeline's own idempotency guard
keys on a per-emit dispatch id, so it does NOT dedupe daily re-emits).
"""

from __future__ import annotations

from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import func, select

from app.core.logging import get_logger
from app.core.permissions import Role
from app.db.session import SessionLocal
from app.models.amc import AMCContract, AMCStatus
from app.models.lead import Lead, LeadStatus
from app.models.lead_followup import FollowupStatus, LeadFollowup
from app.models.service_request import ServiceRequest, ServiceStatus
from app.models.warranty import Warranty
from app.services.amc_service import RENEWAL_WINDOW_DAYS
from app.services.notification.events import Audience, Event, emit_safe
from app.worker.queue import get_pool

log = get_logger(__name__)

_IST = ZoneInfo("Asia/Kolkata")
_GUARD_TTL = 90_000  # ~25h, so a daily run always finds the previous day expired


async def _claim_daily(kind: str, item_id: str, today: date) -> bool:
    """Return True the first time (kind, item_id) is seen on ``today`` (Redis SETNX)."""
    try:
        pool = await get_pool()
        return bool(await pool.set(f"followup:{kind}:{item_id}:{today.isoformat()}", "1", nx=True, ex=_GUARD_TTL))
    except Exception:  # noqa: BLE001 — if Redis is unavailable, don't block the reminder
        log.warning("followup guard unavailable for %s:%s", kind, item_id, exc_info=True)
        return True


async def followup_reminders(ctx: dict) -> None:
    today = datetime.now(_IST).date()
    lead_count = 0
    service_count = 0
    async with SessionLocal() as db:
        # --- Leads (#6): each OPEN, overdue follow-up on an active, assigned lead ---
        lead_stmt = (
            select(LeadFollowup, Lead)
            .join(Lead, LeadFollowup.lead_id == Lead.id)
            .where(
                LeadFollowup.status == FollowupStatus.OPEN.value,
                LeadFollowup.due_on <= today,
                Lead.status.notin_([LeadStatus.WON.value, LeadStatus.LOST.value]),
                Lead.assigned_to_id.is_not(None),
            )
        )
        for followup, lead in (await db.execute(lead_stmt)).all():
            if not await _claim_daily("followup", str(followup.id), today):
                continue
            await emit_safe(
                event=Event.LEAD_FOLLOWUP_DUE,
                context={
                    "message": f"Follow-up due for lead {lead.lead_number} ({lead.customer_name}).",
                    "category": "sales",
                    "data": {
                        "lead_id": str(lead.id),
                        "lead_number": lead.lead_number,
                        "followup_id": str(followup.id),
                        "due_on": followup.due_on.isoformat(),
                        "note": followup.note,
                    },
                },
                audience=Audience(user_ids=[str(lead.assigned_to_id)]),
            )
            lead_count += 1

        # --- Services (#58): overdue follow-ups on open tickets ---
        svc_stmt = select(ServiceRequest).where(
            ServiceRequest.next_follow_up.is_not(None),
            ServiceRequest.next_follow_up <= today,
            ServiceRequest.status.notin_([ServiceStatus.CLOSED.value, ServiceStatus.CANCELLED.value]),
        )
        for req in await db.scalars(svc_stmt):
            if not await _claim_daily("service", str(req.id), today):
                continue
            recipients = [str(req.technician_id)] if req.technician_id else (
                [str(req.created_by_id)] if req.created_by_id else []
            )
            await emit_safe(
                event=Event.SERVICE_FOLLOWUP_DUE,
                context={
                    "message": f"Follow-up due for service request {req.service_number}.",
                    "category": "service",
                    "data": {
                        "service_id": str(req.id),
                        "service_number": req.service_number,
                        "next_follow_up": req.next_follow_up.isoformat(),
                    },
                },
                audience=Audience(
                    user_ids=recipients,
                    franchise_id=str(req.franchise_id),
                ),
            )
            service_count += 1

    log.info("followup_reminders: %d lead + %d service reminders emitted", lead_count, service_count)


async def install_reminders(ctx: dict) -> None:
    """Daily: nudge technicians about upcoming installation jobs (slot within the
    next few days) so they're prepared. Guarded once per job/day."""
    from datetime import timedelta

    from app.models.installation import InstallationJob, JobStatus

    today = datetime.now(_IST).date()
    window = today + timedelta(days=3)
    count = 0
    async with SessionLocal() as db:
        stmt = select(InstallationJob).where(
            InstallationJob.technician_id.is_not(None),
            InstallationJob.slot_start.is_not(None),
            func.date(InstallationJob.slot_start) <= window,
            func.date(InstallationJob.slot_start) >= today,
            InstallationJob.status.notin_(
                [JobStatus.COMPLETED.value, JobStatus.CANCELLED.value]
            ),
        )
        for job in await db.scalars(stmt):
            if not await _claim_daily("install", str(job.id), today):
                continue
            await emit_safe(
                event=Event.INSTALL_ASSIGNED,
                context={
                    "message": (
                        f"Upcoming installation for {job.product_name or 'a unit'} on "
                        f"{job.slot_start.date().isoformat()}."
                    ),
                    "category": "installation",
                    "data": {"job_id": str(job.id), "slot_start": job.slot_start.isoformat()},
                },
                audience=Audience(user_ids=[str(job.technician_id)]),
            )
            count += 1
    log.info("install_reminders: %d upcoming-install reminders emitted", count)


async def amc_reminders(ctx: dict) -> None:
    """Daily AMC housekeeping (SOW §9, feature #52): auto-expire lapsed contracts and
    nudge staff to renew contracts nearing their end date."""
    today = datetime.now(_IST).date()
    expired_count = 0
    renewal_count = 0
    async with SessionLocal() as db:
        # --- Auto-expire: active contract whose end date has passed ---
        expired_stmt = select(AMCContract).where(
            AMCContract.status == AMCStatus.ACTIVE.value,
            AMCContract.end_date < today,
        )
        for amc in await db.scalars(expired_stmt):
            amc.status = AMCStatus.EXPIRED.value
            await emit_safe(
                event=Event.AMC_EXPIRED,
                context={
                    "message": f"AMC {amc.contract_number} ({amc.customer_name}) has expired.",
                    "category": "amc",
                    "data": {"amc_id": str(amc.id), "contract_number": amc.contract_number},
                },
                audience=Audience(franchise_id=str(amc.franchise_id)),
            )
            expired_count += 1
        await db.commit()

        # --- Renewal due: active contract ending within the renewal window ---
        cutoff = today + timedelta(days=RENEWAL_WINDOW_DAYS)
        renewal_stmt = select(AMCContract).where(
            AMCContract.status == AMCStatus.ACTIVE.value,
            AMCContract.end_date >= today,
            AMCContract.end_date <= cutoff,
        )
        for amc in await db.scalars(renewal_stmt):
            if not await _claim_daily("amc", str(amc.id), today):
                continue
            await emit_safe(
                event=Event.AMC_RENEWAL_DUE,
                context={
                    "message": (
                        f"AMC {amc.contract_number} ({amc.customer_name}) expires "
                        f"{amc.end_date.isoformat()} — offer a renewal."
                    ),
                    "category": "amc",
                    "data": {
                        "amc_id": str(amc.id),
                        "contract_number": amc.contract_number,
                        "end_date": amc.end_date.isoformat(),
                    },
                },
                audience=Audience(franchise_id=str(amc.franchise_id)),
            )
            renewal_count += 1

    log.info("amc_reminders: %d expired + %d renewal reminders emitted", expired_count, renewal_count)


async def warranty_reminders(ctx: dict) -> None:
    """Daily warranty housekeeping (SOW §8, feature #50): auto-expire lapsed
    warranties and notify staff of warranties nearing expiry."""
    today = datetime.now(_IST).date()
    window = today + timedelta(days=30)
    expired_count = 0
    expiring_count = 0
    async with SessionLocal() as db:
        # --- Auto-expire ---
        for w in await db.scalars(
            select(Warranty).where(Warranty.status == "active", Warranty.end_date < today)
        ):
            w.status = "expired"
            await emit_safe(
                event=Event.WARRANTY_EXPIRED,
                context={
                    "message": f"Warranty for {w.customer_name or 'a customer'} has expired.",
                    "category": "warranty",
                    "data": {"warranty_id": str(w.id)},
                },
                audience=Audience(franchise_id=str(w.franchise_id)),
            )
            expired_count += 1
        await db.commit()

        # --- Expiring within 30 days ---
        for w in await db.scalars(
            select(Warranty).where(
                Warranty.status == "active",
                Warranty.end_date >= today,
                Warranty.end_date <= window,
            )
        ):
            if not await _claim_daily("warranty", str(w.id), today):
                continue
            await emit_safe(
                event=Event.WARRANTY_EXPIRING,
                context={
                    "message": (
                        f"Warranty for {w.customer_name or 'a customer'} expires "
                        f"{w.end_date.isoformat()} — offer an extension or AMC."
                    ),
                    "category": "warranty",
                    "data": {"warranty_id": str(w.id), "end_date": w.end_date.isoformat()},
                },
                audience=Audience(franchise_id=str(w.franchise_id)),
            )
            expiring_count += 1

    log.info("warranty_reminders: %d expired + %d expiring reminders emitted", expired_count, expiring_count)
