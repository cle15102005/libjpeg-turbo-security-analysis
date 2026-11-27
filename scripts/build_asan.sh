#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="/workspace"
TARGETS_DIR="${ROOT_DIR}/targets"
BUILD_DIR="${ROOT_DIR}/build"
LOGS_DIR="${ROOT_DIR}/results/poc_verify_logs"

mkdir -p "${TARGETS_DIR}" "${BUILD_DIR}" "${LOGS_DIR}"

# 1. Download libjpeg-turbo v2.0.1 and v2.1.5 if not present
cd "${TARGETS_DIR}"
if [ ! -d "libjpeg-turbo-2.0.1" ]; then
    echo "[*] Downloading libjpeg-turbo 2.0.1..."
    wget -q https://github.com/libjpeg-turbo/libjpeg-turbo/archive/refs/tags/2.0.1.tar.gz -O 2.0.1.tar.gz
    tar -xzf 2.0.1.tar.gz
fi

if [ ! -d "libjpeg-turbo-2.1.5" ]; then
    echo "[*] Downloading libjpeg-turbo 2.1.5..."
    wget -q https://github.com/libjpeg-turbo/libjpeg-turbo/archive/refs/tags/2.1.5.tar.gz -O 2.1.5.tar.gz
    tar -xzf 2.1.5.tar.gz
fi

# 2. Verify ChangeLog.md for target CVEs
echo "[*] Checking ChangeLog.md in v2.1.5 for target CVEs..."
grep -iE "14498|13790|46822|CVE-" "${TARGETS_DIR}/libjpeg-turbo-2.1.5/ChangeLog.md" \
    > "${LOGS_DIR}/changelog_check.txt" || true
echo "    Saved to ${LOGS_DIR}/changelog_check.txt"

# Helper to find cjpeg binary name (cjpeg-static or cjpeg)
copy_cjpeg_bin() {
    local bdir="$1"
    local dest="$2"
    if [ -f "${bdir}/cjpeg-static" ]; then
        cp "${bdir}/cjpeg-static" "${dest}"
    elif [ -f "${bdir}/cjpeg" ]; then
        cp "${bdir}/cjpeg" "${dest}"
    else
        echo "[!] Error: cjpeg binary not found in ${bdir}"
        exit 1
    fi
}

# 3. Build Baseline ASan + UBSan (v2.0.1 and v2.1.5)
echo "[*] Building v2.0.1 Baseline (ASan + UBSan)..."
mkdir -p "${BUILD_DIR}/v201_asan" && cd "${BUILD_DIR}/v201_asan"
CC=clang CXX=clang++ \
CFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
CXXFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
cmake "${TARGETS_DIR}/libjpeg-turbo-2.0.1" -DENABLE_SHARED=0
make -j"$(nproc)"
copy_cjpeg_bin "${BUILD_DIR}/v201_asan" "${BUILD_DIR}/cjpeg_v201_asan"

echo "[*] Building v2.1.5 Patched Baseline (ASan + UBSan)..."
mkdir -p "${BUILD_DIR}/v215_asan" && cd "${BUILD_DIR}/v215_asan"
CC=clang CXX=clang++ \
CFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
CXXFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
cmake "${TARGETS_DIR}/libjpeg-turbo-2.1.5" -DENABLE_SHARED=0
make -j"$(nproc)"
copy_cjpeg_bin "${BUILD_DIR}/v215_asan" "${BUILD_DIR}/cjpeg_v215_asan"

# 4. Build AFL++ LTO + ASan + UBSan (v2.0.1)
echo "[*] Building v2.0.1 AFL++ LTO + ASan + UBSan..."
mkdir -p "${BUILD_DIR}/v201_afl_asan" && cd "${BUILD_DIR}/v201_afl_asan"
AFL_USE_ASAN=1 AFL_USE_UBSAN=1 CC=afl-clang-lto CXX=afl-clang-lto++ \
cmake "${TARGETS_DIR}/libjpeg-turbo-2.0.1" -DENABLE_SHARED=0
make -j"$(nproc)"
copy_cjpeg_bin "${BUILD_DIR}/v201_afl_asan" "${BUILD_DIR}/cjpeg_v201_afl"

# 5. Build AFL++ CMPLOG (v2.0.1, without ASan for speed)
echo "[*] Building v2.0.1 AFL++ CMPLOG..."
mkdir -p "${BUILD_DIR}/v201_cmplog" && cd "${BUILD_DIR}/v201_cmplog"
AFL_LLVM_CMPLOG=1 CC=afl-clang-lto CXX=afl-clang-lto++ \
cmake "${TARGETS_DIR}/libjpeg-turbo-2.0.1" -DENABLE_SHARED=0
make -j"$(nproc)"
copy_cjpeg_bin "${BUILD_DIR}/v201_cmplog" "${BUILD_DIR}/cjpeg_v201_cmplog"

# 6. Build LLVM Coverage Binary (cjpeg_cov)
echo "[*] Building v2.0.1 Coverage Binary (cjpeg_cov)..."
mkdir -p "${BUILD_DIR}/v201_cov" && cd "${BUILD_DIR}/v201_cov"
CC=clang CXX=clang++ \
CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0 -g" \
CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0 -g" \
cmake "${TARGETS_DIR}/libjpeg-turbo-2.0.1" -DENABLE_SHARED=0
make -j"$(nproc)"
copy_cjpeg_bin "${BUILD_DIR}/v201_cov" "${BUILD_DIR}/cjpeg_cov"

echo "[+] All binaries built successfully in ${BUILD_DIR}:"
ls -lh "${BUILD_DIR}"/cjpeg_*
