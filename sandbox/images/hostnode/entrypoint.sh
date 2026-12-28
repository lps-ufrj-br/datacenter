#!/usr/bin/env bash
set -euo pipefail

ROOT_PW="${SANDBOX_DEFAULT_PASSWORD:-sandbox1234}"
echo "root:${ROOT_PW}" | chpasswd

/usr/local/bin/prepare_local_repo.sh hostnode /repos/hostnode || true

ssh-keygen -A >/dev/null 2>&1 || true
echo "🖥️  Starting simulated Proxmox hostnode ($(hostname)) SSHD on port 22..."
exec /usr/sbin/sshd -D -e
