#!/usr/bin/env bash
set -euo pipefail

mkdir -p \
    /volume1/market_place/data \
    /volume1/market_place/volumes/openvpn \
    /volume1/market_place/backups/openvpn \
    /volume1/market_place/slurm_build \
    /volume1/market_place/security/2fa \
    /volume1/homes \
    /shares/projects \
    /run/dbus \
    /var/run/ganesha

chmod 0777 /volume1/homes /shares/projects /volume1/market_place/security/2fa || true
chmod 0755 /volume1/market_place /volume1/market_place/data /volume1/market_place/slurm_build \
           /volume1/market_place/volumes /volume1/market_place/volumes/openvpn \
           /volume1/market_place/backups /volume1/market_place/backups/openvpn || true

# Start dbus and rpcbind if needed by Ganesha
rm -f /run/dbus/pid /run/rpcbind.lock
dbus-daemon --system --fork 2>/dev/null || true
rpcbind -w 2>/dev/null || true

echo "💾 Starting NFS-Ganesha (NFSv4 userspace) on port 2049..."
exec ganesha.nfsd -F -L /dev/stdout -f /etc/ganesha/ganesha.conf
