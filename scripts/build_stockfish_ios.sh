#!/usr/bin/env bash
set -euo pipefail

# Build static Stockfish 17.1 + VanChess C/C++ bridge libraries for iOS/iPadOS:
#   - build/stockfish/iphoneos/libstockfish.a        (arm64, A12-compatible ARMv8 NEON without dotprod)
#   - build/stockfish/iphonesimulator/libstockfish.a (fat arm64 + x86_64)
#
# Idempotent: skips downloading valid NNUE nets and skips rebuilding archives
# that are already newer than all source files, headers, NNUE nets, and this script.
# Pass FORCE_REBUILD=1 to force a clean rebuild.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SF_SRC="${REPO_ROOT}/ThirdParty/Stockfish/src"
BRIDGE_SRC="${REPO_ROOT}/ThirdParty/StockfishBridge/StockfishBridge.cpp"
BUILD_ROOT="${REPO_ROOT}/build/stockfish"

IOS_OUT="${BUILD_ROOT}/iphoneos/libstockfish.a"
SIM_OUT="${BUILD_ROOT}/iphonesimulator/libstockfish.a"
FORCE_REBUILD="${FORCE_REBUILD:-0}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: scripts/build_stockfish_ios.sh must be run on macOS with Xcode/xcrun installed." >&2
  exit 1
fi

JOBS="${JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || echo 4)}"

# ---------------------------------------------------------------------------
# 1. Fetch and SHA-256 verify official Stockfish NNUE networks (idempotent)
# ---------------------------------------------------------------------------
get_nnue_filename() {
  local macro="$1"
  grep "${macro}" "${SF_SRC}/evaluate.h" | grep "#define" | sed -E 's/.*(nn-[a-z0-9]{12}\.nnue).*/\1/'
}

sha256_prefix12() {
  local file="$1"
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "${file}" | cut -c 1-12
  else
    sha256sum "${file}" | cut -c 1-12
  fi
}

validate_nnue() {
  local filepath="$1"
  local filename
  filename="$(basename "${filepath}")"
  if [[ ! -f "${filepath}" ]]; then
    return 1
  fi
  local got="nn-$(sha256_prefix12 "${filepath}").nnue"
  if [[ "${got}" != "${filename}" ]]; then
    echo "warning: checksum mismatch for ${filename} (got ${got}), removing." >&2
    rm -f "${filepath}"
    return 1
  fi
  return 0
}

fetch_nnue() {
  local macro="$1"
  local filename
  filename="$(get_nnue_filename "${macro}")"
  if [[ -z "${filename}" ]]; then
    echo "error: could not parse ${macro} from ${SF_SRC}/evaluate.h" >&2
    exit 1
  fi

  local dest="${SF_SRC}/${filename}"
  if validate_nnue "${dest}"; then
    echo "[net] ${filename} already present and SHA-256 verified."
    return 0
  fi

  local tmp="${dest}.tmp.$$"
  local urls=(
    "https://tests.stockfishchess.org/api/nn/${filename}"
    "https://github.com/official-stockfish/networks/raw/master/${filename}"
  )

  for url in "${urls[@]}"; do
    echo "[net] Downloading ${filename} from ${url} ..."
    if curl -fL --retry 3 --retry-delay 2 --silent --show-error -o "${tmp}" "${url}"; then
      mv "${tmp}" "${dest}"
      if validate_nnue "${dest}"; then
        echo "[net] Downloaded and verified ${filename}."
        return 0
      fi
    else
      rm -f "${tmp}"
    fi
  done

  echo "error: failed to download and verify ${filename}" >&2
  exit 1
}

fetch_nnue EvalFileDefaultNameBig
fetch_nnue EvalFileDefaultNameSmall

# ---------------------------------------------------------------------------
# 2. Check idempotency (skip build if outputs are valid and up-to-date)
# ---------------------------------------------------------------------------
is_up_to_date() {
  local target="$1"
  if [[ "${FORCE_REBUILD}" == "1" || ! -s "${target}" ]]; then
    return 1
  fi
  if ! xcrun lipo -info "${target}" >/dev/null 2>&1; then
    return 1
  fi
  if [[ "${BASH_SOURCE[0]}" -nt "${target}" || "${BRIDGE_SRC}" -nt "${target}" || "${REPO_ROOT}/VanChess/Engine/StockfishBridge.h" -nt "${target}" ]]; then
    return 1
  fi
  if find "${SF_SRC}" \( -name '*.cpp' -o -name '*.h' -o -name '*.nnue' \) -newer "${target}" -print -quit | grep -q .; then
    return 1
  fi
  return 0
}

if is_up_to_date "${IOS_OUT}" && is_up_to_date "${SIM_OUT}"; then
  echo "[build] Stockfish iOS/Simulator libraries are already up-to-date."
  xcrun lipo -info "${IOS_OUT}"
  xcrun lipo -info "${SIM_OUT}"
  exit 0
fi

# ---------------------------------------------------------------------------
# 3. Enumerate sources (every Stockfish .cpp except main.cpp + bridge .cpp)
# ---------------------------------------------------------------------------
SOURCES=()
while IFS= read -r relpath; do
  SOURCES+=("${relpath}")
done < <(cd "${SF_SRC}" && find . -name '*.cpp' ! -name 'main.cpp' | sed 's|^\./||' | sort)
SOURCES+=("${BRIDGE_SRC}")

echo "[build] Compiling ${#SOURCES[@]} translation units with ${JOBS} parallel jobs..."

# ---------------------------------------------------------------------------
# 4. Helper to compile a single (sdk, arch) slice and archive into a static lib
# ---------------------------------------------------------------------------
build_slice() {
  local sdk="$1"
  local arch="$2"
  local min_ver_flag="$3"
  local arch_flags="$4"
  local out_lib="$5"

  local slice_dir="${BUILD_ROOT}/obj/${sdk}-${arch}"
  rm -rf "${slice_dir}"
  mkdir -p "${slice_dir}" "$(dirname "${out_lib}")"

  local cxx
  cxx="$(xcrun --sdk "${sdk}" --find clang++)"
  local sysroot
  sysroot="$(xcrun --sdk "${sdk}" --show-sdk-path)"

  echo "[build] Slice ${sdk} (${arch}) ..."

  # Export variables for xargs worker subshells
  export SF_SRC_DIR="${SF_SRC}"
  export SLICE_OBJ_DIR="${slice_dir}"
  export SLICE_CXX="${cxx}"
  export SLICE_SYSROOT="${sysroot}"
  export SLICE_ARCH="${arch}"
  export SLICE_MIN_VER="${min_ver_flag}"
  export SLICE_ARCH_FLAGS="${arch_flags}"

  # Compile from within SF_SRC so INCBIN resolves EvalFileDefaultNameBig/Small cleanly.
  printf '%s\0' "${SOURCES[@]}" | xargs -0 -n 1 -P "${JOBS}" bash -c '
    set -euo pipefail
    src="$1"
    if [[ "${src}" == /* ]]; then
      src_abs="${src}"
      obj_name="bridge__$(basename "${src}" .cpp).o"
    else
      src_abs="${SF_SRC_DIR}/${src}"
      obj_name="${src//\//__}"
      obj_name="${obj_name%.cpp}.o"
    fi
    obj_path="${SLICE_OBJ_DIR}/${obj_name}"

    cd "${SF_SRC_DIR}"
    # shellcheck disable=SC2086
    "${SLICE_CXX}" \
      -isysroot "${SLICE_SYSROOT}" \
      -arch "${SLICE_ARCH}" \
      "${SLICE_MIN_VER}" \
      -std=c++17 \
      -O3 \
      -funroll-loops \
      -DNDEBUG \
      -fno-exceptions \
      -DUSE_PTHREADS \
      -DIS_64BIT \
      -DUSE_POPCNT \
      ${SLICE_ARCH_FLAGS} \
      -I"${SF_SRC_DIR}" \
      -Wa,-I"${SF_SRC_DIR}" \
      -c "${src_abs}" \
      -o "${obj_path}"
  ' _

  local objs=()
  while IFS= read -r obj; do
    objs+=("${obj}")
  done < <(find "${slice_dir}" -name '*.o' | sort)

  xcrun libtool -static -o "${out_lib}" "${objs[@]}"
  echo "[build] Archived ${out_lib} (${#objs[@]} objects)"
}

# ---------------------------------------------------------------------------
# 5. Build iphoneos (arm64) and iphonesimulator (arm64 + x86_64 fat library)
# ---------------------------------------------------------------------------
# ARMv8 NEON without dotprod (-DUSE_NEON=8, no -DUSE_NEON_DOTPROD):
# compatible with A12 Bionic (iPad 8th gen) and all newer Apple Silicon iPads.
ARM64_FLAGS="-DUSE_NEON=8"

# Simulator x86_64: standard SSE4.1 + POPCNT supported on all Xcode 16 Intel/Rosetta hosts.
SIM_X86_64_FLAGS="-DUSE_SSE2 -DUSE_SSSE3 -DUSE_SSE41 -msse -msse2 -msse3 -mssse3 -msse4.1 -mpopcnt"

build_slice "iphoneos" "arm64" "-miphoneos-version-min=16.0" "${ARM64_FLAGS}" "${IOS_OUT}"

SIM_ARM64_LIB="${BUILD_ROOT}/obj/libstockfish-sim-arm64.a"
SIM_X86_64_LIB="${BUILD_ROOT}/obj/libstockfish-sim-x86_64.a"

build_slice "iphonesimulator" "arm64" "-mios-simulator-version-min=16.0" "${ARM64_FLAGS}" "${SIM_ARM64_LIB}"
build_slice "iphonesimulator" "x86_64" "-mios-simulator-version-min=16.0" "${SIM_X86_64_FLAGS}" "${SIM_X86_64_LIB}"

mkdir -p "$(dirname "${SIM_OUT}")"
xcrun lipo -create "${SIM_ARM64_LIB}" "${SIM_X86_64_LIB}" -output "${SIM_OUT}"

echo "[build] Done:"
xcrun lipo -info "${IOS_OUT}"
xcrun lipo -info "${SIM_OUT}"
