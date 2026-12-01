#!/usr/bin/env bash
set -euo pipefail

# Builds Stockfish 17.1 (all .cpp except main.cpp) + StockfishBridge.cpp +
# ThirdParty/StockfishBridge/tests/bridge_test.cpp on the Linux host and runs
# the integration test suite.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SF_SRC="${REPO_ROOT}/ThirdParty/Stockfish/src"
BRIDGE_SRC="${REPO_ROOT}/ThirdParty/StockfishBridge/StockfishBridge.cpp"
TEST_SRC="${REPO_ROOT}/ThirdParty/StockfishBridge/tests/bridge_test.cpp"
BUILD_DIR="${REPO_ROOT}/build/stockfish-linux-test"
OBJ_DIR="${BUILD_DIR}/obj"
BIN_PATH="${BUILD_DIR}/bridge_test"

CXX="${CXX:-$(command -v clang++ || command -v g++)}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"

# ---------------------------------------------------------------------------
# 1. Fetch and SHA-256 verify official Stockfish NNUE networks (idempotent)
# ---------------------------------------------------------------------------
get_nnue_filename() {
  local macro="$1"
  grep "${macro}" "${SF_SRC}/evaluate.h" | grep "#define" | sed -E 's/.*(nn-[a-z0-9]{12}\.nnue).*/\1/'
}

validate_nnue() {
  local filepath="$1"
  local filename
  filename="$(basename "${filepath}")"
  if [[ ! -f "${filepath}" ]]; then
    return 1
  fi
  local got="nn-$(sha256sum "${filepath}" | cut -c 1-12).nnue"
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
# 2. Detect host CPU flags (x86_64 or aarch64)
# ---------------------------------------------------------------------------
HOST_ARCH="$(uname -m)"
ARCH_FLAGS="-DIS_64BIT -DUSE_PTHREADS"
if [[ "${HOST_ARCH}" == "x86_64" ]]; then
  ARCH_FLAGS+=" -DUSE_POPCNT -DUSE_SSE2 -DUSE_SSSE3 -DUSE_SSE41 -msse -msse2 -msse3 -mssse3 -msse4.1 -mpopcnt"
elif [[ "${HOST_ARCH}" == "aarch64" || "${HOST_ARCH}" == "arm64" ]]; then
  ARCH_FLAGS+=" -DUSE_POPCNT -DUSE_NEON=8"
fi

# ---------------------------------------------------------------------------
# 3. Compile Stockfish + bridge + test binary
# ---------------------------------------------------------------------------
mkdir -p "${OBJ_DIR}"

SOURCES=()
while IFS= read -r relpath; do
  SOURCES+=("${relpath}")
done < <(cd "${SF_SRC}" && find . -name '*.cpp' ! -name 'main.cpp' | sed 's|^\./||' | sort)
SOURCES+=("${BRIDGE_SRC}")
SOURCES+=("${TEST_SRC}")

echo "[linux-test] Compiling ${#SOURCES[@]} files with ${CXX} (${HOST_ARCH}, ${JOBS} jobs)..."

export SF_SRC_DIR="${SF_SRC}"
export LINUX_OBJ_DIR="${OBJ_DIR}"
export LINUX_CXX="${CXX}"
export LINUX_ARCH_FLAGS="${ARCH_FLAGS}"

printf '%s\0' "${SOURCES[@]}" | xargs -0 -n 1 -P "${JOBS}" bash -c '
  set -euo pipefail
  src="$1"
  if [[ "${src}" == /* ]]; then
    src_abs="${src}"
    obj_name="ext__$(basename "${src}" .cpp).o"
  else
    src_abs="${SF_SRC_DIR}/${src}"
    obj_name="${src//\//__}"
    obj_name="${obj_name%.cpp}.o"
  fi
  obj_path="${LINUX_OBJ_DIR}/${obj_name}"

  # Incremental rebuild per object file
  if [[ -f "${obj_path}" && "${obj_path}" -nt "${src_abs}" ]]; then
    exit 0
  fi

  cd "${SF_SRC_DIR}"
  # shellcheck disable=SC2086
  "${LINUX_CXX}" \
    -std=c++17 \
    -O2 \
    -DNDEBUG \
    -fno-exceptions \
    ${LINUX_ARCH_FLAGS} \
    -I"${SF_SRC_DIR}" \
    -Wa,-I"${SF_SRC_DIR}" \
    -c "${src_abs}" \
    -o "${obj_path}"
' _

OBJS=()
while IFS= read -r obj; do
  OBJS+=("${obj}")
done < <(find "${OBJ_DIR}" -name '*.o' | sort)

echo "[linux-test] Linking ${BIN_PATH}..."
"${CXX}" -std=c++17 -O2 "${OBJS[@]}" -lpthread -o "${BIN_PATH}"

echo "[linux-test] Running ${BIN_PATH}..."
"${BIN_PATH}"
