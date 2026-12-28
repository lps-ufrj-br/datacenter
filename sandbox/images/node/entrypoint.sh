#!/usr/bin/env bash
set -euo pipefail

/usr/local/bin/mount_nfs.sh || true
/usr/local/bin/install_slurm_from_build.sh || true

SLURM_BUILD_DIR="/mnt/market_place/slurm_build"
mkdir -p /etc/slurm /var/spool/slurm/d /var/log/slurm /run/slurm /run/munge /var/log/munge /var/lib/munge /run/nslcd /run/sshd

/usr/local/bin/prepare_local_repo.sh worknode /repos/worknode || true

# Only wait for NFS artifacts on first boot (when local munge.key / slurm.conf don't exist yet).
# After `make update` converts slurm.conf to a local file, the node boots cleanly even if NFS is offline!
if [[ ! -s /etc/munge/munge.key || ! -s /etc/slurm/slurm.conf ]]; then
    echo "⏳ Waiting for initial munge.key and slurm.conf in ${SLURM_BUILD_DIR}..."
    for _ in $(seq 1 30); do
        if [[ -s "${SLURM_BUILD_DIR}/munge.key" && -s "${SLURM_BUILD_DIR}/slurm.conf" ]]; then
            break
        fi
        sleep 1
    done
fi

if [[ -s "${SLURM_BUILD_DIR}/munge.key" ]]; then
    cp -f "${SLURM_BUILD_DIR}/munge.key" /etc/munge/munge.key
fi
chown munge:munge /etc/munge/munge.key /run/munge /var/log/munge /var/lib/munge
chmod 0400 /etc/munge/munge.key
chmod 0755 /run/munge

# Sync slurm.conf from NFS if available (non-blocking — mirrors ExecStartPre in slurmd.service)
if [[ -s "${SLURM_BUILD_DIR}/slurm.conf" ]]; then
    cp -f "${SLURM_BUILD_DIR}/slurm.conf" /etc/slurm/slurm.conf
    chmod 0644 /etc/slurm/slurm.conf
fi
if [[ -s "${SLURM_BUILD_DIR}/cgroup.conf" ]]; then
    cp -f "${SLURM_BUILD_DIR}/cgroup.conf" /etc/slurm/cgroup.conf
    chmod 0644 /etc/slurm/cgroup.conf
fi
chown -R slurm:slurm /var/spool/slurm /var/log/slurm /run/slurm

# Configure NSS LDAP (nslcd)
cp -f /seed/nslcd.conf /etc/nslcd.conf
chown root:nslcd /etc/nslcd.conf 2>/dev/null || true
chmod 0640 /etc/nslcd.conf
sed -i 's/^passwd:.*/passwd:         files ldap/' /etc/nsswitch.conf
sed -i 's/^group:.*/group:          files ldap/' /etc/nsswitch.conf
sed -i 's/^shadow:.*/shadow:         files ldap/' /etc/nsswitch.conf
chown -R nslcd:nslcd /run/nslcd 2>/dev/null || true
nslcd

echo "🔐 Starting munged..."
su -s /bin/sh munge -c "/usr/sbin/munged --force"

# Start sshd in background
ssh-keygen -A >/dev/null 2>&1 || true
/usr/sbin/sshd

echo "🖥️  Starting slurmd on $(hostname)..."
exec slurmd -D -v -N "$(hostname)"
