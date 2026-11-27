#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-unguided}"   # "unguided" or "seeded"
HOURS="${2:-5}"         # Default duration in hours

ROOT_DIR="/workspace"
FUZZ_BIN="${ROOT_DIR}/build/cjpeg_v201_afl"
CMPLOG_BIN="${ROOT_DIR}/build/cjpeg_v201_cmplog"
COV_BIN="${ROOT_DIR}/build/cjpeg_cov"
CSV_FILE="${ROOT_DIR}/results/cjpeg_coverage.csv"

if [ "${MODE}" = "unguided" ]; then
    INPUT_DIR="${ROOT_DIR}/seeds/common"
    OUT_DIR="${ROOT_DIR}/results/out_unguided"
elif [ "${MODE}" = "seeded" ]; then
    INPUT_DIR="${ROOT_DIR}/seeds/combined_seeded"
    mkdir -p "${INPUT_DIR}"
    cp -f "${ROOT_DIR}"/seeds/common/* "${INPUT_DIR}/"
    cp -f "${ROOT_DIR}"/seeds/poc_targeted/* "${INPUT_DIR}/" 2>/dev/null || true
    OUT_DIR="${ROOT_DIR}/results/out_seeded"
else
    echo "Usage: $0 [unguided|seeded] [hours]"
    exit 1
fi

mkdir -p "$(dirname "${CSV_FILE}")" "${OUT_DIR}"
if [ ! -f "${CSV_FILE}" ]; then
    echo "hour,mode,line_cov_pct,region_cov_pct,branch_cov_pct,saved_crashes,execs_per_sec" > "${CSV_FILE}"
fi

# Start AFL++ in background with CMPLOG (-c)
export AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1
echo "[*] Starting AFL++ (${MODE}) for ${HOURS} hours..."
afl-fuzz -i "${INPUT_DIR}" -o "${OUT_DIR}" -c "${CMPLOG_BIN}" -m none -- "${FUZZ_BIN}" -outfile /dev/null @@ >/tmp/afl_${MODE}.log 2>&1 &
AFL_PID=$!

cleanup() {
    echo "[*] Stopping AFL++ (PID ${AFL_PID})..."
    kill "${AFL_PID}" 2>/dev/null || true
}
trap cleanup EXIT

measure_coverage() {
    local hr="$1"
    local prof_dir="/tmp/prof_${MODE}_${hr}"
    mkdir -p "${prof_dir}"
    rm -f "${prof_dir}"/*

    local qdir="${OUT_DIR}/default/queue"
    if [ -d "${qdir}" ]; then
        for seed in "${qdir}"/id:*; do
            [ -f "$seed" ] || continue
            LLVM_PROFILE_FILE="${prof_dir}/cov_%p.profraw" "${COV_BIN}" -outfile /dev/null "$seed" >/dev/null 2>&1 || true
        done
    fi

    local line_cov="0.00"
    local region_cov="0.00"
    local branch_cov="0.00"
    if compgen -G "${prof_dir}/*.profraw" > /dev/null; then
        llvm-profdata merge -sparse "${prof_dir}"/*.profraw -o "${prof_dir}/merged.profdata"
        local summary
        summary=$(llvm-cov report "${COV_BIN}" -instr-profile="${prof_dir}/merged.profdata" | tail -n 1)
        # Extract percentages from TOTAL row
        region_cov=$(echo "${summary}" | awk '{for(i=1;i<=NF;i++) if($i ~ /%/) {print $i; exit}}' | tr -d '%')
        line_cov=$(echo "${summary}" | awk '{c=0; for(i=1;i<=NF;i++) if($i ~ /%/) {c++; if(c==3) {print $i; exit}}}' | tr -d '%')
        branch_cov=$(echo "${summary}" | awk '{c=0; for(i=1;i<=NF;i++) if($i ~ /%/) {c++; if(c==4) {print $i; exit}}}' | tr -d '%')
    fi

    local crashes=0
    local eps=0
    if [ -f "${OUT_DIR}/default/fuzzer_stats" ]; then
        crashes=$(grep "^saved_crashes" "${OUT_DIR}/default/fuzzer_stats" | awk -F: '{print $2}' | xargs || echo 0)
        eps=$(grep "^execs_per_sec" "${OUT_DIR}/default/fuzzer_stats" | awk -F: '{print $2}' | xargs || echo 0)
    fi

    echo "${hr},${MODE},${line_cov},${region_cov},${branch_cov},${crashes},${eps}" >> "${CSV_FILE}"
    echo "[+] Hour ${hr} (${MODE}): line=${line_cov}%, crashes=${crashes}, execs/s=${eps}"
    rm -rf "${prof_dir}"
}

for ((h=1; h<=HOURS; h++)); do
    sleep 3600
    measure_coverage "${h}"
done
