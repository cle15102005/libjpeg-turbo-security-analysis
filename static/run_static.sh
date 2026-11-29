#!/usr/bin/env bash
set -euo pipefail

RESULTS_DIR="/workspace/static/results"
WORK_DIR="/tmp/static_work"
TARGET_FILES=("rdbmp.c" "rdppm.c" "jdmarker.c" "jdhuff.c" "jcparam.c")

SCAN_BUILD_BIN="$(command -v scan-build || command -v scan-build-20 || true)"
CLANG_BIN="$(command -v clang || command -v clang-20 || true)"

if [[ -z "$SCAN_BUILD_BIN" || -z "$CLANG_BIN" ]]; then
    echo "[ERROR] Missing scan-build or clang in PATH" >&2
    exit 1
fi

echo "[*] Using Cppcheck:   $(cppcheck --version)"
echo "[*] Using scan-build: $SCAN_BUILD_BIN"
echo "[*] Using clang:      $CLANG_BIN"

mkdir -p "$RESULTS_DIR" "$WORK_DIR"

analyze_version() {
    local VERSION="$1"
    local TAG="$2"
    local SRC_DIR="$WORK_DIR/libjpeg-turbo-$TAG"
    local BUILD_DIR="$WORK_DIR/build-$TAG"
    local CPPCHECK_XML="$RESULTS_DIR/cppcheck_${TAG}.xml"
    local SCAN_OUT="$RESULTS_DIR/scan_build_${TAG}"

    echo "============================================================"
    echo "[*] Processing libjpeg-turbo v${VERSION} (${TAG})"
    echo "============================================================"

    rm -rf "$SRC_DIR" "$BUILD_DIR" "$SCAN_OUT"
    git clone --depth 1 --branch "$VERSION" https://github.com/libjpeg-turbo/libjpeg-turbo.git "$SRC_DIR"

    echo "[*] Verifying 5 target files exist in v${VERSION}..."
    for f in "${TARGET_FILES[@]}"; do
        if [[ ! -f "$SRC_DIR/$f" ]]; then
            echo "[ERROR] Missing file: $f in v${VERSION}" >&2
            exit 1
        fi
    done

    mkdir -p "$BUILD_DIR"
    cd "$BUILD_DIR"
    cmake -DCMAKE_C_COMPILER="$CLANG_BIN" \
          -DCMAKE_EXPORT_COMPILE_COMMANDS=ON \
          -DWITH_TURBOJPEG=ON \
          "$SRC_DIR" > /dev/null

    # Loc compile_commands.json chi giu dung 5 file muc tieu va loai trung lap
    python3 - "$BUILD_DIR/compile_commands.json" "$BUILD_DIR/filtered_compile_commands.json" "${TARGET_FILES[@]}" <<'EOF'
import json, os, sys

src_json, dst_json = sys.argv[1], sys.argv[2]
targets = set(sys.argv[3:])

with open(src_json, "r", encoding="utf-8") as f:
    entries = json.load(f)

seen = {}
for e in entries:
    base = os.path.basename(e["file"])
    if base in targets and base not in seen:
        seen[base] = e

missing = targets - set(seen.keys())
if missing:
    print(f"[ERROR] Targets not found in compile_commands.json: {missing}", file=sys.stderr)
    sys.exit(1)

with open(dst_json, "w", encoding="utf-8") as f:
    json.dump(list(seen.values()), f, indent=2)

print(f"[*] Filtered compile_commands.json with {len(seen)} files: {sorted(seen.keys())}")
EOF

    echo "[*] Running Cppcheck on v${VERSION}..."
    cppcheck --project="$BUILD_DIR/filtered_compile_commands.json" \
             --enable=all \
             --inconclusive \
             --suppress=missingIncludeSystem \
             --xml --xml-version=2 \
             2> "$CPPCHECK_XML"

    echo "[*] Running Clang Static Analyzer (scan-build) on v${VERSION}..."
    mkdir -p "$SCAN_OUT"
    "$SCAN_BUILD_BIN" \
        --use-analyzer="$CLANG_BIN" \
        -o "$SCAN_OUT" \
        --html-title="libjpeg-turbo v${VERSION} Static Analysis" \
        python3 - "$BUILD_DIR/filtered_compile_commands.json" <<'EOF'
import json, os, shlex, subprocess, sys

with open(sys.argv[1], "r", encoding="utf-8") as f:
    entries = json.load(f)

cc = os.environ.get("CC", "clang")
for i, e in enumerate(entries):
    cmd = shlex.split(e["command"])
    cmd[0] = cc
    # Ghi file .o vao /tmp de tranh loi thieu thu muc con trong CMakeFiles
    if "-o" in cmd:
        idx = cmd.index("-o")
        cmd[idx + 1] = f"/tmp/scan_obj_{i}.o"
    print(f"    Analyzing {os.path.basename(e['file'])}...")
    subprocess.run(cmd, cwd=e["directory"], check=False)
EOF

    # Xoa thu muc failures/ (crash dump cua Clang) de giu repo sach
    find "$SCAN_OUT" -type d -name "failures" -exec rm -rf {} + 2>/dev/null || true

    # Thong ke nhanh ket qua
    python3 - "$CPPCHECK_XML" "$SCAN_OUT" "$VERSION" <<'EOF'
import glob, os, sys, xml.etree.ElementTree as ET

xml_path, scan_dir, ver = sys.argv[1], sys.argv[2], sys.argv[3]
root = ET.parse(xml_path).getroot()
errors = root.findall(".//errors/error")
by_sev = {}
for err in errors:
    sev = err.attrib.get("severity", "unknown")
    by_sev[sev] = by_sev.get(sev, 0) + 1

html_reports = glob.glob(os.path.join(scan_dir, "**", "report-*.html"), recursive=True)
print(f"[SUMMARY v{ver}] Cppcheck total: {len(errors)} {by_sev} | scan-build reports: {len(html_reports)}")
EOF
}

analyze_version "2.0.1" "v201"
analyze_version "2.1.5" "v215"

echo "[*] Done. Results saved to $RESULTS_DIR"