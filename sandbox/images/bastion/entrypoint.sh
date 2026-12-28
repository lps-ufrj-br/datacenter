#!/usr/bin/env bash
set -euo pipefail

/usr/local/bin/mount_nfs.sh
/usr/local/bin/install_slurm_from_build.sh

SLURM_BUILD_DIR="/mnt/market_place/slurm_build"
mkdir -p /etc/slurm /run/munge /var/log/munge /var/lib/munge /run/nslcd /run/sshd

echo "⏳ Waiting for munge.key and slurm.conf in ${SLURM_BUILD_DIR}..."
for _ in $(seq 1 30); do
    if [[ -f "${SLURM_BUILD_DIR}/munge.key" && -f "${SLURM_BUILD_DIR}/slurm.conf" ]]; then
        break
    fi
    sleep 1
done

cp -f "${SLURM_BUILD_DIR}/munge.key" /etc/munge/munge.key
chown munge:munge /etc/munge/munge.key /run/munge /var/log/munge /var/lib/munge
chmod 0400 /etc/munge/munge.key
chmod 0755 /run/munge

cp -f "${SLURM_BUILD_DIR}/slurm.conf" /etc/slurm/slurm.conf
chmod 0644 /etc/slurm/slurm.conf
if [[ -f "${SLURM_BUILD_DIR}/cgroup.conf" ]]; then
    cp -f "${SLURM_BUILD_DIR}/cgroup.conf" /etc/slurm/cgroup.conf
    chmod 0644 /etc/slurm/cgroup.conf
fi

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

ssh-keygen -A >/dev/null 2>&1 || true

echo "🚪 Starting SSH Bastion (login-server) on port 22 (host: 2222)..."
exec /usr/sbin/sshd -D -e
