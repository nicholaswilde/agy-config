#!/usr/bin/env bash
# ==============================================================================
# migrate-enstow.sh: Migrate legacy GNU Stow ~/.gemini symlink to enstow.
# Moves runtime-only Antigravity state out of agy/.gemini/ into a real
# ~/.gemini/ directory, copies app-owned configs, then applies enstow symlinks.
# Run outside any active agy session.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${REPO_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
SRC_GEMINI="${REPO_DIR}/agy/.gemini"
DST_GEMINI="${HOME}/.gemini"

if [[ "${SKIP_AGY_CHECK:-0}" != "1" ]] && pgrep -x agy >/dev/null 2>&1; then
  echo "Error: agy is currently running. Exit all agy sessions first." >&2
  exit 1
fi

if [[ ! -L "${DST_GEMINI}" ]]; then
  echo "Error: ${DST_GEMINI} is not a symlink (already migrated or not GNU Stow)." >&2
  exit 1
fi

RESOLVED_TARGET="$(readlink -f "${DST_GEMINI}")"
RESOLVED_SOURCE="$(readlink -f "${SRC_GEMINI}")"
if [[ "${RESOLVED_TARGET}" != "${RESOLVED_SOURCE}" ]]; then
  echo "Error: ${DST_GEMINI} points to ${RESOLVED_TARGET}, expected ${RESOLVED_SOURCE}." >&2
  exit 1
fi

command -v enstow >/dev/null 2>&1 || {
  echo "Error: enstow not found in PATH. Run 'task deps' first." >&2
  exit 1
}

echo "Replacing symlink ${DST_GEMINI} with real directory..."
rm "${DST_GEMINI}"
mkdir -p "${DST_GEMINI}/antigravity-cli" "${DST_GEMINI}/config"

shopt -s dotglob nullglob

# 1. Move top-level context-mode runtime state
if [[ -e "${SRC_GEMINI}/context-mode" || -L "${SRC_GEMINI}/context-mode" ]]; then
  mv "${SRC_GEMINI}/context-mode" "${DST_GEMINI}/"
fi

# 2. Move runtime state under antigravity-cli/ and copy app-owned settings.json
if [[ -d "${SRC_GEMINI}/antigravity-cli" ]]; then
  for item in "${SRC_GEMINI}/antigravity-cli/"*; do
    [[ "$(basename "${item}")" == "settings.json" ]] && continue
    mv "${item}" "${DST_GEMINI}/antigravity-cli/"
  done
  if [[ -f "${SRC_GEMINI}/antigravity-cli/settings.json" ]]; then
    cp -a "${SRC_GEMINI}/antigravity-cli/settings.json" "${DST_GEMINI}/antigravity-cli/settings.json"
  fi
fi

# 3. Move runtime state under config/ and copy app-owned config.json
for name in plugins projects import_manifest.json .migrated; do
  src="${SRC_GEMINI}/config/${name}"
  if [[ -e "${src}" || -L "${src}" ]]; then
    mv "${src}" "${DST_GEMINI}/config/"
  fi
done
if [[ -f "${SRC_GEMINI}/config/config.json" ]]; then
  cp -a "${SRC_GEMINI}/config/config.json" "${DST_GEMINI}/config/config.json"
fi

# 4. Apply enstow symlinks and verify health
echo "Applying enstow symlinks..."
cd "${REPO_DIR}"
enstow apply
enstow status --check
enstow doctor

echo "Migration complete."
