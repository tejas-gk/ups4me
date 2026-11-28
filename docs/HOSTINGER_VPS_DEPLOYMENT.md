# UPS4ME — Hostinger VPS deployment

Deploy target: an Ubuntu VPS with Docker + Compose installed, with `erp.ups4me.com` and
`erpapi.ups4me.com` already pointing at its public IP.

## What runs on the VPS

| Service | Container image | Reachability | Data |
|---|---|---|---|
| `db` | `postgres:17-alpine` | localhost only (debug ports `55432`) | Docker volume `db_data` |
| `redis` | `redis:7-alpine` | localhost only (debug port `63790`) | Docker volume `redis_data` |
| `api` | `ups4me-backend` | `127.0.0.1:8100` → nginx → `https://erpapi.ups4me.com` | — |
| `worker` | `ups4me-backend` | internal only (arq jobs, daily reminders) | — |
| `web` | `ups4me-web` | `127.0.0.1:3100` → nginx → `https://erp.ups4me.com` | — |

Host nginx terminates TLS using certbot. The host's own PostgreSQL/Redis on `5432`/`6379`
are not used by this stack — application data lives in the two Docker volumes above.

## 0. Before you start

1. Commit and push everything you want deployed. The deploy helper always pulls from
   `origin/main`; the API container then runs `alembic upgrade head` automatically.
   In particular, make sure new Alembic revisions are committed — an untracked migration
   file on your laptop will never reach the VPS.
2. Confirm DNS A records resolve to the VPS IP:
   ```bash
   dig +short erp.ups4me.com
   dig +short erpapi.ups4me.com
   ```
3. Open ports `22`, `80`, `443` in the Hostinger firewall / `ufw`, and make sure nothing
   else on the VPS is binding `80`/`443`.

## 1. One-time setup

Run as a non-root user with `sudo` (host nginx provisioning needs it):

```bash
sudo apt update
sudo apt install -y git curl openssl nginx certbot

sudo git clone https://github.com/BraxtonElmer/ups4me.git /opt/ups4me
sudo chown -R "$USER":"$USER" /opt/ups4me
cd /opt/ups4me

CERT_EMAIL=you@example.com bash infra/deploy.sh init
```

`init`:

- generates `infra/.env.backend` and `infra/.env.apps.web` with strong random secrets
  (mode `600`, gitignored) if they do not exist; existing files are left untouched;
- prints the generated superadmin email/password **once** — save it immediately;
- backs up the database, builds both images, starts all five services, waits for health,
  then provisions nginx server blocks and Let's Encrypt certificates.

To choose your own superadmin password, export `SUPERADMIN_PASSWORD` (and optionally
`SUPERADMIN_EMAIL`) before running `init`. To use different domains, export
`FRONTEND_DOMAIN` and `API_DOMAIN`.

`SECRET_KEY` and especially `SECRET_ENCRYPTION_KEY` must never be regenerated after data
is written: the latter encrypts SMTP and WhatsApp credentials stored in the database.

## 2. Verify and configure

```bash
curl -fsS https://erpapi.ups4me.com/api/v1/health
curl -sI https://erp.ups4me.com
bash infra/deploy.sh status
```

Then:

1. Log in at `https://erp.ups4me.com` with the superadmin credentials.
2. Create users/franchises from the web control plane; operational work happens in mobile.
3. Configure SMTP and WhatsApp Business credentials in the admin UI (they are stored
   encrypted in `connector_configs`, not in env files). See `docs/WHATSAPP_SETUP.md`.
4. Build the Flutter app against production:
   ```bash
   flutter build apk --release \
     --dart-define=API_BASE_URL=https://erpapi.ups4me.com/api/v1
   ```
   See `docs/MOBILE_DISTRIBUTION.md`.

## 3. Routine updates

```bash
cd /opt/ups4me
bash infra/deploy.sh deploy
```

This pulls `origin/main` with `--ff-only`, refuses to proceed if the working tree is
dirty, dumps the database to `$HOME/ups4me-backups` before migrations, rebuilds images,
restarts services, and waits for `/api/v1/health` plus the web app to respond.

Other commands:

```bash
bash infra/deploy.sh logs api worker
bash infra/deploy.sh status
bash infra/deploy.sh backup
bash infra/deploy.sh tls
```

## 4. Backups and certificate renewal

Add to the VPS crontab (`crontab -e`):

```cron
0 3 * * * /opt/ups4me/infra/deploy.sh backup >> /var/log/ups4me-backup.log 2>&1
0 4 1 * * CERT_EMAIL=you@example.com /opt/ups4me/infra/deploy.sh tls >> /var/log/ups4me-tls.log 2>&1
```

`tls` is idempotent: it rewrites nginx blocks, asks certbot to renew only certificates
near expiry, and reloads nginx. Copy the generated `.sql.gz` files off the VPS.

To restore into a fresh stack:

```bash
cd /opt/ups4me
set -a; . infra/.env.backend; set +a
gunzip -c "$HOME/ups4me-backups/ups4me-db-YYYYMMDDTHHMMSSZ.sql.gz" \
  | docker compose exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"
```

## 5. Troubleshooting

- **Deploy fails with "Missing required tools"** — install them as in section 1.
- **Deploy fails with "Working tree has local changes"** — inspect with `git status`;
  deploy from a clean checkout so `git pull --ff-only` cannot clobber local edits.
- **Certbot fails** — check DNS, that ports `80`/`443` are reachable, and nginx error logs.
  Let's Encrypt has strict duplicate-certificate rate limits, so avoid repeated runs.
- **Health check times out** — run `bash infra/deploy.sh logs api worker web`; migrations
  run inside the API container on every start, so a slow first boot is normal.
- **Next.js build is killed on a small VPS** — add swap space before rebuilding.
- **Never run `backend/cleanstate.sh` in production** — it drops the `public` schema and
  reseeds a superadmin with a hardcoded password.
