# TV3 — Full-Repo Static Analysis Report (`libjpeg-turbo` v1.5.90 vs v2.1.5.1)

## 1. Scope & Methodology
- **Target versions:** `libjpeg-turbo` **v1.5.90** (vulnerable baseline, 78 C files compiled) vs **v2.1.5.1** (patched baseline, 79 C files compiled).
- **Tools:**
  - **Cppcheck 2.13.0** (`--enable=warning,portability,style,performance --inconclusive` on deduplicated `compile_commands.json`).
  - **Clang Static Analyzer (`scan-build`)** (Clang 20.1.2, full CMake build with `-DWITH_SIMD=0 -DENABLE_SHARED=0` + `-enable-checker alpha.security.ArrayBoundV2`).
- **Triage scope:** Full-repo counts were collected across all ~78–79 C files. Manual code inspection (TP/FP) covered **100% of Cppcheck `error`-level findings repo-wide** and **100% of priority findings inside the 8 CVE target files** (`rdbmp.c`, `rdppm.c`, `rdtarga.c`, `wrbmp.c`, `turbojpeg.c`, `jchuff.c`, `jdapistd.c`, `jutils.c`).

---

## 2. Quantitative Summary & Execution Time

| Version | Tool | Files Analyzed | Runtime (s) | Total Findings | Priority Findings | In 8 CVE Files |
|---|---|---:|---:|---:|---:|---:|
| `v1.5.90` | Cppcheck 2.13.0 | 78 | 39s | 796 (`6 error, 70 warning, 27 portability, 693 style`) | 103 | 16 |
| `v1.5.90` | Clang `scan-build` | 78 | 456s | 78 | 78 | 14 |
| `v2.1.5.1` | Cppcheck 2.13.0 | 79 | 45s | 806 (`6 error, 56 warning, 27 portability, 717 style`) | 89 | 14 |
| `v2.1.5.1` | Clang `scan-build` | 79 | 448s | 79 | 79 | 12 |

**Triage breakdown across `static_findings_priority.csv` (349 rows):**
- **FP (False Positive):** 89
- **TP (Non-Security):** 57 (code quality, portability UB, or non-security leak)
- **Untriaged (Non-CVE File):** 203 (warnings/style outside the 8 CVE files)
- **Needs Review:** 0

---

## 3. Ground-Truth Recall Against the 9 Target CVEs (`v1.5.90`)

| # | CVE | Bug Class (CWE) | File / Function | Cppcheck | `scan-build` | Notes |
|---:|---|---|---|---|---|---|
| 1 | `CVE-2018-1152` | Divide-by-Zero (`CWE-369`) | `rdbmp.c` (`start_input_bmp`) | Missed | Missed | `rdbmp.c:457` is an unrelated `fread` `ERREXIT` FP |
| 2 | `CVE-2018-20330` | Integer Overflow (`CWE-190`) | `turbojpeg.c` (`tjLoadImage`) | Missed | Missed | Multiplication overflow depends on runtime BMP dimensions |
| 3 | `CVE-2020-17541` | Stack Buffer Overflow (`CWE-121`) | `jchuff.c` (Huffman encoder) | Missed | Missed | `jchuff.c:177,182,251` are unrelated `ERREXIT1` FPs |
| 4 | `CVE-2020-35538` | NULL Pointer Deref (`CWE-476`) | `jdapistd.c` / `jutils.c` | Missed | Missed | `jdapistd.c:168,199` are in `jpeg_crop_scanline` (`ERREXIT` FP) |
| 5 | `CVE-2018-11813` | Infinite Loop / DoS (`CWE-835`) | `rdtarga.c` | Missed | Missed | Neither tool detects EOF infinite loop |
| 6 | `CVE-2018-14498` | Heap Buffer Over-read (`CWE-125`) | `rdbmp.c` (`get_8bit_row`) | Missed | Missed | Palette index bounds depend on untrusted file data |
| 7 | `CVE-2018-19664` | Heap Buffer Over-read (`CWE-125`) | `wrbmp.c` (`put_pixel_rows`) | Missed | Missed | Index bounds depend on decoded pixel values |
| 8 | `CVE-2020-13790` | Heap Buffer Over-read (`CWE-125`) | `rdppm.c` (`get_rgb_row`) | Missed | Missed | `rdppm.c:728` is an `ERREXIT` FP in `start_input_ppm` |
| 9 | `CVE-2021-46822` | Heap Buffer Overflow (`CWE-787`) | `rdppm.c` (`get_word_rgb_row`) | Missed | Missed | Requires cross-function `tjLoadImage` buffer size context |

**Result:** **0/9 target CVEs detected** (**0% Recall** on real security CVEs in `v1.5.90`).

---

## 4. Notable True Positives & Root Causes of False Positives

### True Positives (Non-Security) Found in CVE Files
1. **`turbojpeg.c:640` (`tjCompress2` — `Memory leak`, `scan-build`, v1.5.90 only):**
   - `row_pointer` is allocated before `setCompDefaults()`. If `setCompDefaults()` fails, `return -1;` exits without jumping to `bailout:` to free `row_pointer`. **Fixed in `v2.1.5.1`.**
2. **`turbojpeg.c:680` (`tjCompress` — `Assigned value is garbage or undefined`, `scan-build`, both versions):**
   - When `flags & TJ_YUV` is false, `tjCompress2(..., &size, ...)` only initializes `size` if execution reaches `TJFLAG_NOREALLOC`; early error exits leave `size` uninitialized before `*jpegSize = size;`.
3. **`jchuff.c` (`shiftTooManyBitsSigned`, Cppcheck) & `turbojpeg.c` (`Dead assignment`, `scan-build`):**
   - Valid portability / dead-code quality findings, not exploitable security vulnerabilities.

### Why So Many False Positives Occurred
1. **Unmodeled `longjmp` (`ERREXIT` / `ERREXIT1`):** `libjpeg-turbo` handles errors via `setjmp`/`longjmp` inside `ERREXIT*`. Neither Cppcheck nor `scan-build` treats `ERREXIT` as `noreturn` by default, causing repeated false alarms right after guard checks (`rdbmp.c:457`, `rdppm.c:728`, `jdapistd.c:168`, `jchuff.c:177,182,251`).
2. **Loop & Invariant Blindness:** Cppcheck flags `jquant2.c:511-513` (`zerodiv`) because it cannot prove a color box always has `total > 0`, and flags `jccoefct.c:357` / `jctrans.c:306` / `jdcoefct.c:203` (`legacyUninitvar`) because it does not correlate two loops sharing the bound `cinfo->comps_in_scan`.

---

## 5. Comparison Summary (Pros & Cons of Static Analysis)
- **Pros:** Fast full-repo scan (~39–45s Cppcheck, ~7.5 min `scan-build`), 100% file coverage without seeds/harnesses, catches real code-quality/leak bugs (`tjCompress2` leak) and portability UB immediately.
- **Cons:** 0/9 recall on complex data-driven CVEs (heap/stack overflows, integer overflows, divide-by-zero across function boundaries), high false-positive noise (~880 raw warnings per version) dominated by `longjmp` error-handling patterns.
