#!/usr/bin/env bash
set -euo pipefail

/usr/local/bin/mount_nfs.sh

VOL_DIR="${OPENVPN_VOLUME_DIR:-/mnt/market_place/volumes/openvpn}"
BKP_DIR="${OPENVPN_BACKUP_DIR:-/mnt/market_place/backups/openvpn}"
PUBLIC_HOST="${OPENVPN_PUBLIC_HOST:-146.164.147.6}"

mkdir -p "${VOL_DIR}" "${BKP_DIR}" /etc/lps-openvpn

# Link /etc/openvpn -> shared volume directory so ovpn_* scripts operate on the shared storage
rm -rf /etc/openvpn
ln -s "${VOL_DIR}" /etc/openvpn

# Auto-initialize sandbox EasyRSA PKI on first boot (non-interactive, OpenSSL 3.5 safe)
CA_PASS="${OPENVPN_CA_PASS:-sandboxca}"
if [[ ! -f "${VOL_DIR}/pki/ca.crt" ]]; then
    echo "🌱 Initializing non-interactive sandbox OpenVPN PKI in ${VOL_DIR}..."
    rm -rf "${VOL_DIR}/pki"
    ovpn_genconfig -u "udp://${PUBLIC_HOST}:3000" >/dev/null 2>&1 || true
    export EASYRSA_BATCH=1
    export EASYRSA_PKI="${VOL_DIR}/pki"
    export EASYRSA_REQ_CN="vpn-sandbox.lps.ufrj.br"
    easyrsa init-pki
    # Create EasyRSA CA directory structure and AES-256 encrypted CA directly via OpenSSL 3.5
    # (EasyRSA 3.0.x build-ca passes -keyout without -passout, which prompts interactively on OpenSSL 3.5)
    mkdir -p "${EASYRSA_PKI}"/{issued,certs_by_serial,revoked/certs_by_serial,revoked/private_by_serial,revoked/reqs_by_serial,renewed/certs_by_serial,renewed/private_by_serial,renewed/reqs_by_serial}
    : > "${EASYRSA_PKI}/index.txt"
    : > "${EASYRSA_PKI}/index.txt.attr"
    echo "01" > "${EASYRSA_PKI}/serial"
    openssl genrsa -aes256 -passout "pass:${CA_PASS}" -out "${EASYRSA_PKI}/private/ca.key" 2048
    chmod 0600 "${EASYRSA_PKI}/private/ca.key"
    openssl req -utf8 -new -x509 -days 3650 \
        -key "${EASYRSA_PKI}/private/ca.key" -passin "pass:${CA_PASS}" \
        -subj "/CN=vpn-sandbox.lps.ufrj.br" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,cRLSign,keyCertSign" \
        -out "${EASYRSA_PKI}/ca.crt"
    export EASYRSA_PASSIN="pass:${CA_PASS}"
    # Fast 1024-bit DH for sandbox speed (production uses 2048)
    EASYRSA_KEY_SIZE=1024 easyrsa gen-dh
    openvpn --genkey secret "${VOL_DIR}/pki/ta.key" 2>/dev/null || openvpn --genkey --secret "${VOL_DIR}/pki/ta.key"
    easyrsa build-server-full "${PUBLIC_HOST}" nopass
    easyrsa gen-crl
    unset EASYRSA_PASSIN
    # Ensure ovpn_env.sh exists for ovpn_getclient
    if [[ ! -f "${VOL_DIR}/ovpn_env.sh" ]]; then
        cat <<EOF > "${VOL_DIR}/ovpn_env.sh"
declare -x OVPN_CN=${PUBLIC_HOST}
declare -x OVPN_PORT=3000
declare -x OVPN_PROTO=udp
declare -x OVPN_SERVER_URL=udp://${PUBLIC_HOST}:3000
EOF
    fi
    echo "✅ Sandbox OpenVPN PKI initialized!"
fi

# Persist /etc/lps-openvpn/.env for local vpn-user / vpn-backup CLIs
cat <<EOF > /etc/lps-openvpn/.env
OPENVPN_API_URL=http://127.0.0.1:${OPENVPN_API_PORT:-8080}
OPENVPN_API_KEY=${OPENVPN_API_KEY:-sandbox-vpn-key-2026}
OPENVPN_CA_PASS=${CA_PASS}
EOF
chmod 0600 /etc/lps-openvpn/.env

export OPENVPN_DIR="/etc/openvpn"
export BACKUP_DIR="${BKP_DIR}"
export OPENVPN_API_KEY="${OPENVPN_API_KEY:-sandbox-vpn-key-2026}"
export OPENVPN_CA_PASS="${CA_PASS}"
export OPENVPN_API_DOCS="true"
export EASYRSA_BATCH=1

echo "🚀 Starting openvpn-api on 0.0.0.0:${OPENVPN_API_PORT:-8080}..."
cd /srv/openvpn-api
exec uvicorn app.main:app --host 0.0.0.0 --port "${OPENVPN_API_PORT:-8080}"
