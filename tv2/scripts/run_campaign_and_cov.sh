#!/usr/bin/env bash
# Run AFL++ or HonggFuzz API fuzzing on libjpeg-turbo v1.5.90 and record hourly
# full-corpus LLVM coverage (-O0) into tv2/results/coverage/api_coverage.csv.
#
# Usage:
#   ./tv2/scripts/run_campaign_and_cov.sh <afl|hfuzz> <tjloadimage|tjdecompress2|skip_scanlines> [hours]
set -euo pipefail

FUZZER="${1:?Usage: $0 <afl|hfuzz> <tjloadimage|tjdecompress2|skip_scanlines> [hours]}"
TARGET="${2:?Usage: $0 <afl|hfuzz> <tjloadimage|tjdecompress2|skip_scanlines> [hours]}"
HOURS="${3:-6}"

ROOT_DIR="${ROOT_DIR:-/workspace}"
TV2_DIR="${ROOT_DIR}/tv2"
BUILD_DIR="${TV2_DIR}/build"
CSV_FILE="${TV2_DIR}/results/coverage/api_coverage.csv"

case "${TARGET}" in
    tjloadimage)
        SEED_DIR="${TV2_DIR}/seeds/safe"
        ;;
    tjdecompress2|skip_scanlines)
        SEED_DIR="${TV2_DIR}/seeds/jpeg"
        ;;
    *)
        echo "[!] Unknown target: ${TARGET}"
        exit 1
        ;;
esac

COV_BIN="${BUILD_DIR}/cov_${TARGET}_v1590"
LLVM_PROFDATA_BIN="$(command -v llvm-profdata || command -v llvm-profdata-20 || command -v llvm-profdata-18 || command -v llvm-profdata-16 || true)"
LLVM_COV_BIN="$(command -v llvm-cov || command -v llvm-cov-20 || command -v llvm-cov-18 || command -v llvm-cov-16 || true)"
if [ -z "${LLVM_PROFDATA_BIN}" ] || [ -z "${LLVM_COV_BIN}" ]; then
    echo "[!] Missing llvm-profdata or llvm-cov in PATH" >&2
    exit 1
fi
OUT_DIR="${TV2_DIR}/results/campaigns/${FUZZER}_${TARGET}_v1590"
CORPUS_DIR="${OUT_DIR}/hfuzz_corpus"
CRASH_DIR="${OUT_DIR}/hfuzz_crashes"
mkdir -p "$(dirname "${CSV_FILE}")" "${OUT_DIR}"

if [ ! -f "${CSV_FILE}" ]; then
    echo "time_hour,tool,target,mode,execs_per_sec,line_cov_pct,region_cov_pct,branch_cov_pct,crashes_found,hangs_found" > "${CSV_FILE}"
fi

FUZZ_PID=""
cleanup() {
    if [ -n "${FUZZ_PID}" ]; then
        echo "[*] Stopping ${FUZZER} (PID ${FUZZ_PID})..."
        kill "${FUZZ_PID}" 2>/dev/null || true
    fi
}
trap cleanup EXIT

if [ "${FUZZER}" = "afl" ]; then
    FUZZ_BIN="${BUILD_DIR}/afl_${TARGET}_v1590"
    export AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1
    afl-fuzz -i "${SEED_DIR}" -o "${OUT_DIR}" -m none -- "${FUZZ_BIN}" >/tmp/tv2_afl_${TARGET}.log 2>&1 &
    FUZZ_PID=$!
elif [ "${FUZZER}" = "hfuzz" ]; then
    FUZZ_BIN="${BUILD_DIR}/hfuzz_${TARGET}_v1590"
    mkdir -p "${CORPUS_DIR}" "${CRASH_DIR}"
    cp -f "${SEED_DIR}"/* "${CORPUS_DIR}/"
    honggfuzz -P --input "${CORPUS_DIR}" --crashdir "${CRASH_DIR}" \
        --threads 1 --tmout_sigvtalrm --timeout 2 \
        -- "${FUZZ_BIN}" >/tmp/tv2_hfuzz_${TARGET}.log 2>&1 &
    FUZZ_PID=$!
else
    echo "[!] Unknown fuzzer: ${FUZZER} (use afl or hfuzz)"
    exit 1
fi

echo "[*] Started ${FUZZER} on ${TARGET} (PID ${FUZZ_PID}) for ${HOURS}h..."

measure_hour() {
    local hr="$1"
    local prof_dir="/tmp/tv2_prof_${FUZZER}_${TARGET}_${hr}"
    mkdir -p "${prof_dir}"
    rm -f "${prof_dir}"/*

    # Replay ENTIRE corpus + crashes in batches using STANDALONE_REPLAY binary (-O0)
    local replay_files=()
    if [ "${FUZZER}" = "afl" ]; then
        for sub in queue crashes; do
            if [ -d "${OUT_DIR}/default/${sub}" ]; then
                while IFS= read -r -d '' f; do replay_files+=("$f"); done < <(find "${OUT_DIR}/default/${sub}" -maxdepth 1 -type f -name 'id:*' -print0)
            fi
        done
    else
        for dir in "${CORPUS_DIR}" "${CRASH_DIR}"; do
            if [ -d "${dir}" ]; then
                while IFS= read -r -d '' f; do replay_files+=("$f"); done < <(find "${dir}" -maxdepth 1 -type f ! -name '*.log' -print0)
            fi
        done
    fi

    if [ ${#replay_files[@]} -gt 0 ]; then
        # Run in chunks of 200 files per invocation so process count stays tiny
        local chunk_size=200
        local idx=0
        while [ "${idx}" -lt ${#replay_files[@]} ]; do
            LLVM_PROFILE_FILE="${prof_dir}/cov_%p_${idx}.profraw" \
                timeout 30 "${COV_BIN}" "${replay_files[@]:idx:chunk_size}" >/dev/null 2>&1 || true
            idx=$((idx + chunk_size))
        done
    fi

    local line_cov="0.00" region_cov="0.00" branch_cov="0.00"
    if compgen -G "${prof_dir}/*.profraw" > /dev/null; then
        "${LLVM_PROFDATA_BIN}" merge -sparse "${prof_dir}"/*.profraw -o "${prof_dir}/merged.profdata"
        local summary
        summary=$("${LLVM_COV_BIN}" report "${COV_BIN}" -instr-profile="${prof_dir}/merged.profdata" | tail -n 1)
        region_cov=$(echo "${summary}" | awk '{for(i=1;i<=NF;i++) if($i ~ /%/) {print $i; exit}}' | tr -d '%')
        line_cov=$(echo "${summary}" | awk '{c=0; for(i=1;i<=NF;i++) if($i ~ /%/) {c++; if(c==3) {print $i; exit}}}' | tr -d '%')
        branch_cov=$(echo "${summary}" | awk '{c=0; for(i=1;i<=NF;i++) if($i ~ /%/) {c++; if(c==4) {print $i; exit}}}' | tr -d '%')
    fi

    local crashes=0 hangs=0 eps="0"
    if [ "${FUZZER}" = "afl" ] && [ -f "${OUT_DIR}/default/fuzzer_stats" ]; then
        crashes=$(grep "^saved_crashes" "${OUT_DIR}/default/fuzzer_stats" | awk -F: '{print $2}' | xargs || echo 0)
        hangs=$(grep "^saved_hangs" "${OUT_DIR}/default/fuzzer_stats" | awk -F: '{print $2}' | xargs || echo 0)
        eps=$(grep "^execs_per_sec" "${OUT_DIR}/default/fuzzer_stats" | awk -F: '{print $2}' | xargs || echo 0)
    elif [ "${FUZZER}" = "hfuzz" ]; then
        crashes=$(find "${CRASH_DIR}" -maxdepth 1 -type f ! -name '*.log' | wc -l | xargs)
        eps=$(grep -oE "speed: [0-9]+" "/tmp/tv2_hfuzz_${TARGET}.log" | tail -n 1 | awk '{print $2}' || echo 0)
        [ -z "${eps}" ] && eps="0"
    fi

    echo "${hr},${FUZZER},${TARGET},persistent,${eps},${line_cov},${region_cov},${branch_cov},${crashes},${hangs}" >> "${CSV_FILE}"
    echo "[+] Hour ${hr} (${FUZZER}/${TARGET}): files=${#replay_files[@]}, line=${line_cov}%, branch=${branch_cov}%, crashes=${crashes}, execs/s=${eps}"
    rm -rf "${prof_dir}"
}

for ((h=1; h<=HOURS; h++)); do
    sleep 3600
    measure_hour "${h}"
done
