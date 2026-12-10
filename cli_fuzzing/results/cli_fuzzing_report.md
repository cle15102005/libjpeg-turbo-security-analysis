# TV1 Report: CLI Fuzzing and Environment Setup for `libjpeg-turbo`

**Project:** Static and Dynamic Security Analysis of `libjpeg-turbo`: A Comparative Study  
**Workstream:** TV1 — CLI Fuzzing & Environment Setup (Member 1: Hải)  
**Target Versions:** `libjpeg-turbo v1.5.90` (vulnerable baseline) vs. `libjpeg-turbo v2.1.5.1` (patched reference)  
**Toolchain:** Docker (`libjpeg-fuzz-env` on WSL2 Ubuntu), AFL++ (LTO + CMPLOG + ASan/UBSan), `llvm-cov` (`-O0` source-based coverage)

## 1. Executive Summary

A total of **21 hours** of AFL++ CLI fuzzing was executed against `libjpeg-turbo v1.5.90` across five target-mode configurations (`cjpeg` unguided 5h, `cjpeg` near-PoC 5h, `cjpeg -targa` near-PoC 3h, `djpeg` unguided 4h, and `jpegtran` unguided 4h), paired with hourly `llvm-cov` measurements and automated ASan/UBSan crash and hang triage.

Key outcomes:

- **Baseline Verification (5/5 effective coverage):** Four of the five target CLI CVEs (`CVE-2018-14498`, `CVE-2020-13790`, `CVE-2018-11813`, `CVE-2018-19664`) were reproduced on `v1.5.90` using official upstream regression inputs from `libjpeg-turbo/seed-corpora` and confirmed patched on `v2.1.5.1`. The fifth target (`CVE-2020-17541`), which had no standalone PoC in `seed-corpora`, was independently discovered by AFL++ during unguided fuzzing of `jpegtran` and verified as fixed on `v2.1.5.1`.
- **Dynamic Bug Discovery (2/5 target CVEs rediscovered):**
  - **`CVE-2020-17541` (`CWE-121`, Stack Buffer Overflow in `jchuff.c:encode_one_block`):** Rediscovered by `jpegtran` (`unguided`) after **396.6 seconds (~6.6 minutes)** and `483,233` executions. Five raw crashes deduplicated to two ASan stack-trace hashes (`jchuff.c:592` and `jchuff.c:593`) representing **one unique root cause**.
  - **`CVE-2018-11813` (`CWE-835`, Infinite EOF Loop / DoS in `rdtarga.c`):** Rediscovered by `cjpeg -targa` (`near_poc`) after **134.0 seconds (~2.2 minutes)** and `193,112` executions, producing a confirmed `>5s` infinite-loop timeout on `v1.5.90` that exits immediately (`rc=1`) on `v2.1.5.1`.
- **Coverage vs. Bug Discovery Disconnect:** `cjpeg` (`unguided` and `near_poc`) and `djpeg` (`unguided`) reached `42.76%–45.41%` line coverage and `49.61%–51.80%` branch coverage without triggering `CVE-2018-14498`, `CVE-2020-13790`, or `CVE-2018-19664`, whereas `cjpeg -targa` had the lowest line coverage (`34.48%`) yet triggered `CVE-2018-11813` in just over two minutes.

## 2. Target Selection and Version Rationale

An initial pilot study tested `libjpeg-turbo v2.0.1` against `v2.1.5`, which revealed that `CVE-2018-14498` had already been patched in `v2.0.0` (exiting cleanly with `Numeric value out of range in BMP file`). To establish a unified vulnerable baseline across all four team workstreams (CLI Fuzzing, API Fuzzing, Static Analysis, and Bounded Model Checking), the target baseline was standardized to **`libjpeg-turbo v1.5.90`** versus **`libjpeg-turbo v2.1.5.1`**.

| CVE ID | CWE | Vulnerability Type | Target CLI & Flags | Vulnerable File / Function |
| :--- | :--- | :--- | :--- | :--- |
| `CVE-2018-14498` | CWE-125 | Heap Buffer Over-read | `cjpeg` | `rdbmp.c` (`get_8bit_row`) |
| `CVE-2020-13790` | CWE-125 | Heap Buffer Over-read | `cjpeg` | `rdppm.c` (`get_rgb_row`) |
| `CVE-2018-11813` | CWE-835 | Infinite EOF Loop (DoS) | `cjpeg -targa` | `rdtarga.c` (`read_non_rle_pixel`) |
| `CVE-2018-19664` | CWE-125 | Heap Buffer Over-read | `djpeg -bmp -colors 256` | `wrbmp.c` (`put_pixel_rows`) |
| `CVE-2020-17541` | CWE-121 | Stack Buffer Overflow | `jpegtran -rotate 90` | `jchuff.c` (`encode_one_block`) |

## 3. Baseline PoC Verification (`v1.5.90` vs. `v2.1.5.1`)

Before launching the fuzzing campaigns, `./scripts/verify_baseline.sh` was executed against ASan/UBSan builds of `v1.5.90` and `v2.1.5.1` using official regression inputs from `libjpeg-turbo/seed-corpora`. After fuzzing completed, the AFL++-discovered `jpegtran` crash (`id:000000`) was also verified against both versions to complete the 5-CVE comparison.

| Target CVE | Input Source | Target CLI | `v1.5.90` (ASan/UBSan) | `v2.1.5.1` (ASan/UBSan) |
| :--- | :--- | :--- | :--- | :--- |
| `CVE-2018-14498` | `poc_cve_2018_14498.bmp` (upstream) | `cjpeg` | ASAN/UBSAN HIT (PASS) | CLEAN (PASS, `rc=1`) |
| `CVE-2020-13790` | `poc_cve_2020_13790.ppm` (upstream) | `cjpeg` | ASAN/UBSAN HIT (PASS) | CLEAN (PASS, `rc=1`) |
| `CVE-2018-11813` | `poc_cve_2018_11813.tga` (upstream) | `cjpeg -targa` | HANG/TIMEOUT (PASS) | CLEAN (PASS, `rc=1`) |
| `CVE-2018-19664` | `poc_cve_2018_19664.jpg` (upstream) | `djpeg -bmp -colors 256` | ASAN/UBSAN HIT (PASS) | CLEAN (PASS, `rc=1`) |
| `CVE-2020-17541` | AFL++ `id:000000` (baseline PoC absent) | `jpegtran -rotate 90` | ASAN STACK-BUFFER-OVERFLOW (PASS) | CLEAN (PASS, `rc=2`, `Premature end of JPEG file`) |

## 4. 21-Hour AFL++ CLI Fuzzing and Coverage Results

All five campaigns were executed sequentially inside the `libjpeg-fuzz-env` container via `./scripts/run_fuzz_and_cov.sh`, collecting hourly `llvm-cov` metrics (`line`, `region`, and `branch` coverage) from a separate `-O0` coverage-instrumented build and recording all results in `results/cli_coverage.csv`.

### 4.1 Campaign Summary

| Target | Mode | Duration | Final Execs/s | Peak Line Cov | Peak Region Cov | Peak Branch Cov | Raw Crashes | Raw Hangs | Confirmed Group A Bugs |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :--- |
| `cjpeg` | `unguided` | 5h | 369.98 | 42.79% | 57.56% | 49.61% | 0 | 47 | None |
| `cjpeg` | `near_poc` | 5h | 634.21 | 42.76% | 59.77% | 51.70% | 0 | 125 | None |
| `cjpeg_targa` | `near_poc` | 3h | 659.35 | 34.48% | 54.70% | 46.38% | 0 | 39 | `CVE-2018-11813` (Hang/DoS) |
| `djpeg` | `unguided` | 4h | 878.28 | 45.41% | 47.50% | 51.80% | 0 | 22 | None |
| `jpegtran` | `unguided` | 4h | 1126.92 | 49.96% | 64.06% | 57.80% | 5 | 18 | `CVE-2020-17541` (Stack Overflow) |

### 4.2 Hourly Coverage and Throughput Progression (`results/cli_coverage.csv`)

| Hour | Target | Mode | Execs/s | Line Cov (%) | Region Cov (%) | Branch Cov (%) | Crashes | Hangs |
| ---: | :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | `cjpeg` | `unguided` | 1111.93 | 41.82 | 56.97 | 48.69 | 0 | 46 |
| 2 | `cjpeg` | `unguided` | 776.11 | 42.79 | 57.49 | 49.46 | 0 | 47 |
| 3 | `cjpeg` | `unguided` | 580.93 | 42.79 | 57.49 | 49.46 | 0 | 47 |
| 4 | `cjpeg` | `unguided` | 448.13 | 42.79 | 57.56 | 49.61 | 0 | 47 |
| 5 | `cjpeg` | `unguided` | 369.98 | 42.79 | 57.56 | 49.61 | 0 | 47 |
| 1 | `cjpeg` | `near_poc` | 1507.10 | 42.76 | 58.58 | 50.21 | 0 | 60 |
| 2 | `cjpeg` | `near_poc` | 1008.61 | 42.76 | 59.20 | 50.87 | 0 | 67 |
| 3 | `cjpeg` | `near_poc` | 820.01 | 42.76 | 59.71 | 51.60 | 0 | 102 |
| 4 | `cjpeg` | `near_poc` | 725.83 | 42.76 | 59.75 | 51.66 | 0 | 117 |
| 5 | `cjpeg` | `near_poc` | 634.21 | 42.76 | 59.77 | 51.70 | 0 | 125 |
| 1 | `cjpeg_targa` | `near_poc` | 554.42 | 34.48 | 50.92 | 42.08 | 0 | 9 |
| 2 | `cjpeg_targa` | `near_poc` | 604.06 | 34.48 | 54.37 | 45.76 | 0 | 9 |
| 3 | `cjpeg_targa` | `near_poc` | 659.35 | 34.48 | 54.70 | 46.38 | 0 | 39 |
| 1 | `djpeg` | `unguided` | 1097.38 | 45.24 | 47.34 | 51.52 | 0 | 21 |
| 2 | `djpeg` | `unguided` | 988.31 | 45.28 | 47.40 | 51.61 | 0 | 22 |
| 3 | `djpeg` | `unguided` | 940.14 | 45.41 | 47.50 | 51.80 | 0 | 22 |
| 4 | `djpeg` | `unguided` | 878.28 | 45.41 | 47.50 | 51.80 | 0 | 22 |
| 1 | `jpegtran` | `unguided` | 1121.80 | 48.92 | 61.45 | 55.12 | 3 | 13 |
| 2 | `jpegtran` | `unguided` | 959.13 | 49.71 | 63.74 | 57.43 | 3 | 18 |
| 3 | `jpegtran` | `unguided` | 1058.33 | 49.83 | 63.92 | 57.72 | 5 | 18 |
| 4 | `jpegtran` | `unguided` | 1126.92 | 49.96 | 64.06 | 57.80 | 5 | 18 |

### 4.3 Coverage and Performance Observations

1. **Rapid Hour-1 Saturation:** Across every target, over 95% of peak line coverage was achieved within the first hour. Line coverage for `cjpeg/near_poc` (`42.76%`) and `cjpeg_targa/near_poc` (`34.48%`) remained flat after Hour 1, while branch coverage continued to climb modestly (`+1.49%` for `cjpeg/near_poc` and `+4.30%` for `cjpeg_targa/near_poc`) as AFL++ mutated deeper parser conditions.
2. **`unguided` vs. `near_poc` on `cjpeg`:** Providing valid boundary seeds (`near_poc`) did not increase line coverage over `unguided` (`42.76%` vs. `42.79%`), but it consistently improved region coverage (`59.77%` vs. `57.56%`), branch coverage (`51.70%` vs. `49.61%`), and sustained execution speed (`634.21` vs. `369.98` execs/s at Hour 5) while generating more hangs (`125` vs. `47`).
3. **Throughput Decay under CLI Fork-Server Fuzzing:** Execution speed on `cjpeg` dropped by `58%–67%` from Hour 1 to Hour 5 as the corpus grew with larger mutated images and slower execution paths, highlighting the inherent throughput ceiling of process-level CLI fuzzing compared to in-process API persistent fuzzing (X41 D-Sec, 2023).

## 5. Crash and Hang Triage

Automated deduplication and classification were performed with `scripts/triage_crashes.py` against `v1.5.90` ASan/UBSan binaries, separating findings into **Group A** (5 target CLI CVEs), **Group B** (other known `v1.5.90` parser bugs), and **Group C** (unknown or non-reproducing).

| Campaign | Raw Findings | Triage Buckets | Classification | Root Cause & Time-to-Bug | Verification on `v2.1.5.1` |
| :--- | ---: | ---: | :--- | :--- | :--- |
| `jpegtran` (`unguided`) | 5 crashes | 2 stack hashes (`ec1fad4702`, `e496d4a9ec`) | Group A | **`CVE-2020-17541`** — Stack buffer overflow in `encode_one_block` (`jchuff.c:592–593`), found at **396.6s** (`483,233` execs) | CLEAN (`rc=2`, `Premature end of JPEG file`) |
| `cjpeg_targa` (`near_poc`) | 39 hangs | 1 timeout bucket (`timeout_loop`) | Group A | **`CVE-2018-11813`** — Infinite EOF loop (`>5s` timeout) in Targa reader, found at **134.0s** (`193,112` execs) | CLEAN (`rc=1`, `Premature end of input file`) |
| `cjpeg_targa` (`near_poc`) | (subset of 39 hangs) | 1 unknown bucket (`05febf8e81`) | Group C | Borderline slow input during AFL++ timeout window; exited cleanly under 5s ASan replay | N/A (non-reproducing) |

### 5.1 Root-Cause Analysis: `CVE-2020-17541` (`jpegtran`)

Both `ec1fad4702` (`id:000000`, `sig:07`, `jchuff.c:592:63`) and `e496d4a9ec` (`id:000001`, `sig:11`, `jchuff.c:593:15`) overflow the exact same 256-byte stack buffer `_buffer` at offset 288 inside `encode_one_block` during lossless `jpegtran -rotate 90` transcoding:

```text
==21==ERROR: AddressSanitizer: stack-buffer-overflow on address 0x7a63515aa120
WRITE of size 1 at 0x7a63515aa120 thread T0
    #0 in encode_one_block /workspace/targets/libjpeg-turbo-1.5.90/jchuff.c:592:63
    #1 in encode_mcu_huff  /workspace/targets/libjpeg-turbo-1.5.90/jchuff.c:677:12
    #2 in compress_output  /workspace/targets/libjpeg-turbo-1.5.90/jctrans.c:349:12
    #3 in jpeg_finish_compress /workspace/targets/libjpeg-turbo-1.5.90/jcapimin.c:186:12
    #4 in main /workspace/targets/libjpeg-turbo-1.5.90/jpegtran.c:581:3

This frame has 1 object(s):
    [32, 288) '_buffer' (line 508) <== Memory access at offset 288 overflows this variable
```

**Deduplication Insight:** Hashing ASan stack traces by exact source line number over-split a single vulnerability into two distinct buckets (`5 raw crashes -> 2 hashes -> 1 root cause`). This empirically reproduces the crash-inflation and stack-hashing limitations documented by Hazimeh et al. (Magma, 2020) and Strässle (2024).

### 5.2 Root-Cause Analysis: `CVE-2018-11813` (`cjpeg -targa`)

Replaying `id:000000,src:000516,time:133983,execs:193112,op:havoc,rep:4` against `cjpeg_v1590_asan -targa` exceeded the 5-second timeout (`ERROR: Timeout/InfiniteLoop: execution exceeded 5s`), matching the unguarded EOF loop in `rdtarga.c`. Replaying the identical 95-byte input against `cjpeg_v2151_asan -targa` terminated immediately with `Premature end of input file` (`rc=1`), confirming that the patched version handles truncated Targa streams safely.

## 6. Limitations and Implications for the Comparative Study

- **Unreached Target CVEs in CLI Fuzzing:** `CVE-2018-14498` (`rdbmp.c`), `CVE-2020-13790` (`rdppm.c`), and `CVE-2018-19664` (`wrbmp.c`) require specific header-to-payload structural constraints (e.g., colormap index bounds in 8-bit BMP, maxval scaling in PPM, or 256-color BMP quantization row widths) that AFL++ did not satisfy within 4–5 hours of CLI fork-server fuzzing.
- **Complementary Value of Other Analysis Families:** Because CLI fuzzing excels at finding deep stateful memory bugs like `CVE-2020-17541` (`jchuff.c`) and DoS loops like `CVE-2018-11813` (`rdtarga.c`) with zero false positives, while struggling with narrow input-format preconditions, these results provide a direct empirical baseline to contrast against TV2 (in-process API fuzzing), TV3 (rule-based static analysis with Cppcheck/Clang Static Analyzer), and TV4 (bounded model checking with ESBMC/CBMC).
- **Scope Note:** The optional Bug Injection sensitivity bonus was omitted per team coordination to focus on completing core CLI coverage, triage, and cross-tool report integration.

## 7. References

1. Hazimeh, A., Herrera, A., & Payer, M. (2020). *Magma: A Ground-Truth Fuzzing Benchmark*. ACM SIGMETRICS / arXiv:2009.01120.
2. Strässle, M. (2024). *Systematic Identification of Vulnerabilities in C and C++ Software* (Bachelor Thesis, Eastern Switzerland University of Applied Sciences).
3. X41 D-Sec GmbH (2023). *OSTIF / libjpeg-turbo Security Audit Report* (`X41-OSTIF-libjpegturbo-Audit-20230712-Public`).
4. Gadelha, M. R., et al. (2018). *ESBMC 5.0: An Industrial-Strength C Model Checker*. ASE 2018.
5. Kaur, A., & Nayyar, R. (2020). *A Comparative Study of Static Code Analysis Tools for Vulnerability Detection in C/C++ and JAVA Source Code*. Procedia Computer Science.
6. Official `libjpeg-turbo` Regression Seed Corpus: `https://github.com/libjpeg-turbo/seed-corpora`.
7. NVD Vulnerability Entries: `CVE-2018-14498`, `CVE-2020-13790`, `CVE-2018-11813`, `CVE-2018-19664`, `CVE-2020-17541`.
