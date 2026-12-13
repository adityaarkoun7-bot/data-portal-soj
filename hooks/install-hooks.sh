#!/usr/bin/env bash
# Pasang Git Hook post-merge ke repositori lokal/server saat ini
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
cp "${REPO_ROOT}/hooks/post-merge" "${REPO_ROOT}/.git/hooks/post-merge"
chmod +x "${REPO_ROOT}/.git/hooks/post-merge"
chmod +x "${REPO_ROOT}"/scripts/*.sh 2>/dev/null || true

echo "[OK] Git Hook post-merge aktif di ${REPO_ROOT}/.git/hooks/post-merge"
echo "     Setiap merge/pull ke branch main akan otomatis menjalankan pipeline & generate_web.sh."
