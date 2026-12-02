#!/usr/bin/env bash
# Build TV2 API reproducers, AFL++ harnesses, HonggFuzz harnesses, and -O0 llvm-cov binaries
# for libjpeg-turbo v1.5.90 (vulnerable) and v2.1.5.1 (patched).
set -euo pipefail

ROOT_DIR="${ROOT_DIR:-/workspace}"
TARGETS_DIR="${ROOT_DIR}/targets"
TV2_DIR="${ROOT_DIR}/tv2"
BUILD_DIR="${TV2_DIR}/build"
HARNESS_DIR="${TV2_DIR}/harness"
HFUZZ_DIR="${HFUZZ_DIR:-/opt/honggfuzz}"

mkdir -p "${TARGETS_DIR}" "${BUILD_DIR}"

cd "${TARGETS_DIR}"
if [ ! -d "libjpeg-turbo-1.5.90" ]; then
    echo "[*] Downloading libjpeg-turbo 1.5.90..."
    wget -q https://github.com/libjpeg-turbo/libjpeg-turbo/archive/refs/tags/1.5.90.tar.gz -O 1.5.90.tar.gz
    tar -xzf 1.5.90.tar.gz
fi

if [ ! -d "libjpeg-turbo-2.1.5.1" ]; then
    echo "[*] Downloading libjpeg-turbo 2.1.5.1..."
    wget -q https://github.com/libjpeg-turbo/libjpeg-turbo/archive/refs/tags/2.1.5.1.tar.gz -O 2.1.5.1.tar.gz
    tar -xzf 2.1.5.1.tar.gz
fi

# 1. Build ASan+UBSan static libs and reproducers (v1.5.90 & v2.1.5.1)
for ver_tag in "1.5.90:v1590" "2.1.5.1:v2151"; do
    VER="${ver_tag%%:*}"
    TAG="${ver_tag##*:}"
    BDIR="${BUILD_DIR}/lib_${TAG}_asan"
    echo "[*] Building ${VER} ASan+UBSan static libs..."
    mkdir -p "${BDIR}" && cd "${BDIR}"
    CC=clang CXX=clang++ \
    CFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
    CXXFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
    cmake "${TARGETS_DIR}/libjpeg-turbo-${VER}" -DENABLE_SHARED=0 -DWITH_SIMD=0 -DWITH_TURBOJPEG=1
    make -j"$(nproc)" turbojpeg-static jpeg-static

    INC_FLAGS="-I${TARGETS_DIR}/libjpeg-turbo-${VER} -I${BDIR}"
    ASAN_FLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
    clang ${ASAN_FLAGS} ${INC_FLAGS} "${HARNESS_DIR}/repro_tjloadimage.c" \
        "${BDIR}/libturbojpeg.a" -lm -o "${BUILD_DIR}/repro_tjloadimage_${TAG}"
    clang ${ASAN_FLAGS} ${INC_FLAGS} "${HARNESS_DIR}/repro_skip_scanlines.c" \
        "${BDIR}/libjpeg.a" -lm -o "${BUILD_DIR}/repro_skip_scanlines_${TAG}"
done

# 2. Build v1.5.90 AFL++ LTO + ASan + UBSan harnesses
echo "[*] Building v1.5.90 AFL++ API harnesses..."
BDIR_AFL="${BUILD_DIR}/lib_v1590_afl"
mkdir -p "${BDIR_AFL}" && cd "${BDIR_AFL}"
AFL_USE_ASAN=1 AFL_USE_UBSAN=1 CC=afl-clang-lto CXX=afl-clang-lto++ \
cmake "${TARGETS_DIR}/libjpeg-turbo-1.5.90" -DENABLE_SHARED=0 -DWITH_SIMD=0 -DWITH_TURBOJPEG=1
make -j"$(nproc)" turbojpeg-static jpeg-static

INC_AFL="-I${TARGETS_DIR}/libjpeg-turbo-1.5.90 -I${BDIR_AFL}"
AFL_USE_ASAN=1 AFL_USE_UBSAN=1 afl-clang-lto -g -O1 ${INC_AFL} \
    "${HARNESS_DIR}/persistent_harness.c" "${BDIR_AFL}/libturbojpeg.a" -lm \
    -o "${BUILD_DIR}/afl_tjloadimage_v1590"
AFL_USE_ASAN=1 AFL_USE_UBSAN=1 afl-clang-lto -g -O1 ${INC_AFL} \
    "${HARNESS_DIR}/persistent_decompress_harness.c" "${BDIR_AFL}/libturbojpeg.a" -lm \
    -o "${BUILD_DIR}/afl_tjdecompress2_v1590"
AFL_USE_ASAN=1 AFL_USE_UBSAN=1 afl-clang-lto -g -O1 ${INC_AFL} \
    "${HARNESS_DIR}/persistent_skip_scanlines_harness.c" "${BDIR_AFL}/libjpeg.a" -lm \
    -o "${BUILD_DIR}/afl_skip_scanlines_v1590"

# 3. Build v1.5.90 HonggFuzz harnesses
if command -v hfuzz-clang >/dev/null 2>&1; then
    echo "[*] Building v1.5.90 HonggFuzz API harnesses..."
    BDIR_HF="${BUILD_DIR}/lib_v1590_hfuzz"
    mkdir -p "${BDIR_HF}" && cd "${BDIR_HF}"
    CC=hfuzz-clang CXX=hfuzz-clang++ \
    CFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
    CXXFLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1" \
    cmake "${TARGETS_DIR}/libjpeg-turbo-1.5.90" -DENABLE_SHARED=0 -DWITH_SIMD=0 -DWITH_TURBOJPEG=1
    make -j"$(nproc)" turbojpeg-static jpeg-static

    INC_HF="-I${TARGETS_DIR}/libjpeg-turbo-1.5.90 -I${BDIR_HF} -I${HFUZZ_DIR}/libhfuzz -I${HFUZZ_DIR}/includes"
    HF_FLAGS="-DUSE_HONGGFUZZ -fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
    hfuzz-clang ${HF_FLAGS} ${INC_HF} "${HARNESS_DIR}/persistent_harness.c" \
        "${BDIR_HF}/libturbojpeg.a" -lm -o "${BUILD_DIR}/hfuzz_tjloadimage_v1590"
    hfuzz-clang ${HF_FLAGS} ${INC_HF} "${HARNESS_DIR}/persistent_decompress_harness.c" \
        "${BDIR_HF}/libturbojpeg.a" -lm -o "${BUILD_DIR}/hfuzz_tjdecompress2_v1590"
    hfuzz-clang ${HF_FLAGS} ${INC_HF} "${HARNESS_DIR}/persistent_skip_scanlines_harness.c" \
        "${BDIR_HF}/libjpeg.a" -lm -o "${BUILD_DIR}/hfuzz_skip_scanlines_v1590"
else
    echo "[!] hfuzz-clang not found in PATH — skipping HonggFuzz build (build with docker/Dockerfile.tv2)"
fi

# 4. Build v1.5.90 LLVM Coverage replay binaries (-O0 to match TV1!)
echo "[*] Building v1.5.90 LLVM Coverage replay binaries (-O0)..."
BDIR_COV="${BUILD_DIR}/lib_v1590_cov"
mkdir -p "${BDIR_COV}" && cd "${BDIR_COV}"
CC=clang CXX=clang++ \
CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0 -g" \
CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0 -g" \
cmake "${TARGETS_DIR}/libjpeg-turbo-1.5.90" -DENABLE_SHARED=0 -DWITH_SIMD=0 -DWITH_TURBOJPEG=1
make -j"$(nproc)" turbojpeg-static jpeg-static

INC_COV="-I${TARGETS_DIR}/libjpeg-turbo-1.5.90 -I${BDIR_COV}"
COV_FLAGS="-DSTANDALONE_REPLAY -fprofile-instr-generate -fcoverage-mapping -O0 -g"
clang ${COV_FLAGS} ${INC_COV} "${HARNESS_DIR}/persistent_harness.c" \
    "${BDIR_COV}/libturbojpeg.a" -lm -o "${BUILD_DIR}/cov_tjloadimage_v1590"
clang ${COV_FLAGS} ${INC_COV} "${HARNESS_DIR}/persistent_decompress_harness.c" \
    "${BDIR_COV}/libturbojpeg.a" -lm -o "${BUILD_DIR}/cov_tjdecompress2_v1590"
clang ${COV_FLAGS} ${INC_COV} "${HARNESS_DIR}/persistent_skip_scanlines_harness.c" \
    "${BDIR_COV}/libjpeg.a" -lm -o "${BUILD_DIR}/cov_skip_scanlines_v1590"

echo "[+] TV2 binaries built in ${BUILD_DIR}:"
ls -lh "${BUILD_DIR}"/*_v1590* "${BUILD_DIR}"/*_v2151*
