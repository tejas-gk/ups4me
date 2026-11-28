#!/usr/bin/env bash
#
# cleanstate.sh — reset UPS4ME to a pristine state.
#
# Wipes ALL platform data (every account, franchise, lead, quotation, order,
# invoice, customer, inventory item — everything) and seeds exactly ONE thing:
# a superadmin account, using the credentials configured below.
#
# Run it inside the backend/api environment (it needs the app code, `alembic`,
# and DATABASE_URL). With Docker:
#     docker compose exec api bash /app/cleanstate.sh
# or, to skip the confirmation prompt (e.g. from automation):
#     docker compose exec api bash /app/cleanstate.sh --yes
#
# DANGER: this is irreversible. Take a database backup first if you need one.

set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# Superadmin credentials — EDIT THESE before running on prod.
# ─────────────────────────────────────────────────────────────────────────────
SUPERADMIN_EMAIL="admin@ups4me.com"
SUPERADMIN_PASSWORD="ChangeMe@2026!"
SUPERADMIN_NAME="Super Admin"
# ─────────────────────────────────────────────────────────────────────────────

cd "$(dirname "$0")"

if [[ "${1:-}" != "--yes" ]]; then
  echo "!! This will PERMANENTLY DELETE all UPS4ME data and reseed only a superadmin."
  echo "   Superadmin will be: ${SUPERADMIN_EMAIL}"
  read -r -p "   Type 'WIPE' to continue: " confirm
  if [[ "${confirm}" != "WIPE" ]]; then
    echo "Aborted."
    exit 1
  fi
fi

echo "[cleanstate] 1/3 dropping all data (schema public) ..."
python - <<'PY'
import asyncio
from sqlalchemy import text
from app.db.session import engine

async def wipe() -> None:
    async with engine.begin() as conn:
        # CASCADE removes every table, sequence, type + the alembic_version row.
        await conn.execute(text("DROP SCHEMA IF EXISTS public CASCADE"))
        await conn.execute(text("CREATE SCHEMA public"))
    await engine.dispose()

asyncio.run(wipe())
print("[cleanstate]   schema wiped and recreated")
PY

echo "[cleanstate] 2/3 recreating schema (alembic upgrade head) ..."
alembic upgrade head

echo "[cleanstate] 3/3 seeding the superadmin only ..."
SUPERADMIN_EMAIL="${SUPERADMIN_EMAIL}" \
SUPERADMIN_PASSWORD="${SUPERADMIN_PASSWORD}" \
SUPERADMIN_NAME="${SUPERADMIN_NAME}" \
python - <<'PY'
import asyncio
from app.db.session import SessionLocal, engine
from app.seed.bootstrap import ensure_superadmin

async def seed() -> None:
    async with SessionLocal() as db:
        await ensure_superadmin(db)
    await engine.dispose()

asyncio.run(seed())
print("[cleanstate]   superadmin seeded")
PY

echo "[cleanstate] done — platform is clean with a single superadmin account."
echo "[cleanstate] NOTE: platform config defaults (product types, notification"
echo "             routing, GST settings) are re-seeded automatically on the next"
echo "             API startup by the idempotent bootstrap; business data stays wiped."
