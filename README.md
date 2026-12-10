# Security Analysis of libjpeg-turbo

**IT4508E — Software Security Final Project**  
Comparative empirical security evaluation of `libjpeg-turbo` across **CLI Fuzzing**, **API Fuzzing**, **Static Analysis**, and **Bounded Model Checking**.

---

## 1. Unified Target Versions & 9 CVEs (6 Bug Classes)

| Role | Version | Purpose |
|---|---|---|
| **Vulnerable Baseline** | `libjpeg-turbo v1.5.90` (2.0 beta1) | Contains all 9 target CVEs; supports CMake + TurboJPEG `tjLoadImage()` |
| **Patched Reference** | `libjpeg-turbo v2.1.5.1` | Patches all 9 target CVEs; used for cross-version verification & diffing |

| # | CVE | Bug Class (CWE) | Vulnerable Location | CLI Fuzzing | API Fuzzing | Static Analysis | Model Checking |
|---:|---|---|---|---|---|---|---|
| 1 | `CVE-2018-1152` | Divide-by-Zero / Int Overflow (`CWE-369`/`190`) | `rdbmp.c` (`start_input_bmp`) | — | Baseline PoC | Targeted (`CodeQL q1`) | **ESBMC & CBMC** |
| 2 | `CVE-2018-20330` | Integer Overflow (`CWE-190`) | `turbojpeg.c` (`tjLoadImage`) | — | **AFL++** + PoC | **Blind (`CodeQL`)** & Targeted | **ESBMC & CBMC** |
| 3 | `CVE-2020-17541` | Stack Buffer Overflow (`CWE-121`) | `jchuff.c` (`encode_one_block`) | **AFL++ (`jpegtran`)** | — | Missed | — |
| 4 | `CVE-2020-35538` | NULL Pointer Dereference (`CWE-476`) | `jdapistd.c` (`read_and_discard_scanlines`) | — | **AFL++ & HonggFuzz** + PoC | Targeted (`CodeQL q3`) | — |
| 5 | `CVE-2018-11813` | Infinite EOF Loop / DoS (`CWE-835`) | `rdtarga.c` (`read_non_rle_pixel`) | **AFL++ (`cjpeg -targa`)** + PoC | — | Targeted (`CodeQL q4`) | — |
| 6 | `CVE-2018-14498` | Heap Buffer Over-read (`CWE-125`) | `rdbmp.c` (`get_8bit_row`) | Baseline PoC | **HonggFuzz** *(bonus)* | Targeted (`CodeQL q2`) | **ESBMC & CBMC** + Patch |
| 7 | `CVE-2018-19664` | Heap Buffer Over-read (`CWE-125`) | `wrbmp.c` (`put_pixel_rows`) | Baseline PoC | — | Missed | — |
| 8 | `CVE-2020-13790` | Heap Buffer Over-read (`CWE-125`) | `rdppm.c` (`get_rgb_row`) | Baseline PoC | — | Flagged (`CodeQL q2`) | **ESBMC & CBMC** |
| 9 | `CVE-2021-46822` | Heap Buffer Overflow WRITE (`CWE-787`) | `rdppm.c` (`get_word_rgb_row`) | — | **HonggFuzz** + PoC | Flagged (`CodeQL q2`) | **ESBMC & CBMC** |

> **Additional findings beyond the 9 target CVEs:**
> - **API Fuzzing (AFL++) + Static Analysis (CodeQL `q1`):** New signed integer overflow `biWidth * 4` at `rdbmp.c:590` (reproduced on `v1.5.90`, fixed in `v2.1.5.1`).
> - **Static Analysis (`scan-build` & Meta Infer):** Real memory leak in `tjCompress2` (`turbojpeg.c:639–640`, fixed in `v2.1.5.1`) and uninitialized read in `tjCompress` (`turbojpeg.c:676, 680`).

---

## 2. Repository Structure, Branches & Final Reports

| Directory | Branch | Member | Tools | Guide & Final Report |
|---|---|---|---|---|
| [`cli_fuzzing/`](cli_fuzzing/) | `cli-fuzzing` | Hải | AFL++ (LTO + ASan + UBSan + CMPLOG), `llvm-cov` (`-O0`) | [Guide](cli_fuzzing/README.md) · [cli_fuzzing_report.md](cli_fuzzing/results/cli_fuzzing_report.md) |
| [`api_fuzzing/`](api_fuzzing/) | `api-fuzzing` | Linh & Cường | AFL++ vs HonggFuzz (Persistent Mode), `llvm-cov` (`-O0`) | [Guide](api_fuzzing/README.md) · [api_fuzzing_report.md](api_fuzzing/results/api_fuzzing_report.md) |
| [`static_analysis/`](static_analysis/) | `static-analysis` | Cường | Cppcheck, Clang `scan-build`, Meta Infer, GCC `-fanalyzer`, Semgrep, CodeQL | [static_analysis_report.md](static_analysis/results/static_analysis_report.md) |
| [`model_checking/`](model_checking/) | `model-checking` | Huy | ESBMC 8.8.0, CBMC (`--unwind 8`), Bug Injection & Patch Verification | [Guide](model_checking/README.md) · [model_checking_report.md](model_checking/results/model_checking_report.md) |
| [`docker/`](docker/) | shared | All | `Dockerfile` (base), `Dockerfile.api`, `Dockerfile.static`, `Dockerfile.bmc` | — |

---

## 3. Quick Start per Track (Docker)

### 3.1 CLI Fuzzing (`cli-fuzzing`)
```bash
docker build -t libjpeg-fuzz-env -f docker/Dockerfile .
docker run -it --rm -v "$(pwd):/workspace" libjpeg-fuzz-env bash
# Inside container:
./cli_fuzzing/scripts/build_asan.sh && ./cli_fuzzing/scripts/generate_seeds.sh && ./cli_fuzzing/scripts/verify_baseline.sh
./cli_fuzzing/scripts/run_fuzz_and_cov.sh cjpeg near_poc 5
```

### 3.2 API Fuzzing (`api-fuzzing`)
```bash
docker build -t libjpeg-fuzz-env -f docker/Dockerfile .
docker build -t libjpeg-api-env -f docker/Dockerfile.api .
docker run -it --rm -v "$(pwd):/workspace" libjpeg-api-env bash
# Inside container:
python3 api_fuzzing/scripts/generate_tv2_seeds_and_pocs.py && ./api_fuzzing/scripts/build_tv2.sh && ./api_fuzzing/scripts/verify_api_cves.sh
./api_fuzzing/scripts/run_campaign_and_cov.sh afl tjloadimage 4
```

### 3.3 Static Analysis (`static-analysis`)
```bash
docker build -t libjpeg-fuzz-env -f docker/Dockerfile .
docker build -t libjpeg-static-env -f docker/Dockerfile.static .
docker run -it --rm -v "$(pwd):/workspace" libjpeg-static-env bash
# Inside container:
./static_analysis/run_static.sh && python3 static_analysis/parse_results.py && python3 static_analysis/apply_triage.py
```

### 3.4 Bounded Model Checking (`model-checking`)
```bash
docker build -t libjpeg-fuzz-env -f docker/Dockerfile .
docker build -t libjpeg-bmc-env -f docker/Dockerfile.bmc .
docker run -it --rm -v "$(pwd):/workspace" libjpeg-bmc-env bash
# Inside container:
./model_checking/scripts/run_bmc.sh
python3 model_checking/bonus/inject_bugs.py
./model_checking/bonus/patch_cve_2018_14498.sh
```
