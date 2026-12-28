#!/usr/bin/env bash
set -euo pipefail

ZONE_DIR="${ZONE_DIR:-/etc/bind/zones}"
mkdir -p "${ZONE_DIR}" /etc/lps-domain /var/lib/lps-domain /var/backups/lps-domain/revisions /run/named /var/cache/bind

# Seed test zones into volume on first boot
if [[ ! -f "${ZONE_DIR}/db.lps.ufrj.br" ]] && [[ -d /seed/zones ]]; then
    echo "🌱 Seeding sandbox BIND9 zones into ${ZONE_DIR}..."
    cp -f /seed/zones/* "${ZONE_DIR}/"
fi
chown -R bind:bind "${ZONE_DIR}" /var/cache/bind /run/named
chmod 0644 "${ZONE_DIR}"/*

# Ensure rndc.key exists so `rndc reload` works cleanly
if [[ ! -f /etc/bind/rndc.key ]]; then
    rndc-confgen -a -b 256 >/dev/null 2>&1 || true
    chown root:bind /etc/bind/rndc.key 2>/dev/null || true
    chmod 0640 /etc/bind/rndc.key 2>/dev/null || true
fi

# Persist /etc/lps-domain/.env for local domain-dns CLI
cat <<EOF > /etc/lps-domain/.env
DOMAIN_NAME=${DOMAIN_NAME:-lps.ufrj.br}
ZONE_DIR=${ZONE_DIR}
NAMED_CONF=/etc/bind/named.conf
DOMAIN_API_BIND=${DOMAIN_API_BIND:-0.0.0.0}
DOMAIN_API_PORT=${DOMAIN_API_PORT:-8082}
DOMAIN_API_URL=http://127.0.0.1:${DOMAIN_API_PORT:-8082}
DOMAIN_API_KEY=${DOMAIN_API_KEY:-sandbox-domain-key-2026}
DOMAIN_API_ENABLE_DOCS=true
DOMAIN_STATE_DIR=/var/lib/lps-domain
DOMAIN_REVISIONS_DIR=/var/backups/lps-domain/revisions
EOF
chmod 0600 /etc/lps-domain/.env

echo "🌐 Validating BIND9 config and starting named..."
named-checkconf /etc/bind/named.conf
named -u bind

echo "🚀 Starting lps-domain-api on 0.0.0.0:${DOMAIN_API_PORT:-8082}..."
cd /opt/lps-domain-api
exec /opt/lps-domain-api/.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port "${DOMAIN_API_PORT:-8082}"
