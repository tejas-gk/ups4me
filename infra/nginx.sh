#!/usr/bin/env bash
# ============================================================================
# UPS4ME — host nginx + certbot provisioning (idempotent).
#
# Reads FRONTEND_DOMAIN / API_DOMAIN from infra/.env.backend, writes nginx
# server blocks (frontend -> 127.0.0.1:WEB_PORT, api -> 127.0.0.1:API_PORT),
# ensures Let's Encrypt certs exist (create or renew), and reloads nginx.
#
# Re-run any time after changing the domains in infra/.env.backend.
# Requires: sudo, nginx, certbot. Run:  bash infra/nginx.sh
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env.backend"

# --- Tunables ---
WEB_PORT="${WEB_PORT:-3100}"
API_PORT="${API_PORT:-8100}"
CERT_EMAIL="${CERT_EMAIL:-raxtray@gmail.com}"
WEBROOT="/var/www/certbot"

# --- Load domains ---
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE"; exit 1; }
FRONTEND_DOMAIN="$(grep -E '^FRONTEND_DOMAIN=' "$ENV_FILE" | cut -d= -f2- | tr -d '"')"
API_DOMAIN="$(grep -E '^API_DOMAIN=' "$ENV_FILE" | cut -d= -f2- | tr -d '"')"
[ -n "$FRONTEND_DOMAIN" ] && [ -n "$API_DOMAIN" ] || { echo "Domains not set"; exit 1; }

echo "==> Frontend: $FRONTEND_DOMAIN -> 127.0.0.1:${WEB_PORT}"
echo "==> API:      $API_DOMAIN -> 127.0.0.1:${API_PORT}"

sudo mkdir -p "$WEBROOT"

AVAIL=/etc/nginx/sites-available
ENABLED=/etc/nginx/sites-enabled

# --- HTTP-only server block (for ACME + pre-cert proxy) ---
write_http_only() {
  local domain="$1" port="$2" name="$3"
  sudo tee "${AVAIL}/${name}" >/dev/null <<EOF
server {
    listen 80;
    server_name ${domain};

    location /.well-known/acme-challenge/ { root ${WEBROOT}; }
    location / {
        proxy_pass http://127.0.0.1:${port};
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF
  sudo ln -sf "${AVAIL}/${name}" "${ENABLED}/${name}"
}

# --- Full HTTPS server block ---
write_full() {
  local domain="$1" port="$2" name="$3"
  sudo tee "${AVAIL}/${name}" >/dev/null <<EOF
server {
    listen 80;
    server_name ${domain};
    location /.well-known/acme-challenge/ { root ${WEBROOT}; }
    location / { return 301 https://\$host\$request_uri; }
}

server {
    listen 443 ssl http2;
    server_name ${domain};

    ssl_certificate     /etc/letsencrypt/live/${domain}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${domain}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers 'ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384';
    ssl_prefer_server_ciphers on;
    ssl_session_timeout 1d;
    ssl_session_cache shared:UPS4ME-${name}:10m;
    ssl_session_tickets off;

    client_max_body_size 25m;

    gzip on;
    gzip_comp_level 5;
    gzip_min_length 256;
    gzip_proxied any;
    gzip_vary on;
    gzip_types application/javascript application/json application/xml
        image/svg+xml text/css text/javascript text/plain text/xml;

    add_header Strict-Transport-Security "max-age=63072000; includeSubDomains" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    location / {
        proxy_pass http://127.0.0.1:${port};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
    }
}
EOF
  sudo ln -sf "${AVAIL}/${name}" "${ENABLED}/${name}"
}

reload_nginx() { sudo nginx -t && sudo systemctl reload nginx; }

ensure_cert() {
  local domain="$1"
  if sudo test -d "/etc/letsencrypt/live/${domain}"; then
    echo "==> Cert for ${domain} exists; renewing if due"
    sudo certbot certonly --webroot -w "$WEBROOT" -d "$domain" \
      --non-interactive --agree-tos -m "$CERT_EMAIL" --keep-until-expiring || true
  else
    echo "==> Obtaining cert for ${domain}"
    sudo certbot certonly --webroot -w "$WEBROOT" -d "$domain" \
      --non-interactive --agree-tos -m "$CERT_EMAIL"
  fi
}

provision() {
  local domain="$1" port="$2" name="$3"
  if sudo test -d "/etc/letsencrypt/live/${domain}"; then
    write_full "$domain" "$port" "$name"
  else
    # Bootstrap: HTTP-only first so ACME can validate, then obtain, then full.
    write_http_only "$domain" "$port" "$name"
    reload_nginx
    ensure_cert "$domain"
    write_full "$domain" "$port" "$name"
  fi
}

provision "$FRONTEND_DOMAIN" "$WEB_PORT" "ups4me-web"
provision "$API_DOMAIN" "$API_PORT" "ups4me-api"

# Renew any already-valid certs that are due, then finalize.
ensure_cert "$FRONTEND_DOMAIN"
ensure_cert "$API_DOMAIN"

reload_nginx
echo "==> Done. Frontend: https://${FRONTEND_DOMAIN}  API: https://${API_DOMAIN}"
