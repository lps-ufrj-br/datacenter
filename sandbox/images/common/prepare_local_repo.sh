#!/usr/bin/env bash
# ==============================================================================
# LPS Sandbox Helper: prepare_local_repo.sh
# Snapshots a read-only mounted workspace repo (including uncommitted local edits!)
# into a clean local Git origin at /var/tmp/origin/<name> so `play tools update`
# can exercise real `git clone` / `git fetch` / `git pull --ff-only origin main`
# without needing a GitHub push or touching the host workspace.
# ==============================================================================
set -euo pipefail

NAME="${1:?Usage: prepare_local_repo.sh <name> <src_dir>}"
SRC_DIR="${2:?Usage: prepare_local_repo.sh <name> <src_dir>}"
ORIGIN_DIR="/var/tmp/origin/${NAME}"

if [[ ! -d "${SRC_DIR}" ]]; then
    echo "ℹ️  [Repo] Source mount ${SRC_DIR} not present; skipping local origin for '${NAME}'."
    exit 0
fi

rm -rf "${ORIGIN_DIR}"
mkdir -p "${ORIGIN_DIR}"

# Copy working tree without submodule .git gitlink or caches
tar -C "${SRC_DIR}" --exclude='.git' --exclude='__pycache__' --exclude='.venv' -cf - . \
    | tar -C "${ORIGIN_DIR}" -xf -

git -C "${ORIGIN_DIR}" init -q -b main
git -C "${ORIGIN_DIR}" config user.name "LPS Sandbox"
git -C "${ORIGIN_DIR}" config user.email "sandbox@lps.ufrj.br"
git -C "${ORIGIN_DIR}" add -A
git -C "${ORIGIN_DIR}" commit -q -m "sandbox local snapshot (${NAME})"
echo "✅ [Repo] Prepared local Git origin at file://${ORIGIN_DIR} (branch: main)"
