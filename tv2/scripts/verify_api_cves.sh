#!/usr/bin/env bash
# Verify TV2 API CVEs (v1.5.90 MUST crash, v2.1.5.1 MUST stay clean).
set -euo pipefail

ROOT_DIR="${ROOT_DIR:-/workspace}"
TV2_DIR="${ROOT_DIR}/tv2"
BUILD_DIR="${TV2_DIR}/build"
POC_DIR="${TV2_DIR}/seeds/poc_targeted"
LOGS_DIR="${TV2_DIR}/results/poc_verify_logs"

mkdir -p "${LOGS_DIR}"

if [ ! -f "${POC_DIR}/poc_cve_2018_1152.bmp" ]; then
    python3 "${TV2_DIR}/scripts/generate_tv2_seeds_and_pocs.py" --root "${ROOT_DIR}"
fi

echo "=== TV2 API Baseline PoC Verification (v1.5.90 vs v2.1.5.1) ==="
printf "%-28s | %-18s | %-24s | %-24s\n" "PoC / CVE" "API / Arg" "v1.5.90 Result" "v2.1.5.1 Result"
printf "%-28s-+-%-18s-+-%-24s-+-%-24s\n" "----------------------------" "------------------" "------------------------" "------------------------"

check_repro() {
    local label="$1"
    local bin_base="$2"
    local input_file="$3"
    local extra_arg="$4"
    local log_1590="${LOGS_DIR}/v1590_${label}.log"
    local log_2151="${LOGS_DIR}/v2151_${label}.log"

    if [ ! -f "${input_file}" ]; then
        printf "%-28s | %-18s | %-24s | %-24s\n" "${label}" "${extra_arg}" "SKIP (missing file)" "SKIP (missing file)"
        return 0
    fi

    set +e
    ASAN_OPTIONS=detect_leaks=0 timeout 5 "${BUILD_DIR}/${bin_base}_v1590" "${input_file}" "${extra_arg}" > "${log_1590}" 2>&1
    local rc_1590=$?
    ASAN_OPTIONS=detect_leaks=0 timeout 5 "${BUILD_DIR}/${bin_base}_v2151" "${input_file}" "${extra_arg}" > "${log_2151}" 2>&1
    local rc_2151=$?
    set -e

    local r1590="NO CRASH (rc=${rc_1590})"
    if grep -qE "ERROR: (AddressSanitizer|UndefinedBehaviorSanitizer)|runtime error:|Floating point exception" "${log_1590}" || [ "${rc_1590}" -eq 136 ] || [ "${rc_1590}" -eq 139 ] || [ "${rc_1590}" -eq 134 ]; then
        r1590="CRASH/SANITIZER (PASS)"
    fi

    local r2151="CLEAN (PASS, rc=${rc_2151})"
    if grep -qE "ERROR: (AddressSanitizer|UndefinedBehaviorSanitizer)|runtime error:|Floating point exception" "${log_2151}" || [ "${rc_2151}" -ge 128 ]; then
        r2151="UNEXPECTED CRASH!"
    fi

    printf "%-28s | %-18s | %-24s | %-24s\n" "${label}" "${extra_arg}" "${r1590}" "${r2151}"
}

check_repro "CVE-2018-1152"  "repro_tjloadimage"    "${POC_DIR}/poc_cve_2018_1152.bmp"  "rgba"
check_repro "CVE-2018-20330" "repro_tjloadimage"    "${POC_DIR}/poc_cve_2018_20330.bmp" "rgba"
check_repro "CVE-2021-46822" "repro_tjloadimage"    "${POC_DIR}/poc_cve_2021_46822.ppm" "gray"
check_repro "CVE-2020-13790" "repro_tjloadimage"    "${POC_DIR}/poc_cve_2020_13790.ppm" "rgb"
check_repro "CVE-2020-35538" "repro_skip_scanlines" "${TV2_DIR}/seeds/jpeg/testorig.jpg" "1"

echo ""
echo "[+] Verification logs saved under ${LOGS_DIR}"
