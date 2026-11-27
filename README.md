# TV1 (Hải) — Setup & CLI Fuzzing Bundle (`libjpeg-turbo` v2.0.1 vs v2.1.5)

## 1. Chuẩn bị trên Windows (WSL2 + Docker Desktop)
1. Giải nén file zip này vào thư mục dự án (ví dụ `D:\Projects\libjpeg-security-study`).
2. Mở terminal **WSL2 (Ubuntu)** tại thư mục đó và cấp quyền thực thi cho script:
   ```bash
   chmod +x scripts/*.sh scripts/*.py
   ```
3. Build Docker image:
   ```bash
   docker build -t libjpeg-fuzz-env -f docker/Dockerfile .
   ```
4. Cấu hình `core_pattern` trên WSL2 để AFL++ không báo lỗi khi chạy trong container:
   ```bash
   echo core | sudo tee /proc/sys/kernel/core_pattern
   ```

## 2. Chạy trong Container để hoàn thành Milestone Tuần 1
Khởi động container:
```bash
docker run -it --rm -v "$(pwd):/workspace" --name tv1_fuzz libjpeg-fuzz-env bash
```

Bên trong container (`/workspace`):
1. **Build 4 biến thể binary + kiểm tra `ChangeLog.md`**:
   ```bash
   ./scripts/build_asan.sh
   ```
2. **Tạo bộ seed ảnh dùng chung (< 1KB)**:
   ```bash
   ./scripts/generate_seeds.sh
   ```
3. **Đặt PoC công khai vào `seeds/poc_targeted/`** (lấy từ GitHub/Exploit-DB cho `CVE-2018-14498`, `CVE-2020-13790`, `CVE-2021-46822`), sau đó chạy **Baseline Verification**:
   ```bash
   ./scripts/verify_baseline.sh
   ```
   Kiểm tra `results/poc_verify_logs/`: `v2.0.1` phải crash với ASan, `v2.1.5` phải sạch.

## 3. Chạy Fuzzing & Thu thập Coverage / Triage
* **Lần 1 (Không có seed hướng đích — chạy 4–5 giờ)**:
  ```bash
  ./scripts/run_fuzz_and_cov.sh unguided 5
  ```
* **Lần 2 (Có seed PoC hướng đích — chạy tách riêng nếu cần)**:
  ```bash
  ./scripts/run_fuzz_and_cov.sh seeded 5
  ```
* **Phân loại & lọc trùng crash theo ASan stack trace**:
  ```bash
  python3 scripts/triage_crashes.py --crashes-dir results/out_unguided/default/crashes
  ```
