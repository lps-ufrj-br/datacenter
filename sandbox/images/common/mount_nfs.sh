#!/usr/bin/env bash
# ==============================================================================
# LPS Sandbox Helper: mount_nfs.sh
# Attempts live NFSv4 mount from sandbox-nfs (172.28.147.202:2049), with clean
# fallback to shared Docker volumes when kernel NFS mount is blocked by runtime.
# ==============================================================================
set -euo pipefail

NFS_HOST="${NFS_HOST:-172.28.147.202}"
NFS_MODE="${SANDBOX_NFS_MODE:-auto}" # auto | nfs4 | volume

mkdir -p /mnt/market_place /home /mnt/shared/storage03/projects

if [[ "${NFS_MODE}" == "volume" ]]; then
    echo "💾 [Storage] Using shared Docker volumes directly (SANDBOX_NFS_MODE=volume)."
    exit 0
fi

# Wait briefly for sandbox-nfs port 2049
for _ in $(seq 1 15); do
    if (echo >/dev/tcp/"${NFS_HOST}"/2049) 2>/dev/null; then
        break
    fi
    sleep 1
done

mount_one() {
    local export_path="$1"
    local target_path="$2"
    if mountpoint -q "${target_path}" 2>/dev/null; then
        # Already a mountpoint (either NFS or Docker volume); try NFS over it only if not nfs4 yet
        if findmnt -n -o FSTYPE "${target_path}" 2>/dev/null | grep -qi "nfs"; then
            return 0
        fi
    fi
    mount -t nfs4 -o proto=tcp,port=2049,timeo=20,retrans=2 "${NFS_HOST}:${export_path}" "${target_path}" 2>/dev/null
}

if mount_one "/volume1/market_place" "/mnt/market_place" \
   && mount_one "/volume1/homes" "/home" \
   && mount_one "/shares/projects" "/mnt/shared/storage03/projects"; then
    echo "✅ [Storage] Mounted live NFSv4 exports from ${NFS_HOST}:2049!"
else
    if [[ "${NFS_MODE}" == "nfs4" ]]; then
        echo "❌ [Storage] Strict NFSv4 mount failed (SANDBOX_NFS_MODE=nfs4)!" >&2
        exit 1
    fi
    echo "ℹ️  [Storage] Using shared Docker volume fallback (NFSv4 kernel mount unavailable in runtime)."
fi
