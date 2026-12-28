#!/usr/bin/env bash
set -euo pipefail

/usr/local/bin/mount_nfs.sh

echo "🧰 LPS Sandbox Client ready (domain-dns, auth-user, vpn-user, dig, ldapsearch, kinit, ssh, pytest)."
exec sleep infinity
