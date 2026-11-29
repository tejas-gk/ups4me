# Auto Deploy (GitHub Actions -> Hostinger VPS)

Push to `main` triggers `.github/workflows/deploy.yml`.

## Flow

1. **Build checks (green gate)**: web `npm ci && npm run lint && npm run build`, backend `uv sync --dev --frozen && uv run ruff check .`.
2. **Deploy (only if build job passes)**: SSH into VPS and run `bash infra/deploy.sh auto-deploy`.
3. **Server deploy**: ff-only pull from `origin/main`, DB backup, `docker compose build`, `docker compose up -d --remove-orphans`, health checks.

`auto-deploy` uses `/var/lock/ups4me-deploy.lock` to avoid concurrent deploys.

## Required GitHub repo secrets

Set in GitHub: Settings -> Secrets and variables -> Actions.

- `VPS_HOST` - VPS IP/hostname (e.g. `200.97.166.137`)
- `VPS_USER` - SSH user (prefer non-root deploy user; currently root works)
- `VPS_SSH_KEY` - private SSH key for that user
- `VPS_PORT` - optional, defaults to `22`

## VPS one-time SSH setup

On VPS (as root or deploy user):

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
# add the GitHub Actions public key to ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

Ensure `/opt/ups4me` is the git checkout and has valid `infra/.env.backend` and `infra/.env.apps.web`.

## Manual / fallback

```bash
cd /opt/ups4me
bash infra/deploy.sh auto-deploy
# or full manual:
bash infra/deploy.sh deploy
```

## Notes

- Deployment runs only after build checks pass (red/green gate).
- If you want deploy only on release tags, change workflow trigger to tags and keep build checks.
- Rotate any credentials previously shared in chat.
