#!/usr/bin/env bash
set -euo pipefail

SEED_DIR="/workspace/seeds/common"
mkdir -p "${SEED_DIR}"

echo "[*] Generating common benign seeds (< 1KB each)..."

# 1. 8-bit Palette BMP (16x16)
convert -size 16x16 xc:red -colors 256 -type Palette "BMP3:${SEED_DIR}/seed_8bit_palette.bmp"

# 2. Binary PPM (P6) 8-bit (16x16)
convert -size 16x16 gradient:blue-yellow -depth 8 "PPM:${SEED_DIR}/seed_ppm_8bit.ppm"

# 3. Binary PPM (P6) 16-bit (10x10 -> ~615 bytes)
convert -size 10x10 gradient:red-green -depth 16 "PPM:${SEED_DIR}/seed_ppm_16bit.ppm"

# 4. Binary PGM (P5) 8-bit (16x16)
convert -size 16x16 gradient:black-white -depth 8 "PGM:${SEED_DIR}/seed_pgm_8bit.pgm"

# 5. Binary PGM (P5) 16-bit (16x16 -> ~527 bytes)
convert -size 16x16 gradient:black-white -depth 16 "PGM:${SEED_DIR}/seed_pgm_16bit.pgm"

echo "[*] Checking seed sizes (must be < 1024 bytes):"
for f in "${SEED_DIR}"/*; do
    sz=$(wc -c < "$f")
    echo "    $(basename "$f"): ${sz} bytes"
    if [ "${sz}" -ge 1024 ]; then
        echo "[!] WARNING: $(basename "$f") is >= 1024 bytes!"
    fi
done
echo "[+] Common seeds ready in ${SEED_DIR}"
