#!/usr/bin/env bash
set -euo pipefail

/usr/local/bin/mount_nfs.sh
/usr/local/bin/install_slurm_from_build.sh

SLURM_BUILD_DIR="/mnt/market_place/slurm_build"
mkdir -p "${SLURM_BUILD_DIR}" /etc/slurm /var/spool/slurm/ctld /var/log/slurm /run/slurm /run/munge /var/log/munge /var/lib/munge /run/nslcd /run/sshd

/usr/local/bin/prepare_local_repo.sh slurmcontrol /repos/slurmcontrol || true

# Configure NSS LDAP (nslcd) so slurmctld resolves LDAP users immediately
cp -f /seed/nslcd.conf /etc/nslcd.conf
chown root:nslcd /etc/nslcd.conf 2>/dev/null || true
chmod 0640 /etc/nslcd.conf
sed -i 's/^passwd:.*/passwd:         files ldap/' /etc/nsswitch.conf
sed -i 's/^group:.*/group:          files ldap/' /etc/nsswitch.conf
sed -i 's/^shadow:.*/shadow:         files ldap/' /etc/nsswitch.conf
chown -R nslcd:nslcd /run/nslcd 2>/dev/null || true
nslcd

# Start sshd for Ansible / `play tools update slurmcontrol`
ssh-keygen -A >/dev/null 2>&1 || true
/usr/sbin/sshd

# Munge master key: create if missing and publish to shared slurm_build
if [[ ! -f /etc/munge/munge.key ]]; then
    if [[ -f "${SLURM_BUILD_DIR}/munge.key" ]]; then
        cp -f "${SLURM_BUILD_DIR}/munge.key" /etc/munge/munge.key
    else
        mungekey --create --force 2>/dev/null || dd if=/dev/urandom bs=1 count=1024 of=/etc/munge/munge.key 2>/dev/null
    fi
fi
chown munge:munge /etc/munge/munge.key /run/munge /var/log/munge /var/lib/munge
chmod 0400 /etc/munge/munge.key
chmod 0755 /run/munge
cp -f /etc/munge/munge.key "${SLURM_BUILD_DIR}/munge.key"
chmod 0644 "${SLURM_BUILD_DIR}/munge.key"

echo "🔐 Starting munged..."
su -s /bin/sh munge -c "/usr/sbin/munged --force"

# Deploy and publish sandbox slurm.conf and cgroup.conf
cp -f /seed/slurm.conf /etc/slurm/slurm.conf
cp -f /seed/slurm.conf "${SLURM_BUILD_DIR}/slurm.conf"
chmod 0644 /etc/slurm/slurm.conf "${SLURM_BUILD_DIR}/slurm.conf"
if [[ -f /seed/cgroup.conf ]]; then
    cp -f /seed/cgroup.conf /etc/slurm/cgroup.conf
    cp -f /seed/cgroup.conf "${SLURM_BUILD_DIR}/cgroup.conf"
    chmod 0644 /etc/slurm/cgroup.conf "${SLURM_BUILD_DIR}/cgroup.conf"
fi
chown -R slurm:slurm /var/spool/slurm /var/log/slurm /run/slurm

echo "⚡ Starting slurmctld (ClusterName=caloba-sandbox)..."
exec slurmctld -D -v
