#!/usr/bin/env bash
# ==============================================================================
# LPS Sandbox Helper: install_slurm_from_build.sh
# Installs compiled slurm-*_<arch>.deb from /mnt/market_place/slurm_build when
# available (SLURM_INSTALL_MODE=build), otherwise uses preinstalled Debian APT SLURM.
# ==============================================================================
set -euo pipefail

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
SLURM_INSTALL_MODE="${SLURM_INSTALL_MODE:-build}" # build | apt
ARCH="$(dpkg --print-architecture)"

if [[ "${SLURM_INSTALL_MODE}" != "build" ]]; then
    echo "ℹ️  [SLURM] Using Debian APT SLURM ($(sinfo -V 2>/dev/null || echo installed))."
    exit 0
fi

DEB_PKG="$(find "${SLURM_BUILD_DIR}" -maxdepth 1 -name "slurm-*_${ARCH}.deb" 2>/dev/null | sort -V | tail -n 1 || true)"
if [[ -n "${DEB_PKG}" && -f "${DEB_PKG}" ]]; then
    if [[ ! -f /var/lib/lps-sandbox-slurm-deb-installed ]]; then
        echo "📦 [SLURM] Installing compiled package from slurm_build: ${DEB_PKG}"
        dpkg -i --force-overwrite "${DEB_PKG}" || apt-get install -f -y
        touch /var/lib/lps-sandbox-slurm-deb-installed
    fi
    echo "✅ [SLURM] Active compiled SLURM: $(sinfo -V 2>/dev/null || echo ready)"
else
    echo "ℹ️  [SLURM] No compiled slurm-*_${ARCH}.deb in ${SLURM_BUILD_DIR}; using preinstalled Debian APT SLURM (run 'make build-slurm' to compile 24.11.1)."
fi
