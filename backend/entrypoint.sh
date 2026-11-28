#!/usr/bin/env bash
set -euo pipefail

role="${1:-api}"

case "$role" in
  api)
    echo "[entrypoint] running migrations..."
    # Postgres advisory lock ensures only one instance migrates at a time.
    alembic upgrade head
    echo "[entrypoint] starting API..."
    exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --proxy-headers --forwarded-allow-ips='*'
    ;;
  worker)
    echo "[entrypoint] starting arq worker..."
    exec arq app.worker.arq_worker.WorkerSettings
    ;;
  migrate)
    exec alembic upgrade head
    ;;
  *)
    exec "$@"
    ;;
esac
