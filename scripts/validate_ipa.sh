#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IPA_PATH="${1:-${ROOT_DIR}/dist/VanChess.ipa}"

if [[ ! -f "${IPA_PATH}" ]]; then
  echo "ERROR: IPA not found at ${IPA_PATH}" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

unzip -q "${IPA_PATH}" -d "${TMP_DIR}"

APP_DIR="${TMP_DIR}/Payload/VanChess.app"
BINARY="${APP_DIR}/VanChess"
PLIST="${APP_DIR}/Info.plist"

if [[ ! -d "${APP_DIR}" ]]; then
  echo "ERROR: Missing Payload/VanChess.app in IPA" >&2
  exit 1
fi

if [[ ! -x "${BINARY}" ]]; then
  echo "ERROR: Missing executable ${BINARY}" >&2
  exit 1
fi

echo "==> Checking architecture with lipo"
LIPO_OUT="$(lipo -info "${BINARY}")"
echo "${LIPO_OUT}"
if [[ "${LIPO_OUT}" != *"arm64"* ]]; then
  echo "ERROR: Binary is not arm64" >&2
  exit 1
fi

echo "==> Checking Mach-O platform and minos with otool"
OTOOL_OUT="$(otool -l "${BINARY}")"
if echo "${OTOOL_OUT}" | grep -Eq "platform[[:space:]]+(7|IOSSIMULATOR)"; then
  echo "ERROR: Binary targets iOS Simulator, not physical iOS device" >&2
  exit 1
fi
if ! echo "${OTOOL_OUT}" | grep -Eq "platform[[:space:]]+(2|IOS)($|[[:space:]])"; then
  echo "ERROR: Binary does not target iOS device platform (LC_BUILD_VERSION platform 2 / IOS)" >&2
  exit 1
fi
if ! echo "${OTOOL_OUT}" | grep -q "minos 16.0"; then
  echo "ERROR: Binary does not specify minos 16.0" >&2
  exit 1
fi

echo "==> Checking Info.plist metadata with plutil"
BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw -o - "${PLIST}")"
VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "${PLIST}")"
MIN_OS="$(plutil -extract MinimumOSVersion raw -o - "${PLIST}")"
echo "Bundle ID: ${BUNDLE_ID}, Version: ${VERSION}, MinimumOSVersion: ${MIN_OS}"

if [[ "${BUNDLE_ID}" != "com.vanchess.game" ]]; then
  echo "ERROR: Expected bundle ID com.vanchess.game, got ${BUNDLE_ID}" >&2
  exit 1
fi

if [[ "${VERSION}" != "1.0.0" ]]; then
  echo "ERROR: Expected version 1.0.0, got ${VERSION}" >&2
  exit 1
fi

if [[ "${MIN_OS}" != "16.0" ]]; then
  echo "ERROR: Expected MinimumOSVersion 16.0, got ${MIN_OS}" >&2
  exit 1
fi

echo "==> Checking required bundle resources"
REQUIRED_ITEMS=(
  "Assets.car"
  "Data"
  "Textures"
  "Sounds"
  "Music"
  "Licenses"
)
for item in "${REQUIRED_ITEMS[@]}"; do
  if [[ ! -e "${APP_DIR}/${item}" ]]; then
    echo "ERROR: Required resource missing from app bundle: ${item}" >&2
    exit 1
  fi
  echo "  OK: ${item}"
done

IPA_SIZE="$(wc -c < "${IPA_PATH}" | tr -d ' ')"
echo "Validation PASSED (${IPA_PATH}, ${IPA_SIZE} bytes)."
