# TV2 – Consolidated API Fuzzing Report

## 1. Overview

- Target: libjpeg-turbo
- Tested versions: v1.5.90 and v2.1.5.1
- Fuzzers: AFL++ and Honggfuzz
- APIs: `tjLoadImage()`, `jpeg_skip_scanlines()`
- Sanitizers: ASan and UBSan

All analyzed crash inputs were replayed against the tested versions. Findings reproduced on v1.5.90 did not produce sanitizer errors on v2.1.5.1.

## 2. Fuzzing Results

### AFL++

**tjLoadImage():**
- 4 unique crash inputs.
- 24 replay executions (2 versions × 3 pixel formats × 4 inputs).
- 3 inputs matched CVE-2018-20330: signed integer overflow in `pitch * height` at `turbojpeg.c:2002`.
- 1 input revealed a new signed integer overflow in `biWidth * 4` at `rdbmp.c:590`.

**skip_scanlines():**
- 93 inputs replayed on each version.
- v1.5.90: 93 sanitizer errors.
- v2.1.5.1: 0 sanitizer errors; 77 clean inputs and 16 rejected malformed JPEG inputs.
- Matched CVE-2020-35538: NULL pointer dereference of `cinfo->cconvert` in `read_and_discard_scanlines()` at `jdapistd.c:325:36`.
- Upstream fix: `9120a247436e84c0b4eea828cb11e8f665fcde30`.

### Honggfuzz

- Duration: approximately 4 hours per target.
- Crash files: 11,412 (7,100 `tjLoadImage()` and 4,312 `skip_scanlines`).
- Total replay attempts: 25,612.

Findings:

| Finding | Location | Classification |
|---|---|---|
| BMP heap-buffer over-read in `get_8bit_row()` | `rdbmp.c:181–211` | CVE-2018-14498 |
| PPM heap-buffer overflow in `get_word_rgb_row()` | `rdppm.c:540–550` | CVE-2021-46822 |
| NULL pointer dereference in `read_and_discard_scanlines()` | `jdapistd.c:325` | New finding |

The NULL dereference was reported by ASan/UBSan during scanline skipping.

## 3. Consolidated Findings

### Known CVEs matched (4)

1. CVE-2018-20330 – Integer overflow in destination-buffer size calculation.
2. CVE-2020-35538 – NULL pointer dereference during scanline skipping.
3. CVE-2018-14498 – BMP heap-buffer over-read.
4. CVE-2021-46822 – PPM heap-buffer overflow.

### New findings not matched to existing CVEs (2)

1. Signed integer overflow in BMP row-width calculation: `biWidth * 4` at `rdbmp.c:590` (AFL++).
2. NULL pointer dereference in `read_and_discard_scanlines()` at `jdapistd.c:325` (Honggfuzz).

## 4. CVE Test Scope

| CVE | Result |
|---|---|
| CVE-2018-1152 | Not observed |
| CVE-2018-20330 | Matched |
| CVE-2021-46822 | Matched |
| CVE-2020-35538 | Matched |
| CVE-2020-13790 | Not observed |
| CVE-2018-14498 | Additionally matched |

"Not observed" means no corresponding finding was identified in the analyzed crash results.

## 5. Conclusion

The TV2 API fuzzing campaigns identified:
- 4 known CVE-related findings in libjpeg-turbo.
- 2 additional findings not matched to the existing CVE set.

The findings reproduced on libjpeg-turbo v1.5.90. Replay against v2.1.5.1 produced no sanitizer errors for the tested crash inputs.

## 6. Evidence

- AFL++ replay results, crash groups, and logs under `tv2/results/`.
- Honggfuzz corpora:
  - `tv2/results/phase6_hfuzz_rerun_4h/tjloadimage_v1590/`
  - `tv2/results/phase6_hfuzz_rerun_4h/skip_scanlines_v1590/`
- Honggfuzz replay:
  - `tv2/results/phase7_crash_analysis/hfuzz_v1590/all_replays/`
- Replay binaries:
  - `tv2/build/v1590/repro_tjloadimage`
  - `tv2/build/v1590/repro_skip_scanlines`
