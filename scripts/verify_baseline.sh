#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="/workspace"
POC_DIR="${ROOT_DIR}/seeds/poc_targeted"
LOGS_DIR="${ROOT_DIR}/results/poc_verify_logs"
BIN_V201="${ROOT_DIR}/build/cjpeg_v201_asan"
BIN_V215="${ROOT_DIR}/build/cjpeg_v215_asan"

mkdir -p "${POC_DIR}" "${LOGS_DIR}"

shopt -s nullglob
POC_FILES=("${POC_DIR}"/*)
if [ ${#POC_FILES[@]} -eq 0 ]; then
    echo "[!] No PoC files found in ${POC_DIR}."
    echo "    Please place public PoC files for CVE-2018-14498, CVE-2020-13790, CVE-2021-46822 there first."
    exit 1
fi

echo "=== Baseline PoC Verification (v2.0.1 MUST crash, v2.1.5 MUST NOT crash) ==="
for poc in "${POC_FILES[@]}"; do
    name=$(basename "$poc")
    echo ""
    echo "[*] Testing PoC: ${name}"

    set +e
    "${BIN_V201}" -outfile /dev/null "$poc" > "${LOGS_DIR}/v201_${name}.log" 2>&1
    rc_201=$?

    "${BIN_V215}" -outfile /dev/null "$poc" > "${LOGS_DIR}/v215_${name}.log" 2>&1
    rc_215=$?
    set -e

    echo "    v2.0.1 exit code: ${rc_201} (expected != 0 / ASan crash)"
    if grep -q "ERROR: AddressSanitizer\|runtime error:" "${LOGS_DIR}/v201_${name}.log"; then
        echo "    v2.0.1 sanitizer hit: YES"
    else
        echo "    v2.0.1 sanitizer hit: NO (check ${LOGS_DIR}/v201_${name}.log - may need extra CLI flag like -targa)"
    fi

    echo "    v2.1.5 exit code: ${rc_215} (expected == 0 or clean error, NO sanitizer crash)"
    if grep -q "ERROR: AddressSanitizer\|runtime error:" "${LOGS_DIR}/v215_${name}.log"; then
        echo "    v2.1.5 sanitizer hit: UNEXPECTED CRASH!"
    else
        echo "    v2.1.5 sanitizer hit: CLEAN (patched)"
    fi
done
