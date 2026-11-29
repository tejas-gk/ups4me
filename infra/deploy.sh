#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_BACKEND="$REPO_ROOT/infra/.env.backend"
ENV_WEB="$REPO_ROOT/infra/.env.apps.web"
BACKUP_DIR="${BACKUP_DIR:-$HOME/ups4me-backups}"
HEALTH_URL="http://127.0.0.1:8100/api/v1/health"
WEB_URL="http://127.0.0.1:3100"

cd "$REPO_ROOT"

die() { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }

require_tools() {
  local missing=()
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    die "Missing required tools: ${missing[*]}"
  fi
}

compose() { docker compose "$@"; }

load_env() {
  [ -f "$ENV_BACKEND" ] || die "Missing $ENV_BACKEND — run 'bash infra/deploy.sh init' first"
  set -a
  . "$ENV_BACKEND"
  set +a
}

check_env() {
  [ -f "$ENV_BACKEND" ] || die "Missing $ENV_BACKEND — run 'bash infra/deploy.sh init' first"
  [ -f "$ENV_WEB" ] || die "Missing $ENV_WEB — run 'bash infra/deploy.sh init' first"
  if grep -q 'CHANGE_ME' "$ENV_BACKEND" "$ENV_WEB"; then
    die "Placeholder values found in env files — replace CHANGE_ME before deploying"
  fi
}

generate_env() {
  require_tools openssl
  local frontend_domain="${FRONTEND_DOMAIN:-erp.ups4me.com}"
  local api_domain="${API_DOMAIN:-erpapi.ups4me.com}"
  local db_password secret_key fernet_key admin_email admin_password

  if [ -f "$ENV_BACKEND" ]; then
    info "Keeping existing $ENV_BACKEND"
  else
    db_password="$(openssl rand -hex 24)"
    secret_key="$(openssl rand -hex 32)"
    fernet_key="$(openssl rand 32 | base64 | tr '+/' '-_')"
    admin_email="${SUPERADMIN_EMAIL:-admin@ups4me.com}"
    if [ -n "${SUPERADMIN_PASSWORD:-}" ]; then
      admin_password="$SUPERADMIN_PASSWORD"
    else
      admin_password="$(openssl rand -hex 12)"
    fi

    cat > "$ENV_BACKEND" <<EOF
APP_ENV=production
APP_NAME=UPS4ME
DEBUG=false

API_DOMAIN=${api_domain}
FRONTEND_DOMAIN=${frontend_domain}
USE_HTTPS=true

SECRET_KEY=${secret_key}
SECRET_ENCRYPTION_KEY=${fernet_key}
JWT_ALG=HS256
ACCESS_TOKEN_TTL=900
REFRESH_TOKEN_TTL=1209600
VERIFY_TOKEN_TTL=86400
SETPW_TOKEN_TTL=86400
RESET_TOKEN_TTL=3600

POSTGRES_USER=ups4me
POSTGRES_PASSWORD=${db_password}
POSTGRES_DB=ups4me
DATABASE_URL=postgresql+asyncpg://ups4me:${db_password}@db:5432/ups4me
REDIS_URL=redis://redis:6379/0

SUPERADMIN_EMAIL=${admin_email}
SUPERADMIN_PASSWORD=${admin_password}
SUPERADMIN_NAME=Super Admin

BACKEND_CORS_ORIGINS=
EOF
    chmod 600 "$ENV_BACKEND"
    info "Created $ENV_BACKEND (mode 600)"
    if [ -z "${SUPERADMIN_PASSWORD:-}" ]; then
      echo "SUPERADMIN_EMAIL=${admin_email}"
      echo "SUPERADMIN_PASSWORD=${admin_password}"
      echo "Save these credentials now — they are not printed again."
    fi
  fi

  if [ -f "$ENV_WEB" ]; then
    info "Keeping existing $ENV_WEB"
  else
    cat > "$ENV_WEB" <<EOF
NODE_ENV=production
PORT=3000

API_BASE_URL=http://api:8000
API_V1_PREFIX=/api/v1

NEXT_PUBLIC_SITE_URL=https://${frontend_domain}

SESSION_COOKIE_SECURE=true
ACCESS_COOKIE_TTL=900
REFRESH_COOKIE_TTL=1209600
EOF
    chmod 600 "$ENV_WEB"
    info "Created $ENV_WEB (mode 600)"
  fi
}

backup() {
  require_tools docker gzip
  load_env
  local container_id output
  container_id="$(compose ps -q db)"
  [ -n "$container_id" ] || die "The db container is not running"
  mkdir -p "$BACKUP_DIR"
  output="$BACKUP_DIR/ups4me-db-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
  compose exec -T db pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" | gzip > "$output"
  [ -s "$output" ] || { rm -f "$output"; die "Backup produced an empty file"; }
  info "Database backup: $output"
}

wait_for_health() {
  require_tools curl
  local attempt
  for attempt in $(seq 1 60); do
    if curl -fsS --max-time 3 "$HEALTH_URL" >/dev/null 2>&1 \
      && curl -fsS -o /dev/null --max-time 3 "$WEB_URL"; then
      info "Health checks passed"
      return 0
    fi
    sleep 2
  done
  die "Health checks failed — run 'bash infra/deploy.sh logs'"
}

deploy() {
  check_env
  require_tools docker git curl flock
  docker compose version >/dev/null 2>&1 || die "Docker Compose plugin is required"

  exec 9>/var/lock/ups4me-deploy.lock
  flock -n 9 || die "Another deploy is already running"

  if [ -n "$(git status --porcelain)" ]; then
    die "Working tree has local changes — commit, stash, or clean them before deploying"
  fi

  info "Pulling latest code"
  git pull --ff-only

  info "Backing up database before migrations"
  backup

  info "Building images"
  compose build

  info "Starting services"
  compose up -d --remove-orphans

  wait_for_health
  compose ps
  info "Deploy complete"
}

provision_tls() {
  require_tools sudo nginx certbot
  load_env
  export CERT_EMAIL="${CERT_EMAIL:-raxtray@gmail.com}"
  bash "$REPO_ROOT/infra/nginx.sh"
}

init() {
  require_tools git docker curl openssl sudo nginx certbot
  docker compose version >/dev/null 2>&1 || die "Docker Compose plugin is required"
  [ -d "$REPO_ROOT/.git" ] || die "Run this from a git checkout of ups4me"
  generate_env
  deploy
  provision_tls
}

status() {
  compose ps
  curl -fsS "$HEALTH_URL" || true
  curl -fsS -o /dev/null -w "web HTTP %{http_code}\n" "$WEB_URL" || true
}

auto_deploy() {
  check_env
  require_tools docker git curl flock
  docker compose version >/dev/null 2>&1 || die "Docker Compose plugin is required"

  exec 9>/var/lock/ups4me-deploy.lock
  flock -n 9 || { info "Deploy already running; skipping"; exit 0; }

  local before after
  before="$(git rev-parse HEAD)"
  git fetch origin main
  after="$(git rev-parse origin/main)"
  if [ "$before" = "$after" ]; then
    info "No new commits on origin/main"
    exit 0
  fi

  if [ -n "$(git status --porcelain)" ]; then
    die "Working tree has local changes — refusing auto deploy"
  fi

  info "Pulling $before -> $after"
  git merge --ff-only origin/main

  info "Backing up database before migrations"
  backup

  info "Building images"
  compose build

  info "Starting services"
  compose up -d --remove-orphans

  wait_for_health
  compose ps
  info "Auto deploy complete ($after)"
}

usage() {
  cat <<EOF
Usage: bash infra/deploy.sh [command] [args]

Commands:
  init         One-time setup: generate env files, build, start, provision TLS
  deploy       Pull, back up, build, restart, health check (default)
  auto-deploy  If origin/main has new commits, ff-only pull + build + deploy (CI/webhook safe)
  backup       Dump the compose Postgres database to ${BACKUP_DIR}
  tls          Re-run nginx/certbot provisioning (also renews certs)
  status       Show service status and local health checks
  logs         Follow compose logs (optionally pass service names)

Override domains for init: FRONTEND_DOMAIN=... API_DOMAIN=...
Override certificate email: CERT_EMAIL=...
Override backup location:   BACKUP_DIR=...
EOF
}

command_name="${1:-deploy}"
if [ "$#" -gt 0 ]; then
  shift
fi

case "$command_name" in
  init) init "$@" ;;
  deploy) deploy "$@" ;;
  auto-deploy) auto_deploy "$@" ;;
  backup) backup "$@" ;;
  tls) provision_tls "$@" ;;
  status) status "$@" ;;
  logs) compose logs -f --tail=100 "$@" ;;
  help|-h|--help) usage ;;
  *) usage; die "Unknown command: $command_name" ;;
esac
