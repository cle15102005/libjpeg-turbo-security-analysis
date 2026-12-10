# Bounded Model Checking (ESBMC/CBMC) & Patch Verification

Thư mục này chứa toàn bộ code cho phần **Bounded Model Checking** trên cặp phiên bản thống nhất **`libjpeg-turbo v1.5.90` vs `v2.1.5.1`**:
1. **Bounded Model Checking (`model_checking/harnesses/` + `model_checking/scripts/run_bmc.sh`):** 5 standalone C harnesses mô hình hóa đúng logic dễ lỗi của 5 CVE thuộc **4 họ lỗi khác nhau**:
   - `cve_2018_1152_divzero.c`: Divide-by-Zero (`CWE-369`, `rdbmp.c`)
   - `cve_2018_20330_intoverflow.c`: Integer Overflow (`CWE-190`, `turbojpeg.c`)
   - `cve_2018_14498_bmp_oob.c`: Heap Buffer Over-read (`CWE-125`, `rdbmp.c`)
   - `cve_2020_13790_ppm_oob.c`: Heap Buffer Over-read (`CWE-125`, `rdppm.c`)
   - `cve_2021_46822_ppm16_oob.c`: Heap Buffer Overflow WRITE (`CWE-787`, `rdppm.c`)
2. **Bonus Patch Verification (`model_checking/bonus/patch_cve_2018_14498.sh`):** Vá `CVE-2018-14498` trên `v1.5.90` và verify sạch bằng cả ASan lẫn ESBMC/CBMC (`-DPATCHED`).

## Hướng dẫn chạy trong Docker

### Bước 1: Build Docker image (có sẵn CBMC + ESBMC)
```powershell
docker build -t libjpeg-fuzz-env -f docker/Dockerfile .
docker build -t libjpeg-bmc-env -f docker/Dockerfile.bmc .
docker run -it --rm -v "${PWD}:/workspace" --name bmc_env libjpeg-bmc-env bash
```

### Bước 2: Chạy ESBMC và CBMC (`--unwind 8`) để sinh Counterexample
```bash
chmod +x model_checking/scripts/*.sh model_checking/bonus/*.sh
./model_checking/scripts/run_bmc.sh
```
Kiểm tra `model_checking/results/bmc_summary.csv` và các file log trong `model_checking/results/bmc_logs/`:
- Bản **`v1.5.90`** phải cho **`VERIFICATION_FAILED (Counterexample)`** kèm giá trị cụ thể gây lỗi (`biWidth=1073741824`, `t >= biClrUsed`...).
- Bản **`v2.1.5.1` (`-DPATCHED`)** phải cho **`VERIFICATION_SUCCESSFUL`**.

### Bước 3: Chạy Bonus Patch Verification (`CVE-2018-14498`)
```bash
./model_checking/bonus/patch_cve_2018_14498.sh
```
