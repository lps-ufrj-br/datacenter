#!/usr/bin/env bash
set -euo pipefail

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
SLURM_VERSION="${SLURM_VERSION:-24.11.1}"
PKG_RELEASE="${PKG_RELEASE:-1.0}"
ARCH="$(dpkg --print-architecture)"
JOBS="${BUILD_JOBS:-$(nproc 2>/dev/null || echo 4)}"

PKG_NAME="slurm-${SLURM_VERSION}"
DEB_FILE="${SLURM_BUILD_DIR}/${PKG_NAME}_${PKG_RELEASE}_${ARCH}.deb"

mkdir -p "${SLURM_BUILD_DIR}"

if [[ -f "${DEB_FILE}" && "${FORCE_REBUILD:-false}" != "true" ]]; then
    echo "✅ Cached SLURM package already exists: ${DEB_FILE} (set FORCE_REBUILD=true to recompile)."
    exit 0
fi

cd "${SLURM_BUILD_DIR}"
TARBALL="slurm-${SLURM_VERSION}.tar.bz2"
if [[ ! -f "${TARBALL}" ]]; then
    echo "📥 Downloading https://download.schedmd.com/slurm/${TARBALL}..."
    wget -q --show-progress "https://download.schedmd.com/slurm/${TARBALL}"
fi

SRC_DIR="slurm-${SLURM_VERSION}"
if [[ ! -d "${SRC_DIR}" ]]; then
    echo "📂 Extracting ${TARBALL}..."
    tar -xjf "${TARBALL}"
fi

cd "${SRC_DIR}"
STAGE_DIR="${SLURM_BUILD_DIR}/build-${ARCH}"
rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}"

MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH)"
echo "⚙️  Configuring SLURM ${SLURM_VERSION} (${ARCH} / ${MULTIARCH})..."
./configure \
    --prefix=/usr \
    --sysconfdir=/etc/slurm \
    --enable-pam \
    --with-pam_dir="/lib/${MULTIARCH}/security/" \
    --without-shared-libslurm

echo "🔨 Compiling SLURM with ${JOBS} parallel jobs..."
make -j"${JOBS}"
make DESTDIR="${STAGE_DIR}" install
make -C contribs/pam_slurm_adopt DESTDIR="${STAGE_DIR}" install || true

echo "📦 Packaging ${DEB_FILE} via fpm..."
fpm -s dir -t deb \
    -a "${ARCH}" \
    -v "${PKG_RELEASE}" \
    -n "${PKG_NAME}" \
    -C "${STAGE_DIR}" \
    --force \
    -p "${DEB_FILE}" \
    .

ls -lh "${DEB_FILE}"
echo "🎉 Built SLURM package successfully: ${DEB_FILE}"
