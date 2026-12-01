#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RAW_APP_PATH="${1:-${ROOT_DIR}/build/DerivedData/Build/Products/Release-iphoneos/VanChess.app}"
RAW_DIST_DIR="${2:-${ROOT_DIR}/dist}"

if [[ ! -d "${RAW_APP_PATH}" ]]; then
  echo "ERROR: App bundle not found at ${RAW_APP_PATH}" >&2
  exit 1
fi

APP_PATH="$(cd "${RAW_APP_PATH}" && pwd)"
mkdir -p "${RAW_DIST_DIR}"
DIST_DIR="$(cd "${RAW_DIST_DIR}" && pwd)"
IPA_PATH="${DIST_DIR}/VanChess.ipa"
SHA_PATH="${DIST_DIR}/SHA256.txt"

STAGING_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGING_DIR}"' EXIT

mkdir -p "${STAGING_DIR}/Payload"
ditto "${APP_PATH}" "${STAGING_DIR}/Payload/VanChess.app"

rm -f "${IPA_PATH}"
(
  cd "${STAGING_DIR}"
  zip -qry "${IPA_PATH}" Payload
)

if command -v shasum >/dev/null 2>&1; then
  (cd "${DIST_DIR}" && shasum -a 256 "VanChess.ipa") > "${SHA_PATH}"
else
  (cd "${DIST_DIR}" && sha256sum "VanChess.ipa") > "${SHA_PATH}"
fi

echo "Packaged IPA: ${IPA_PATH}"
cat "${SHA_PATH}"
